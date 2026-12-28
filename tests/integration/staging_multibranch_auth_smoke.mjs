import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const SUPABASE_URL = process.env.SUPABASE_URL;
const API_KEY = process.env.SUPABASE_PUBLISHABLE_KEY;
const RESTAURANT_ID = 'get-order-mb-ci-20261228';
const PIN = '246810';
const ACTIVATION_CODE = 'GO-MB-CI-20261228';
const BRANCH_A = 'a1a10000-0000-4000-8000-000000000001';
const BRANCH_B = 'b2b20000-0000-4000-8000-000000000002';

assert.ok(SUPABASE_URL, 'SUPABASE_URL is required');
assert.ok(API_KEY, 'SUPABASE_PUBLISHABLE_KEY is required');

const createdAuthUsers = [];
const staffTabA = randomUUID();
const staffTabB = randomUUID();
const deviceToken = randomUUID();

async function signInAnonymously(label) {
  const response = await fetch(`${SUPABASE_URL}/auth/v1/signup`, {
    method: 'POST',
    headers: {
      apikey: API_KEY,
      'content-type': 'application/json',
    },
    body: JSON.stringify({ data: { purpose: 'get-order-staging-ci', label } }),
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok || !payload.access_token || !payload.user?.id) {
    throw new Error(`Anonymous sign-in failed (${response.status}): ${JSON.stringify(payload)}`);
  }
  assert.equal(payload.user.is_anonymous, true, 'Auth must issue an anonymous user');
  createdAuthUsers.push(payload.user.id);
  console.log(`STAGING_AUTH_USER_CREATED ${label} ${payload.user.id}`);
  return { token: payload.access_token, userId: payload.user.id };
}

async function rpc(auth, name, body) {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: {
      apikey: API_KEY,
      authorization: `Bearer ${auth.token}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  const text = await response.text();
  let payload;
  try { payload = text ? JSON.parse(text) : null; }
  catch { payload = text; }
  return { ok: response.ok, status: response.status, payload };
}

async function rpcOk(auth, name, body) {
  const result = await rpc(auth, name, body);
  assert.ok(result.ok, `${name} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  return result.payload;
}

async function rpcFails(auth, name, body, expectedMessage) {
  const result = await rpc(auth, name, body);
  const message = JSON.stringify(result.payload);

  // Failed PINs return structured JSON so the rate-limit counter can commit.
  if (result.ok && result.payload?.ok === false) {
    assert.ok(message.includes(expectedMessage), `${name} expected ${expectedMessage}, got ${message}`);
    return result.payload;
  }

  assert.equal(result.ok, false, `${name} should have failed, got ${JSON.stringify(result.payload)}`);
  assert.ok(message.includes(expectedMessage), `${name} expected ${expectedMessage}, got ${message}`);
  return result.payload;
}

async function insertDeliveryArea(auth, sessionId, name) {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/delivery_areas`, {
    method: 'POST',
    headers: {
      apikey: API_KEY,
      authorization: `Bearer ${auth.token}`,
      'content-type': 'application/json',
      prefer: 'return=representation',
    },
    body: JSON.stringify({
      session_id: sessionId,
      name,
      charge: 0,
      delivery_charge: 0,
    }),
  });
  const text = await response.text();
  let payload;
  try { payload = text ? JSON.parse(text) : null; }
  catch { payload = text; }
  assert.ok(response.ok, `Insert delivery area ${name} failed (${response.status}): ${JSON.stringify(payload)}`);
  return payload;
}

try {
  // One real Auth identity models two independent tabs, each with its own tab secret.
  const staff = await signInAnonymously('staff-multi-tab');
  const preflight = await rpcOk(staff, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_ID,
    p_pin: PIN,
    p_activation_code: ACTIVATION_CODE,
    p_tab_secret: staffTabA,
    p_silent: false,
    p_device_token: deviceToken,
    p_branch_id: null,
  });
  assert.equal(preflight.branch_selection_required, true, 'Multi-branch login must request branch selection');
  assert.equal(preflight.branches?.length, 2, 'Only the two configured active branches should be listed');
  assert.equal(preflight.branches[0].id, BRANCH_A, 'Default branch should be listed first');

  const loginA = await rpcOk(staff, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_ID,
    p_pin: PIN,
    p_activation_code: ACTIVATION_CODE,
    p_tab_secret: staffTabA,
    p_silent: false,
    p_device_token: deviceToken,
    p_branch_id: BRANCH_A,
  });
  assert.equal(loginA.session?.branch_id, BRANCH_A, 'Branch A login must persist Branch A');

  await insertDeliveryArea(staff, loginA.session.id, 'Central');

  const loginB = await rpcOk(staff, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_ID,
    p_pin: PIN,
    p_activation_code: '',
    p_tab_secret: staffTabB,
    p_silent: false,
    p_device_token: deviceToken,
    p_branch_id: BRANCH_B,
  });
  assert.equal(loginB.session?.branch_id, BRANCH_B, 'Branch B login must persist Branch B');
  assert.notEqual(loginA.session.id, loginB.session.id, 'Each branch must have a separate session');

  // Branch B inherits the default branch's initial setup, then receives a branch-only area.
  await insertDeliveryArea(staff, loginB.session.id, 'South');

  const resumeA = await rpcOk(staff, 'staff_resume', { p_tab_secret: staffTabA });
  const resumeB = await rpcOk(staff, 'staff_resume', { p_tab_secret: staffTabB });
  assert.equal(resumeA.session?.id, loginA.session.id, 'Tab A must resume Branch A');
  assert.equal(resumeB.session?.id, loginB.session.id, 'Tab B must resume Branch B');

  const areasA = await rpcOk(staff, 'staff_list_branch_rider_areas', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
  });
  const areasB = await rpcOk(staff, 'staff_list_branch_rider_areas', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
  });
  assert.deepEqual(areasA, ['Central'], 'Branch A must not see Branch B-only delivery areas');
  assert.deepEqual(areasB, ['Central', 'South'], 'Branch B should see its inherited and local areas');

  const branchAForbiddenArea = await rpcFails(staff, 'staff_create_rider', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
    p_full_name: 'CI Invalid Area Rider', p_phone: '03000000991', p_pin: '135790',
    p_photo_url: null, p_email: null, p_whatsapp: null, p_primary_area: 'South',
  }, 'AREA_NOT_CONFIGURED_FOR_BRANCH');

  const riderA = await rpcOk(staff, 'staff_create_rider', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
    p_full_name: 'CI Branch A Rider', p_phone: '03000000992', p_pin: '135790',
    p_photo_url: null, p_email: null, p_whatsapp: null, p_primary_area: 'Central',
  });
  assert.equal(riderA.branch_id, BRANCH_A);
  assert.ok(riderA.link_token, 'Rider portal link should be created');

  const visibleToBBefore = await rpcOk(staff, 'staff_list_riders', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
  });
  assert.equal(visibleToBBefore.length, 0, 'Branch B must not list Branch A riders');

  const riderB = await rpcOk(staff, 'staff_create_rider', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
    p_full_name: 'CI Branch B Rider', p_phone: '03000000993', p_pin: '135791',
    p_photo_url: null, p_email: null, p_whatsapp: null, p_primary_area: 'South',
  });
  assert.equal(riderB.branch_id, BRANCH_B);

  const visibleToA = await rpcOk(staff, 'staff_list_riders', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
  });
  const visibleToB = await rpcOk(staff, 'staff_list_riders', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
  });
  assert.deepEqual(visibleToA.map(x => x.id), [riderA.rider_id], 'Branch A list must contain only Branch A rider');
  assert.deepEqual(visibleToB.map(x => x.id), [riderB.rider_id], 'Branch B list must contain only Branch B rider');

  await rpcFails(staff, 'staff_assign_existing_rider', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
    p_rider_id: riderA.rider_id, p_primary_area: 'South',
  }, 'RIDER_ALREADY_ASSIGNED_TO_BRANCH');

  const ambiguousDispatch = await rpcOk(staff, 'dispatch_waiting_deliveries', {
    p_restaurant_id: RESTAURANT_ID, p_limit: 10,
  });
  assert.equal(ambiguousDispatch.reason, 'branch_selection_required',
    'Automatic dispatch must fail closed when the same identity has active sessions in multiple branches');

  // Rider portal uses a distinct, real Supabase-issued anonymous identity.
  const riderAuth = await signInAnonymously('rider-branch-a');
  const riderLogin = await rpcOk(riderAuth, 'rider_portal_login', {
    p_restaurant_id: RESTAURANT_ID,
    p_link_token: riderA.link_token,
    p_pin: '135790',
  });
  assert.equal(riderLogin.branch_id, BRANCH_A);
  const portalToken = riderLogin.portal_token;
  assert.ok(portalToken, 'Rider portal session token should be issued');

  const riderActorA = await rpcOk(riderAuth, 'is_actor_for_session', { p_session_id: loginA.session.id });
  const riderActorB = await rpcOk(riderAuth, 'is_actor_for_session', { p_session_id: loginB.session.id });
  assert.equal(riderActorA, true, 'Rider identity should authorize only its own branch');
  assert.equal(riderActorB, false, 'Rider identity must not authorize the other branch');

  const profile = await rpcOk(riderAuth, 'rider_portal_update_profile', {
    p_portal_token: portalToken,
    p_full_name: 'CI Branch A Rider Updated',
    p_phone: '03000000992',
    p_whatsapp: null,
    p_photo_url: null,
    p_bike_number: 'CI-001',
    p_primary_area: 'Forged Area',
    p_email: null,
  });
  assert.equal(profile.primary_area, 'Central', 'Rider profile must not overwrite staff-approved area');

  const riderOrders = await rpcOk(riderAuth, 'rider_portal_list_orders', { p_portal_token: portalToken });
  assert.deepEqual(riderOrders, [], 'New synthetic rider should have no orders');
  const duty = await rpcOk(riderAuth, 'rider_portal_set_duty', {
    p_portal_token: portalToken, p_duty_status: 'AVAILABLE',
  });
  assert.equal(duty.ok, true, 'Rider should be able to go on duty within their own branch');

  const resumedRider = await rpcOk(riderAuth, 'rider_portal_resume', {
    p_restaurant_id: RESTAURANT_ID,
    p_link_token: riderA.link_token,
    p_portal_token: portalToken,
  });
  assert.equal(resumedRider.branch_id, BRANCH_A, 'Rider resume must retain its assigned branch');

  // Verify the existing per-user PIN budget remains active on the new branch-login RPC.
  const rateLimitAuth = await signInAnonymously('staff-rate-limit');
  for (let i = 0; i < 5; i++) {
    await rpcFails(rateLimitAuth, 'staff_login_branch', {
      p_restaurant_name: RESTAURANT_ID,
      p_pin: '000000',
      p_activation_code: '',
      p_tab_secret: randomUUID(),
      p_silent: false,
      p_device_token: randomUUID(),
      p_branch_id: BRANCH_A,
    }, 'INVALID_PIN');
  }
  await rpcFails(rateLimitAuth, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_ID,
    p_pin: PIN,
    p_activation_code: '',
    p_tab_secret: randomUUID(),
    p_silent: false,
    p_device_token: randomUUID(),
    p_branch_id: BRANCH_A,
  }, 'STAFF_LOGIN_TEMPORARILY_BLOCKED');

  console.log('STAGING_MULTIBRANCH_AUTH_SMOKE_PASS', JSON.stringify({
    staff_auth_user_id: staff.userId,
    rider_auth_user_id: riderAuth.userId,
    rate_limit_auth_user_id: rateLimitAuth.userId,
    branch_a_session_id: loginA.session.id,
    branch_b_session_id: loginB.session.id,
    branch_a_rider_id: riderA.rider_id,
    branch_b_rider_id: riderB.rider_id,
    auth_user_ids: createdAuthUsers,
    passed: [
      'real anonymous Auth sign-in',
      'PIN-verified branch discovery',
      'concurrent branch sessions with separate tab secrets',
      'branch-specific staff resume',
      'branch-specific delivery-area lists',
      'cross-branch rider visibility and assignment denial',
      'rider profile cannot change approved area',
      'rider login, resume and branch identity isolation',
      'ambiguous dispatch fails closed',
      'shared per-user PIN rate limit',
    ],
  }));
} catch (error) {
  console.error('STAGING_MULTIBRANCH_AUTH_SMOKE_FAILED', error?.stack || error);
  console.log('STAGING_AUTH_USER_IDS_FOR_CLEANUP', JSON.stringify(createdAuthUsers));
  process.exitCode = 1;
}
