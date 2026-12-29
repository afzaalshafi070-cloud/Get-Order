import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { Buffer } from 'node:buffer';
import { createClient } from '@supabase/supabase-js';

const SUPABASE_URL = process.env.SUPABASE_URL;
const API_KEY = process.env.SUPABASE_PUBLISHABLE_KEY;
const RESTAURANT_ID = 'get-order-mb-ci-20261229c';
const RESTAURANT_NAME = 'Get Order Multi Branch CI Test 29 Dec C';
const PIN = '246810';
const ACTIVATION_CODE = ''; // This expanded smoke uses two pre-seeded staging sessions; first-login activation was covered by the previous live smoke.
const BRANCH_A = 'a1a10000-0000-4000-8000-000000000301';
const BRANCH_B = 'b2b20000-0000-4000-8000-000000000302';

assert.ok(SUPABASE_URL, 'SUPABASE_URL is required');
assert.ok(API_KEY, 'SUPABASE_PUBLISHABLE_KEY is required');

const createdAuthUsers = [];
const createdStorageObjects = [];
const realtimeChannels = [];
const realtimeClients = [];
const staffTabA = randomUUID();
const staffTabB = randomUUID();
const staffTabBShared = randomUUID();
const deviceTokenA = randomUUID();
const deviceTokenB = randomUUID();

async function signInAnonymously(label) {
  const response = await fetch(`${SUPABASE_URL}/auth/v1/signup`, {
    method: 'POST',
    headers: { apikey: API_KEY, 'content-type': 'application/json' },
    body: JSON.stringify({ data: { purpose: 'get-order-staging-ci', fixture_id: RESTAURANT_ID, label } }),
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
  const raw = await response.text();
  let payload;
  try { payload = raw ? JSON.parse(raw) : null; }
  catch { payload = raw; }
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
  // Failed PINs are returned as structured JSON so the failure counter can commit.
  if (result.ok && result.payload?.ok === false) {
    assert.ok(message.includes(expectedMessage), `${name} expected ${expectedMessage}, got ${message}`);
    return result.payload;
  }
  assert.equal(result.ok, false, `${name} should have failed, got ${JSON.stringify(result.payload)}`);
  assert.ok(message.includes(expectedMessage), `${name} expected ${expectedMessage}, got ${message}`);
  return result.payload;
}

async function restRequest(auth, method, path, body = undefined) {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    method,
    headers: {
      apikey: API_KEY,
      authorization: `Bearer ${auth.token}`,
      'content-type': 'application/json',
      prefer: 'return=representation',
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  const raw = await response.text();
  let payload;
  try { payload = raw ? JSON.parse(raw) : null; }
  catch { payload = raw; }
  return { ok: response.ok, status: response.status, payload };
}

async function selectSessionRows(auth, table, columns, sessionId) {
  const params = new URLSearchParams({ select: columns, session_id: `eq.${sessionId}` });
  const result = await restRequest(auth, 'GET', `${table}?${params.toString()}`);
  assert.ok(result.ok, `Read ${table} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  assert.ok(Array.isArray(result.payload), `Read ${table} should return an array`);
  return result.payload;
}

async function selectMenuItemVariantRows(auth, sessionId, menuItemId) {
  const params = new URLSearchParams({
    select: 'id,session_id,menu_item_id,name,description,price,recipe_multiplier,is_available',
    session_id: `eq.${sessionId}`,
    menu_item_id: `eq.${menuItemId}`,
  });
  const result = await restRequest(auth, 'GET', `menu_item_variants?${params.toString()}`);
  assert.ok(result.ok, `Read variants for menu item ${menuItemId} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  assert.ok(Array.isArray(result.payload), 'Menu item variants should return an array');
  return result.payload;
}

async function insertDeliveryArea(auth, sessionId, name) {
  const result = await restRequest(auth, 'POST', 'delivery_areas', {
    session_id: sessionId,
    name,
    charge: 0,
    delivery_charge: 0,
  });
  assert.ok(result.ok, `Insert delivery area ${name} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  return Array.isArray(result.payload) ? result.payload[0] : result.payload;
}

async function insertMenuItem(auth, sessionId, name, price) {
  const result = await restRequest(auth, 'POST', 'menu_items', {
    session_id: sessionId,
    category: 'CI Menu',
    name,
    price,
    is_available: true,
  });
  assert.ok(result.ok, `Insert menu item ${name} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  const row = Array.isArray(result.payload) ? result.payload[0] : result.payload;
  assert.ok(row?.id, `Menu item ${name} must return an id`);
  return row;
}

async function insertDeal(auth, sessionId, name) {
  const result = await restRequest(auth, 'POST', 'deals', {
    session_id: sessionId,
    name,
    description: 'isolated multi-branch test',
    price: 150,
    mood_tags: '',
    is_active: true,
  });
  assert.ok(result.ok, `Insert deal ${name} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  return Array.isArray(result.payload) ? result.payload[0] : result.payload;
}


function storageObjectEndpoint(bucket, path) {
  const encodedPath = path.split('/').map(encodeURIComponent).join('/');
  return `object/${bucket}/${encodedPath}`;
}

async function storageRequest(auth, method, endpoint, body = undefined, contentType = 'application/json') {
  const response = await fetch(`${SUPABASE_URL}/storage/v1/${endpoint}`, {
    method,
    headers: {
      apikey: API_KEY,
      authorization: `Bearer ${auth.token}`,
      ...(body instanceof Uint8Array
        ? { 'content-type': contentType, 'x-upsert': 'false' }
        : { 'content-type': 'application/json' }),
    },
    ...(body === undefined ? {} : { body: body instanceof Uint8Array ? body : JSON.stringify(body) }),
  });
  const raw = await response.text();
  let payload;
  try { payload = raw ? JSON.parse(raw) : null; }
  catch { payload = raw; }
  return { ok: response.ok, status: response.status, payload, raw };
}

async function storageInfo(auth, bucket, path) {
  const encodedPath = path.split('/').map(encodeURIComponent).join('/');
  return storageRequest(auth, 'GET', `object/info/${bucket}/${encodedPath}`);
}

async function uploadStorageFixture(auth, bucket, path, bytes) {
  const result = await storageRequest(auth, 'POST', storageObjectEndpoint(bucket, path), bytes, 'image/png');
  assert.ok(result.ok, `Storage upload ${bucket}/${path} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  createdStorageObjects.push({ auth, bucket, path });
  return result;
}

async function removeStorageFixture(auth, bucket, path) {
  const result = await storageRequest(auth, 'DELETE', `object/${bucket}`, { prefixes: [path] });
  assert.ok(result.ok, `Storage removal ${bucket}/${path} failed (${result.status}): ${JSON.stringify(result.payload)}`);
  return result;
}

async function assertPublicStorageObject(bucket, path, expectedBytes) {
  const url = `${SUPABASE_URL}/storage/v1/object/public/${bucket}/${path.split('/').map(encodeURIComponent).join('/')}`;
  const response = await fetch(url);
  assert.equal(response.status, 200, `Public ${bucket}/${path} should be downloadable`);
  const actual = Buffer.from(await response.arrayBuffer());
  assert.deepEqual(actual, expectedBytes, `Downloaded ${bucket}/${path} must match uploaded bytes`);
}

function waitForRealtimeEvent(events, predicate, label, timeoutMs = 20000) {
  const startedAt = Date.now();
  return new Promise((resolve, reject) => {
    const check = () => {
      const event = events.find(predicate);
      if (event) return resolve(event);
      if (Date.now() - startedAt >= timeoutMs) {
        return reject(new Error(`Timed out waiting for Realtime event: ${label}; received ${events.length} event(s)`));
      }
      setTimeout(check, 100);
    };
    check();
  });
}

async function subscribeToBranchOrders(auth, sessionId, label) {
  const client = createClient(SUPABASE_URL, API_KEY, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
  await client.realtime.setAuth(auth.token);
  const events = [];
  const channel = client
    .channel(`get-order-ci-${label}-${randomUUID()}`)
    .on('postgres_changes', {
      event: 'INSERT',
      schema: 'public',
      table: 'orders',
      filter: `session_id=eq.${sessionId}`,
    }, payload => events.push(payload));

  realtimeClients.push(client);
  realtimeChannels.push({ client, channel, events, label });

  await new Promise((resolve, reject) => {
    let settled = false;
    channel.subscribe((status, error) => {
      if (status === 'SUBSCRIBED' && !settled) {
        settled = true;
        resolve();
      } else if (['CHANNEL_ERROR', 'TIMED_OUT', 'CLOSED'].includes(status) && !settled) {
        settled = true;
        reject(new Error(`Realtime ${label} subscription failed: ${status} ${error?.message || ''}`));
      }
    });
  });
  return { client, channel, events };
}

async function placeTestOrder(auth, session, tableId, menuItemId, customerName, fulfillment, variantId = null) {
  const bootstrap = await rpcOk(auth, 'customer_bootstrap', {
    p_restaurant_id: RESTAURANT_ID,
    p_qr_secret: session.qr_secret,
    p_table_id: tableId,
  });
  assert.equal(bootstrap.id, session.id, 'The branch QR secret must bootstrap its own branch session');

  const order = await rpcOk(auth, 'place_customer_order_with_location', {
    p_session_id: session.id,
    p_table_id: tableId,
    // Deliberately forge the browser price. The database must ignore it and price from its own variant row.
    p_items: [{ id: menuItemId, qty: 1, price: 1, ...(variantId ? { variant_id: variantId } : {}) }],
    p_note: 'Get Order staging branch isolation test',
    p_fulfillment: fulfillment,
    p_customer_name: customerName,
    p_customer_phone: null,
    p_customer_address: null,
    p_area_name: null,
    p_customer_lat: null,
    p_customer_lng: null,
  });
  assert.equal(order.session_id, session.id, 'The order must be inserted into the QR-selected branch session');

  await rpcOk(auth, 'customer_bind_order_token', {
    p_session_id: session.id,
    p_table_id: tableId,
    p_order_id: order.id,
    p_customer_token: randomUUID(),
  });
  return order;
}

try {
  // Uses a dedicated staging-only restaurant/branch fixture, never production data.
  console.log('STAGING_FIXTURE', JSON.stringify({ restaurant_id: RESTAURANT_ID, branch_a: BRANCH_A, branch_b: BRANCH_B }));
  // Each real browser tab must have its own anonymous Auth identity and tab secret.
  const staffA = await signInAnonymously('staff-branch-a');
  console.log('STAGING_LOGIN_LOOKUP_MODE', JSON.stringify({ restaurant_name: RESTAURANT_NAME, restaurant_id: RESTAURANT_ID }));
  const preflightA = await rpcOk(staffA, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_NAME,
    p_pin: PIN,
    p_activation_code: ACTIVATION_CODE,
    p_tab_secret: staffTabA,
    p_silent: false,
    p_device_token: deviceTokenA,
    p_branch_id: null,
  });
  assert.equal(preflightA.branch_selection_required, true);
  assert.equal(preflightA.branches?.length, 2);
  assert.equal(preflightA.branches[0].id, BRANCH_A);

  const loginA = await rpcOk(staffA, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_NAME,
    p_pin: PIN,
    p_activation_code: ACTIVATION_CODE,
    p_tab_secret: staffTabA,
    p_silent: false,
    p_device_token: deviceTokenA,
    p_branch_id: BRANCH_A,
  });
  assert.equal(loginA.session?.branch_id, BRANCH_A);

  // First branch shift seeds the initial delivery-area baseline. Reuse that
  // real area rather than inserting a duplicate fixture row.
  let seededAreasA = await rpcOk(staffA, 'staff_list_branch_rider_areas', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
  });
  if (!Array.isArray(seededAreasA) || seededAreasA.length === 0) {
    await insertDeliveryArea(staffA, loginA.session.id, 'Central');
    seededAreasA = await rpcOk(staffA, 'staff_list_branch_rider_areas', {
      p_session_id: loginA.session.id, p_tab_secret: staffTabA,
    });
  }
  assert.ok(seededAreasA.length > 0, 'First branch session must expose an initial delivery area');
  const areaAName = seededAreasA[0];

  // Create a generic pizza size option in Branch A before Branch B's first shift.
  // The new branch session must receive an independent copy of the options.
  const pizzaA = await insertMenuItem(staffA, loginA.session.id, 'CI Pizza Size Clone', 99);
  await rpcOk(staffA, 'staff_replace_menu_item_variants', {
    p_session_id: loginA.session.id,
    p_menu_item_id: pizzaA.id,
    p_variants: [
      { name: 'Small', description: '9 inch', price: 180, recipe_multiplier: 1, is_available: true },
      { name: 'Large', description: '14 inch', price: 320, recipe_multiplier: 2, is_available: true },
    ],
  });
  const pizzaVariantsA = await selectMenuItemVariantRows(staffA, loginA.session.id, pizzaA.id);
  assert.equal(pizzaVariantsA.length, 2);

  const staffB = await signInAnonymously('staff-branch-b');
  const preflightB = await rpcOk(staffB, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_NAME,
    p_pin: PIN,
    p_activation_code: '',
    p_tab_secret: staffTabB,
    p_silent: false,
    p_device_token: deviceTokenB,
    p_branch_id: null,
  });
  assert.equal(preflightB.branch_selection_required, true);
  assert.equal(preflightB.branches?.length, 2);
  assert.equal(preflightB.branches.some(x => x.id === BRANCH_B), true);

  const loginB = await rpcOk(staffB, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_NAME,
    p_pin: PIN,
    p_activation_code: '',
    p_tab_secret: staffTabB,
    p_silent: false,
    p_device_token: deviceTokenB,
    p_branch_id: BRANCH_B,
  });
  assert.equal(loginB.session?.branch_id, BRANCH_B);
  assert.notEqual(loginA.session.id, loginB.session.id);
  assert.notEqual(loginA.session.qr_secret, loginB.session.qr_secret,
    'A new outlet must get its own QR secret, not inherit the default branch QR');
  assert.notEqual(loginA.session.rider_secret, loginB.session.rider_secret,
    'A new outlet must get its own rider secret, not inherit the default branch secret');

  const pizzaCloneRowsB = await restRequest(
    staffB, 'GET',
    'menu_items?' + new URLSearchParams({
      select: 'id,name,category,sort_order',
      session_id: 'eq.' + loginB.session.id,
      name: 'eq.CI Pizza Size Clone',
    }).toString(),
  );
  assert.ok(pizzaCloneRowsB.ok, 'Branch B must read its cloned pizza item');
  assert.equal(pizzaCloneRowsB.payload?.length, 1, 'Branch B receives an independent copy of the pizza menu item');
  const pizzaB = pizzaCloneRowsB.payload[0];
  assert.notEqual(pizzaB.id, pizzaA.id, 'The branch menu item IDs must be independent');

  const pizzaVariantsBInitial = await selectMenuItemVariantRows(staffB, loginB.session.id, pizzaB.id);
  assert.equal(pizzaVariantsBInitial.length, 2, 'New branch shift must clone all size options');
  assert.ok(pizzaVariantsBInitial.every(v => v.menu_item_id === pizzaB.id));
  assert.ok(pizzaVariantsBInitial.every(v => v.session_id === loginB.session.id));
  assert.ok(pizzaVariantsBInitial.every(v => !pizzaVariantsA.some(a => a.id === v.id)),
    'Each branch must own distinct option IDs');

  // Change the Small price only in Branch B. Branch A's price must remain unchanged.
  await rpcOk(staffB, 'staff_replace_menu_item_variants', {
    p_session_id: loginB.session.id,
    p_menu_item_id: pizzaB.id,
    p_variants: [
      { name: 'Small', description: '9 inch', price: 175, recipe_multiplier: 1, is_available: true },
      { name: 'Large', description: '14 inch', price: 320, recipe_multiplier: 2, is_available: true },
    ],
  });
  const pizzaVariantsB = await selectMenuItemVariantRows(staffB, loginB.session.id, pizzaB.id);
  const smallVariantA = pizzaVariantsA.find(v => v.name === 'Small');
  const largeVariantA = pizzaVariantsA.find(v => v.name === 'Large');
  const smallVariantB = pizzaVariantsB.find(v => v.name === 'Small');
  assert.equal(smallVariantB.price, 175);
  assert.equal(smallVariantA.price, 180, 'Changing one outlet price must not change the other outlet');
  assert.notEqual(smallVariantB.id, smallVariantA.id);

  // Branch B's first shift inherits the default branch baseline, then gains local configuration.
  await insertDeliveryArea(staffB, loginB.session.id, 'South');

  const resumeA = await rpcOk(staffA, 'staff_resume', { p_tab_secret: staffTabA });
  const resumeB = await rpcOk(staffB, 'staff_resume', { p_tab_secret: staffTabB });
  assert.equal(resumeA.session?.id, loginA.session.id);
  assert.equal(resumeB.session?.id, loginB.session.id);

  const areasA = await rpcOk(staffA, 'staff_list_branch_rider_areas', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
  });
  const areasB = await rpcOk(staffB, 'staff_list_branch_rider_areas', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
  });
  assert.deepEqual(areasA, [areaAName]);
  assert.deepEqual(areasB.slice().sort(), [areaAName, 'South'].sort());

  // A logged-in tab must never reassign its existing session/QR to another branch.
  await rpcFails(staffA, 'staff_set_current_branch', {
    p_session_id: loginA.session.id,
    p_tab_secret: staffTabA,
    p_branch_id: BRANCH_B,
  }, 'BRANCH_SWITCH_REQUIRES_LOGIN');
  const branchAAfterRejectedSwitch = await rpcOk(staffA, 'staff_resume', { p_tab_secret: staffTabA });
  assert.equal(branchAAfterRejectedSwitch.session?.branch_id, BRANCH_A,
    'Rejected in-place branch switch must preserve the original QR/session branch');

  // The same restaurant PIN does not make one anonymous tab an authenticated user of another tab's branch.
  assert.equal(await rpcOk(staffA, 'is_actor_for_session', { p_session_id: loginA.session.id }), true);
  assert.equal(await rpcOk(staffA, 'is_actor_for_session', { p_session_id: loginB.session.id }), false);
  assert.equal(await rpcOk(staffB, 'is_actor_for_session', { p_session_id: loginB.session.id }), true);
  assert.equal(await rpcOk(staffB, 'is_actor_for_session', { p_session_id: loginA.session.id }), false);
  assert.equal((await rpcOk(staffA, 'staff_resume', { p_tab_secret: staffTabB })).ok, false);
  assert.equal((await rpcOk(staffB, 'staff_resume', { p_tab_secret: staffTabA })).ok, false);

  // A branch A identity must not be able to log out the separate branch B tab.
  const foreignLogout = await rpcOk(staffA, 'staff_logout', {
    p_session_id: loginB.session.id,
    p_tab_secret: staffTabB,
  });
  assert.equal(foreignLogout, false, 'Cross-branch staff logout must be rejected');
  const branchBStillActive = await rpcOk(staffB, 'staff_resume', { p_tab_secret: staffTabB });
  assert.equal(branchBStillActive.session?.id, loginB.session.id,
    'An unauthorized branch logout must leave the branch B session attached to its owner');

  // Exercise exposed tables directly, not only the branch-aware RPC wrappers.
  const menuA = await insertMenuItem(staffA, loginA.session.id, 'CI Branch A Item', 110);
  const menuB = await insertMenuItem(staffB, loginB.session.id, 'CI Branch B Item', 220);
  await insertDeal(staffA, loginA.session.id, 'CI Branch A Deal');
  await insertDeal(staffB, loginB.session.id, 'CI Branch B Deal');

  const menuRowsA = await selectSessionRows(staffA, 'menu_items', 'id,session_id,name', loginA.session.id);
  const menuRowsB = await selectSessionRows(staffB, 'menu_items', 'id,session_id,name', loginB.session.id);
  const menuRowsAFromB = await selectSessionRows(staffA, 'menu_items', 'id,session_id,name', loginB.session.id);
  const menuRowsBFromA = await selectSessionRows(staffB, 'menu_items', 'id,session_id,name', loginA.session.id);
  assert.deepEqual(menuRowsA.map(x => x.id).sort(), [menuA.id, pizzaA.id].sort());
  assert.deepEqual(menuRowsB.map(x => x.id).sort(), [menuB.id, pizzaB.id].sort());
  assert.deepEqual(menuRowsAFromB, [], 'Branch A Auth identity must not read Branch B menu rows');
  assert.deepEqual(menuRowsBFromA, [], 'Branch B Auth identity must not read Branch A menu rows');

  const dealsA = await selectSessionRows(staffA, 'deals', 'id,session_id,name', loginA.session.id);
  const dealsB = await selectSessionRows(staffB, 'deals', 'id,session_id,name', loginB.session.id);
  const dealsCrossA = await selectSessionRows(staffA, 'deals', 'id,session_id,name', loginB.session.id);
  const dealsCrossB = await selectSessionRows(staffB, 'deals', 'id,session_id,name', loginA.session.id);
  assert.equal(dealsA.length, 1);
  assert.equal(dealsB.length, 1);
  assert.deepEqual(dealsCrossA, [], 'Branch A Auth identity must not read Branch B deals');
  assert.deepEqual(dealsCrossB, [], 'Branch B Auth identity must not read Branch A deals');

  const deliveryRowsA = await selectSessionRows(staffA, 'delivery_areas', 'id,session_id,name', loginA.session.id);
  const deliveryRowsB = await selectSessionRows(staffB, 'delivery_areas', 'id,session_id,name', loginB.session.id);
  const deliveryCrossA = await selectSessionRows(staffA, 'delivery_areas', 'id,session_id,name', loginB.session.id);
  const deliveryCrossB = await selectSessionRows(staffB, 'delivery_areas', 'id,session_id,name', loginA.session.id);
  assert.deepEqual(deliveryRowsA.map(x => x.name), [areaAName]);
  assert.deepEqual(deliveryRowsB.map(x => x.name).sort(), [areaAName, 'South'].sort());
  assert.deepEqual(deliveryCrossA, []);
  assert.deepEqual(deliveryCrossB, []);

  // Real Storage HTTP tests: staff may only change its own session folder.
  const pngBytes = Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j2ZkAAAAASUVORK5CYII=',
    'base64',
  );
  const logoPath = `${loginA.session.id}/ci-logo-${randomUUID()}.png`;
  await uploadStorageFixture(staffA, 'restaurant-logos', logoPath, pngBytes);

  const crossBranchLogoPath = `${loginA.session.id}/ci-foreign-${randomUUID()}.png`;
  await storageRequest(
    staffB, 'POST', storageObjectEndpoint('restaurant-logos', crossBranchLogoPath),
    Buffer.from('branch-b-must-not-create-this-file'), 'image/png',
  );
  const foreignLogoPublic = await fetch(`${SUPABASE_URL}/storage/v1/object/public/restaurant-logos/${crossBranchLogoPath}`);
  if (foreignLogoPublic.ok) {
    createdStorageObjects.push({ auth: staffA, bucket: 'restaurant-logos', path: crossBranchLogoPath });
  }
  assert.equal(foreignLogoPublic.ok, false,
    'Branch B must not create a public logo object inside Branch A session folder');
  const foreignLogoInfo = await storageInfo(staffA, 'restaurant-logos', crossBranchLogoPath);
  assert.equal(foreignLogoInfo.ok, false,
    'Branch B must not create a metadata row in Branch A logo folder');

  // A Storage DELETE may return HTTP 200 with an empty result when RLS filters the row.
  // Verify the actual object remains readable after an unauthorized delete attempt.
  await storageRequest(staffB, 'DELETE', 'object/restaurant-logos', { prefixes: [logoPath] });
  await assertPublicStorageObject('restaurant-logos', logoPath, pngBytes);
  const logoInfoAfterForeignDelete = await storageInfo(staffA, 'restaurant-logos', logoPath);
  assert.ok(logoInfoAfterForeignDelete.ok,
    'Branch B delete attempt must leave the Branch A logo metadata row intact');
  await removeStorageFixture(staffA, 'restaurant-logos', logoPath);
  const logoIndex = createdStorageObjects.findIndex(x => x.bucket === 'restaurant-logos' && x.path === logoPath);
  if (logoIndex >= 0) createdStorageObjects.splice(logoIndex, 1);
  const removedLogoInfo = await storageInfo(staffA, 'restaurant-logos', logoPath);
  assert.equal(removedLogoInfo.ok, false,
    'Owner delete must remove the logo metadata row (public CDN may briefly cache its old URL)');
  console.log('STAGING_STORAGE_LOGO_ACL_PASS');

  const customerA = await signInAnonymously('customer-branch-a');
  const customerB = await signInAnonymously('customer-branch-b');

  await rpcOk(customerA, 'customer_bootstrap', {
    p_restaurant_id: RESTAURANT_ID, p_qr_secret: loginA.session.qr_secret, p_table_id: 'T1',
  });
  await rpcFails(customerA, 'place_customer_order_with_location', {
    p_session_id: loginA.session.id, p_table_id: 'T1',
    p_items: [{ id: pizzaA.id, qty: 1 }],
    p_note: 'Missing required size must fail',
    p_fulfillment: null, p_customer_name: null, p_customer_phone: null,
    p_customer_address: null, p_area_name: null, p_customer_lat: null, p_customer_lng: null,
  }, 'MENU_VARIANT_REQUIRED');

  const orderA = await placeTestOrder(customerA, loginA.session, 'T1', pizzaA.id, 'CI Customer A', null, largeVariantA.id);
  assert.equal(orderA.items?.[0]?.variant_name, 'Large');
  assert.equal(Number(orderA.items?.[0]?.price), 320, 'Order line uses authoritative database price, not forged browser price 1');
  assert.equal(Number(orderA.items?.[0]?.cost_multiplier), 2);

  const customerBootstrapB = await rpcOk(customerB, 'customer_bootstrap', {
    p_restaurant_id: RESTAURANT_ID, p_qr_secret: loginB.session.qr_secret, p_table_id: 'takeaway',
  });
  assert.equal(customerBootstrapB.id, loginB.session.id,
    'Branch B QR must resolve to Branch B session, never Branch A');

  await rpcFails(customerB, 'place_customer_order_with_location', {
    p_session_id: loginB.session.id, p_table_id: 'takeaway',
    p_items: [{ id: pizzaB.id, qty: 1, variant_id: smallVariantA.id, price: 1 }],
    p_note: 'Cross-branch variant must fail',
    p_fulfillment: 'takeaway', p_customer_name: 'CI Customer B', p_customer_phone: null,
    p_customer_address: null, p_area_name: null, p_customer_lat: null, p_customer_lng: null,
  }, 'Menu variant unavailable');

  const orderB = await placeTestOrder(customerB, loginB.session, 'takeaway', pizzaB.id, 'CI Customer B', 'takeaway', smallVariantB.id);
  assert.equal(orderB.items?.[0]?.variant_name, 'Small');
  assert.equal(Number(orderB.items?.[0]?.price), 175, 'Branch B order must use Branch B price after local edit');
  assert.equal(orderB.session_id, loginB.session.id);
  assert.equal(orderA.session_id, loginA.session.id);
  assert.equal(orderB.session_id, loginB.session.id);

  // Customer QR bootstrap must grant read access only to the selected branch's
  // menu/deals and the customer's own active order.
  const customerMenuA = await selectSessionRows(customerA, 'menu_items', 'id,session_id,name', loginA.session.id);
  const customerMenuB = await selectSessionRows(customerB, 'menu_items', 'id,session_id,name', loginB.session.id);
  const customerDealsA = await selectSessionRows(customerA, 'deals', 'id,session_id,name', loginA.session.id);
  const customerDealsB = await selectSessionRows(customerB, 'deals', 'id,session_id,name', loginB.session.id);
  const customerMenuAcrossA = await selectSessionRows(customerA, 'menu_items', 'id,session_id,name', loginB.session.id);
  const customerMenuAcrossB = await selectSessionRows(customerB, 'menu_items', 'id,session_id,name', loginA.session.id);
  const customerVariantsA = await selectMenuItemVariantRows(customerA, loginA.session.id, pizzaA.id);
  const customerVariantsB = await selectMenuItemVariantRows(customerB, loginB.session.id, pizzaB.id);
  const customerVariantsAcrossA = await selectSessionRows(customerA, 'menu_item_variants', 'id,session_id,name', loginB.session.id);
  const customerVariantsAcrossB = await selectSessionRows(customerB, 'menu_item_variants', 'id,session_id,name', loginA.session.id);
  assert.equal(customerVariantsA.length, 2);
  assert.equal(customerVariantsB.length, 2);
  assert.equal(customerVariantsB.find(v => v.name === 'Small').price, 175);
  assert.deepEqual(customerVariantsAcrossA, [], 'Branch A customer must not read Branch B size options');
  assert.deepEqual(customerVariantsAcrossB, [], 'Branch B customer must not read Branch A size options');

  const customerOrdersA = await selectSessionRows(customerA, 'orders', 'id,session_id,table_id,status', loginA.session.id);
  const customerOrdersB = await selectSessionRows(customerB, 'orders', 'id,session_id,table_id,status', loginB.session.id);
  const customerOrdersAcrossA = await selectSessionRows(customerA, 'orders', 'id,session_id,table_id,status', loginB.session.id);
  const customerOrdersAcrossB = await selectSessionRows(customerB, 'orders', 'id,session_id,table_id,status', loginA.session.id);
  assert.deepEqual(customerMenuA.map(x => x.id).sort(), [menuA.id, pizzaA.id].sort());
  assert.deepEqual(customerMenuB.map(x => x.id).sort(), [menuB.id, pizzaB.id].sort());
  assert.equal(customerDealsA.length, 1);
  assert.equal(customerDealsB.length, 1);
  assert.deepEqual(customerMenuAcrossA, []);
  assert.deepEqual(customerMenuAcrossB, []);
  assert.deepEqual(customerOrdersA.map(x => x.id), [orderA.id]);
  assert.deepEqual(customerOrdersB.map(x => x.id), [orderB.id]);
  assert.deepEqual(customerOrdersAcrossA, []);
  assert.deepEqual(customerOrdersAcrossB, []);

  const ordersA = await selectSessionRows(staffA, 'orders', 'id,session_id,table_id', loginA.session.id);
  const ordersB = await selectSessionRows(staffB, 'orders', 'id,session_id,table_id', loginB.session.id);
  const ordersCrossA = await selectSessionRows(staffA, 'orders', 'id,session_id,table_id', loginB.session.id);
  const ordersCrossB = await selectSessionRows(staffB, 'orders', 'id,session_id,table_id', loginA.session.id);
  assert.deepEqual(ordersA.map(x => x.id), [orderA.id]);
  assert.deepEqual(ordersB.map(x => x.id), [orderB.id]);
  assert.deepEqual(ordersCrossA, [], 'Branch A staff must not read Branch B orders');
  assert.deepEqual(ordersCrossB, [], 'Branch B staff must not read Branch A orders');

  // Verify actual Postgres Changes WebSocket delivery is isolated by session/branch.
  const realtimeA = await subscribeToBranchOrders(staffA, loginA.session.id, 'branch-a');
  const realtimeB = await subscribeToBranchOrders(staffB, loginB.session.id, 'branch-b');

  // Supabase Realtime may initialize a cold tenant's WAL replication slot
  // just after a WebSocket channel is acknowledged. Let the stream become ready.
  await new Promise(resolve => setTimeout(resolve, 5000));

  const realtimeOrderA = await placeTestOrder(
    customerA, loginA.session, 'T-REALTIME-A', menuA.id, 'CI Realtime A', null,
  );
  await waitForRealtimeEvent(realtimeA.events, event => event.new?.id === realtimeOrderA.id, 'Branch A order');
  await new Promise(resolve => setTimeout(resolve, 900));
  assert.equal(realtimeB.events.some(event => event.new?.id === realtimeOrderA.id), false,
    'Branch B staff must not receive Branch A Realtime order events');

  const realtimeOrderB = await placeTestOrder(
    customerB, loginB.session, 'takeaway', menuB.id, 'CI Realtime B', 'takeaway',
  );
  await waitForRealtimeEvent(realtimeB.events, event => event.new?.id === realtimeOrderB.id, 'Branch B order');
  await new Promise(resolve => setTimeout(resolve, 900));
  assert.equal(realtimeA.events.some(event => event.new?.id === realtimeOrderB.id), false,
    'Branch A staff must not receive Branch B Realtime order events');
  console.log('STAGING_REALTIME_BRANCH_ISOLATION_PASS');

  // Rider creation, assignments and listings are branch scoped.
  await rpcFails(staffA, 'staff_create_rider', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
    p_full_name: 'CI Invalid Area Rider', p_phone: '03000000991', p_pin: '135790',
    p_photo_url: null, p_email: null, p_whatsapp: null, p_primary_area: 'South',
  }, 'AREA_NOT_CONFIGURED_FOR_BRANCH');

  const riderA = await rpcOk(staffA, 'staff_create_rider', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
    p_full_name: 'CI Branch A Rider', p_phone: '03000000992', p_pin: '135790',
    p_photo_url: null, p_email: null, p_whatsapp: null, p_primary_area: areaAName,
  });
  assert.equal(riderA.branch_id, BRANCH_A);
  assert.ok(riderA.link_token);

  const visibleToBBefore = await rpcOk(staffB, 'staff_list_riders', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
  });
  assert.deepEqual(visibleToBBefore, []);

  const riderB = await rpcOk(staffB, 'staff_create_rider', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
    p_full_name: 'CI Branch B Rider', p_phone: '03000000993', p_pin: '135791',
    p_photo_url: null, p_email: null, p_whatsapp: null, p_primary_area: 'South',
  });
  assert.equal(riderB.branch_id, BRANCH_B);

  const visibleToA = await rpcOk(staffA, 'staff_list_riders', {
    p_session_id: loginA.session.id, p_tab_secret: staffTabA,
  });
  const visibleToB = await rpcOk(staffB, 'staff_list_riders', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
  });
  assert.deepEqual(visibleToA.map(x => x.id), [riderA.rider_id]);
  assert.deepEqual(visibleToB.map(x => x.id), [riderB.rider_id]);

  await rpcFails(staffB, 'staff_assign_existing_rider', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
    p_rider_id: riderA.rider_id, p_primary_area: 'South',
  }, 'RIDER_ALREADY_ASSIGNED_TO_BRANCH');

  // One identity deliberately holding two active branch sessions must not trigger ambiguous dispatch.
  const closeB = await rpcOk(staffB, 'staff_close_shift', {
    p_session_id: loginB.session.id, p_tab_secret: staffTabB,
  });
  assert.equal(closeB.ok, true);

  const loginBShared = await rpcOk(staffA, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_NAME,
    p_pin: PIN,
    p_activation_code: '',
    p_tab_secret: staffTabBShared,
    p_silent: false,
    p_device_token: deviceTokenA,
    p_branch_id: BRANCH_B,
  });
  assert.equal(loginBShared.session?.branch_id, BRANCH_B);
  assert.notEqual(loginBShared.session.id, loginB.session.id);

  const ambiguousDispatch = await rpcOk(staffA, 'dispatch_waiting_deliveries', {
    p_restaurant_id: RESTAURANT_ID, p_limit: 10,
  });
  assert.equal(ambiguousDispatch.reason, 'branch_selection_required',
    'Automatic dispatch must fail closed when one Auth identity owns active sessions in multiple branches');

  const riderListBShared = await rpcOk(staffA, 'staff_list_riders', {
    p_session_id: loginBShared.session.id, p_tab_secret: staffTabBShared,
  });
  assert.deepEqual(riderListBShared.map(x => x.id), [riderB.rider_id]);

  const resumedSharedA = await rpcOk(staffA, 'staff_resume', { p_tab_secret: staffTabA });
  const resumedSharedB = await rpcOk(staffA, 'staff_resume', { p_tab_secret: staffTabBShared });
  assert.equal(resumedSharedA.session?.id, loginA.session.id);
  assert.equal(resumedSharedB.session?.id, loginBShared.session.id);
  assert.equal((await rpcOk(staffB, 'staff_resume', { p_tab_secret: staffTabB })).ok, false);

  // Rider portal uses a distinct, real Supabase-issued anonymous identity.
  const riderAuth = await signInAnonymously('rider-branch-a');
  const riderPhotoPath = `${riderA.rider_id}/ci-rider-${randomUUID()}.png`;
  const staffRiderPhotoUpload = await storageRequest(
    staffA, 'POST', storageObjectEndpoint('rider-photos', riderPhotoPath), pngBytes, 'image/png',
  );
  assert.equal(staffRiderPhotoUpload.ok, false, 'Restaurant staff must not upload into rider-private photo folder');
  assert.ok(staffRiderPhotoUpload.status >= 400);
  const staffRiderPhotoInfo = await storageInfo(riderAuth, 'rider-photos', riderPhotoPath);
  assert.equal(staffRiderPhotoInfo.ok, false,
    'Restaurant staff must not create a rider-photo metadata row');

  const riderLogin = await rpcOk(riderAuth, 'rider_portal_login', {
    p_restaurant_id: RESTAURANT_ID,
    p_link_token: riderA.link_token,
    p_pin: '135790',
  });
  assert.equal(riderLogin.branch_id, BRANCH_A);
  const portalToken = riderLogin.portal_token;
  assert.ok(portalToken);

  assert.equal(await rpcOk(riderAuth, 'is_actor_for_session', { p_session_id: loginA.session.id }), true);
  assert.equal(await rpcOk(riderAuth, 'is_actor_for_session', { p_session_id: loginBShared.session.id }), false);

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
  assert.equal(profile.primary_area, areaAName);

  await uploadStorageFixture(riderAuth, 'rider-photos', riderPhotoPath, pngBytes);
  await assertPublicStorageObject('rider-photos', riderPhotoPath, pngBytes);
  // As above, confirm effective file access rather than relying on HTTP status alone.
  await storageRequest(staffA, 'DELETE', 'object/rider-photos', { prefixes: [riderPhotoPath] });
  await assertPublicStorageObject('rider-photos', riderPhotoPath, pngBytes);
  const riderInfoAfterStaffDelete = await storageInfo(riderAuth, 'rider-photos', riderPhotoPath);
  assert.ok(riderInfoAfterStaffDelete.ok,
    'Restaurant staff delete attempt must leave the rider-owned photo row intact');
  await removeStorageFixture(riderAuth, 'rider-photos', riderPhotoPath);
  const riderPhotoIndex = createdStorageObjects.findIndex(x => x.bucket === 'rider-photos' && x.path === riderPhotoPath);
  if (riderPhotoIndex >= 0) createdStorageObjects.splice(riderPhotoIndex, 1);
  const removedRiderPhotoInfo = await storageInfo(riderAuth, 'rider-photos', riderPhotoPath);
  assert.equal(removedRiderPhotoInfo.ok, false,
    'Rider owner delete must remove the photo metadata row (public CDN may briefly cache its old URL)');
  console.log('STAGING_STORAGE_RIDER_ACL_PASS');

  const riderOrders = await rpcOk(riderAuth, 'rider_portal_list_orders', { p_portal_token: portalToken });
  assert.deepEqual(riderOrders, [], 'New synthetic rider should have no delivery orders');
  const duty = await rpcOk(riderAuth, 'rider_portal_set_duty', {
    p_portal_token: portalToken, p_duty_status: 'AVAILABLE',
  });
  assert.equal(duty.ok, true);

  const resumedRider = await rpcOk(riderAuth, 'rider_portal_resume', {
    p_restaurant_id: RESTAURANT_ID,
    p_link_token: riderA.link_token,
    p_portal_token: portalToken,
  });
  assert.equal(resumedRider.branch_id, BRANCH_A);

  // Verify the same five-attempt PIN budget works for branch-aware login.
  const rateLimitAuth = await signInAnonymously('staff-rate-limit');
  for (let i = 0; i < 5; i++) {
    await rpcFails(rateLimitAuth, 'staff_login_branch', {
      p_restaurant_name: RESTAURANT_NAME,
      p_pin: '000000',
      p_activation_code: '',
      p_tab_secret: randomUUID(),
      p_silent: false,
      p_device_token: randomUUID(),
      p_branch_id: BRANCH_A,
    }, 'INVALID_PIN');
  }
  await rpcFails(rateLimitAuth, 'staff_login_branch', {
    p_restaurant_name: RESTAURANT_NAME,
    p_pin: PIN,
    p_activation_code: '',
    p_tab_secret: randomUUID(),
    p_silent: false,
    p_device_token: randomUUID(),
    p_branch_id: BRANCH_A,
  }, 'STAFF_LOGIN_TEMPORARILY_BLOCKED');

  console.log('STAGING_MULTIBRANCH_AUTH_SMOKE_PASS', JSON.stringify({
    staff_branch_a_auth_user_id: staffA.userId,
    staff_branch_b_auth_user_id: staffB.userId,
    rider_auth_user_id: riderAuth.userId,
    rate_limit_auth_user_id: rateLimitAuth.userId,
    branch_a_session_id: loginA.session.id,
    branch_b_initial_session_id: loginB.session.id,
    branch_b_shared_identity_session_id: loginBShared.session.id,
    branch_a_rider_id: riderA.rider_id,
    branch_b_rider_id: riderB.rider_id,
    auth_user_ids: createdAuthUsers,
    passed: [
      'real anonymous Auth sign-ins with independent branch identities',
      'PIN-verified branch discovery',
      'concurrent branch sessions with separate tab identities and tab secrets',
      'branch-specific staff resume',
      'branch-specific delivery-area lists',
      'cross-branch logout cannot detach another tab identity',
      'direct Data API RLS isolation for menu, deals, delivery areas and orders',
      'customer order submission routes through each branch QR secret and session',
      'menu size choices clone into independent branch options and prices',
      'required sizes, server-authoritative variant prices and recipe multipliers are enforced',
      'cross-branch variant IDs are rejected and variant RLS remains isolated',
      'customer Data API reads remain isolated to the QR-selected branch',
      'Realtime order events reach only staff assigned to the matching branch session',
      'restaurant logo Storage upload/read/delete and cross-branch staff denial',
      'rider photo Storage upload/read/delete and non-rider staff denial',
      'cross-branch rider visibility and assignment denial',
      'rider profile cannot change staff-approved primary area',
      'rider login, resume and branch identity isolation',
      'ambiguous dispatch fails closed when one identity owns active sessions in multiple branches',
      'shared per-user PIN rate limit',
    ],
  }));
} catch (error) {
  console.error('STAGING_MULTIBRANCH_AUTH_SMOKE_FAILED', error?.stack || error);
  console.log('STAGING_AUTH_USER_IDS_FOR_CLEANUP', JSON.stringify(createdAuthUsers));
  process.exitCode = 1;
} finally {
  for (const item of [...createdStorageObjects].reverse()) {
    try {
      await removeStorageFixture(item.auth, item.bucket, item.path);
      console.log(`STAGING_STORAGE_CLEANED ${item.bucket}/${item.path}`);
    } catch (cleanupError) {
      console.error(`STAGING_STORAGE_CLEANUP_FAILED ${item.bucket}/${item.path}`, cleanupError?.message || cleanupError);
    }
  }
  for (const item of realtimeChannels) {
    try { await item.client.removeChannel(item.channel); }
    catch (cleanupError) { console.warn('Realtime channel cleanup failed:', cleanupError?.message || cleanupError); }
  }
  for (const client of realtimeClients) {
    try { await client.removeAllChannels(); } catch {}
  }
}
