-- Branch foundation contract test (PostgreSQL 16).
-- This is an isolated contract fixture, NOT a substitute for running the
-- production migration/RPCs against an isolated Supabase project.
-- It verifies the required relational invariants before implementation is merged.
\set ON_ERROR_STOP 1

create table restaurants (
  id text primary key
);
create table restaurant_branches (
  id uuid primary key,
  restaurant_id text not null references restaurants(id),
  branch_name text not null,
  is_active boolean not null default true,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  unique (id, restaurant_id)
);
create unique index restaurant_branches_one_active_default_idx
  on restaurant_branches (restaurant_id)
  where is_default = true and is_active = true;

create table sessions (
  id uuid primary key,
  restaurant_id text not null references restaurants(id),
  branch_id uuid,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  foreign key (branch_id, restaurant_id)
    references restaurant_branches(id, restaurant_id)
);
create unique index sessions_one_active_branch_idx
  on sessions (restaurant_id, coalesce(branch_id, '00000000-0000-0000-0000-000000000000'::uuid))
  where is_active = true;

-- Canonical branch-owned configuration must not use session_id as its owner.
create table branch_menu_items (
  id uuid primary key,
  restaurant_id text not null,
  branch_id uuid not null,
  name text not null,
  price numeric(10,2) not null check (price >= 0),
  foreign key (branch_id, restaurant_id)
    references restaurant_branches(id, restaurant_id)
);
create table branch_deals (
  id uuid primary key,
  restaurant_id text not null,
  branch_id uuid not null,
  name text not null,
  price numeric(10,2) not null check (price >= 0),
  foreign key (branch_id, restaurant_id)
    references restaurant_branches(id, restaurant_id)
);
create table branch_delivery_areas (
  id uuid primary key,
  restaurant_id text not null,
  branch_id uuid not null,
  name text not null,
  charge numeric(10,2) not null default 0 check (charge >= 0),
  foreign key (branch_id, restaurant_id)
    references restaurant_branches(id, restaurant_id)
);

do $$
declare
  restaurant text := 'TEST_RESTAURANT';
  branch_a uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  branch_b uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  session_a uuid := '11111111-1111-4111-8111-111111111111';
  session_b uuid := '22222222-2222-4222-8222-222222222222';
  menu_a uuid := '33333333-3333-4333-8333-333333333333';
  menu_b uuid := '44444444-4444-4444-8444-444444444444';
  v_count integer;
begin
  insert into restaurants values (restaurant);
  insert into restaurant_branches(id,restaurant_id,branch_name) values
    (branch_a,restaurant,'Branch A'),(branch_b,restaurant,'Branch B');

  -- Two branches of one restaurant can run concurrently.
  insert into sessions(id,restaurant_id,branch_id) values
    (session_a,restaurant,branch_a),(session_b,restaurant,branch_b);

  -- Legacy branchless single-branch sessions retain their one-active-session guard.
  insert into sessions(id,restaurant_id,branch_id)
    values ('12121212-1212-4121-8121-121212121212',restaurant,null);
  begin
    insert into sessions(id,restaurant_id,branch_id)
      values ('13131313-1313-4131-8131-131313131313',restaurant,null);
    raise exception 'FAIL: duplicate legacy branchless active session was accepted';
  exception when unique_violation then
    null;
  end;

  -- A second active session for the same branch must be rejected.
  begin
    insert into sessions(id,restaurant_id,branch_id)
    values ('55555555-5555-4555-8555-555555555555',restaurant,branch_a);
    raise exception 'FAIL: duplicate active session for one branch was accepted';
  exception when unique_violation then
    null;
  end;

  -- A branch from another restaurant must not be attachable.
  insert into restaurants values ('OTHER_RESTAURANT');
  begin
    insert into sessions(id,restaurant_id,branch_id)
    values ('66666666-6666-4666-8666-666666666666','OTHER_RESTAURANT',branch_a);
    raise exception 'FAIL: cross-restaurant branch link was accepted';
  exception when foreign_key_violation then
    null;
  end;

  -- Each branch can maintain a distinct menu, deal and delivery charge.
  insert into branch_menu_items values
    (menu_a,restaurant,branch_a,'A-only item',100),
    (menu_b,restaurant,branch_b,'B-only item',250);
  insert into branch_deals values
    ('77777777-7777-4777-8777-777777777777',restaurant,branch_a,'A deal',80),
    ('88888888-8888-4888-8888-888888888888',restaurant,branch_b,'B deal',200);
  insert into branch_delivery_areas values
    ('99999999-9999-4999-8999-999999999999',restaurant,branch_a,'A zone',50),
    ('aaaaaaaa-0000-4000-8000-000000000001',restaurant,branch_b,'B zone',120);

  select count(*) into v_count from branch_menu_items where branch_id=branch_a and name='B-only item';
  if v_count <> 0 then raise exception 'FAIL: Branch B menu leaked into Branch A'; end if;
  select count(*) into v_count from branch_deals where branch_id=branch_b and name='A deal';
  if v_count <> 0 then raise exception 'FAIL: Branch A deal leaked into Branch B'; end if;
  select count(*) into v_count from branch_delivery_areas where branch_id=branch_a and name='B zone';
  if v_count <> 0 then raise exception 'FAIL: Branch B delivery area leaked into Branch A'; end if;

  raise notice 'PASS: concurrent branch sessions, per-branch uniqueness, cross-restaurant FK, and separate branch configuration contract';
end $$;

-- Model an older shift for each branch; the latest source must be chosen by timestamp.
insert into sessions(id,restaurant_id,branch_id,is_active,created_at) values
  ('14141414-1414-4141-8141-141414141414','TEST_RESTAURANT','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',false,now()-interval '2 days'),
  ('15151515-1515-4151-8151-151515151515','TEST_RESTAURANT','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',false,now()-interval '2 days');

-- Session snapshots used by the current counter implementation must also be
-- selected and cloned by branch. A restaurant-wide "latest session" query is
-- explicitly forbidden by this contract.
create table session_menu_items (
  id uuid primary key,
  session_id uuid not null references sessions(id),
  name text not null
);
create table session_deals (
  id uuid primary key,
  session_id uuid not null references sessions(id),
  name text not null
);

insert into session_menu_items values
  ('b1111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','A menu'),
  ('b2222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222','B menu'),
  ('b3333333-3333-4333-8333-333333333333','14141414-1414-4141-8141-141414141414','A old menu'),
  ('b4444444-4444-4444-8444-444444444444','15151515-1515-4151-8151-151515151515','B old menu');
insert into session_deals values
  ('c1111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','A deal'),
  ('c2222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222','B deal'),
  ('c3333333-3333-4333-8333-333333333333','14141414-1414-4141-8141-141414141414','A old deal'),
  ('c4444444-4444-4444-8444-444444444444','15151515-1515-4151-8151-151515151515','B old deal');

do $$
declare
  branch_a uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  branch_b uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  selected_a uuid;
  selected_b uuid;
  v_count integer;
begin
  -- New-shift source must be the latest session for the selected branch.
  select s.id into selected_a from sessions s
    where s.restaurant_id='TEST_RESTAURANT' and s.branch_id=branch_a
    order by s.created_at desc limit 1;
  select s.id into selected_b from sessions s
    where s.restaurant_id='TEST_RESTAURANT' and s.branch_id=branch_b
    order by s.created_at desc limit 1;
  if selected_a <> '11111111-1111-4111-8111-111111111111' then
    raise exception 'FAIL: Branch A selected a different branch session';
  end if;
  if selected_b <> '22222222-2222-4222-8222-222222222222' then
    raise exception 'FAIL: Branch B selected a different branch session';
  end if;

  -- A branch-scoped snapshot copy must never copy the other branch's rows.
  create temporary table cloned_menu(branch_id uuid,name text);
  insert into cloned_menu(branch_id,name)
    select branch_a,mi.name from session_menu_items mi where mi.session_id=selected_a;
  insert into cloned_menu(branch_id,name)
    select branch_b,mi.name from session_menu_items mi where mi.session_id=selected_b;
  select count(*) into v_count from cloned_menu where branch_id=branch_a and name in ('B menu','A old menu');
  if v_count <> 0 then raise exception 'FAIL: Branch A copied another branch or stale menu snapshot'; end if;
  select count(*) into v_count from cloned_menu where branch_id=branch_b and name in ('A menu','B old menu');
  if v_count <> 0 then raise exception 'FAIL: Branch B copied another branch or stale menu snapshot'; end if;
  if (select count(*) from cloned_menu where branch_id=branch_a and name='A menu') <> 1
     or (select count(*) from cloned_menu where branch_id=branch_b and name='B menu') <> 1 then
    raise exception 'FAIL: branch did not copy its own latest menu snapshot';
  end if;

  -- Deals must follow the same branch-scoped snapshot rule as menu items.
  create temporary table cloned_deals(branch_id uuid,name text);
  insert into cloned_deals(branch_id,name)
    select branch_a,d.name from session_deals d where d.session_id=selected_a;
  insert into cloned_deals(branch_id,name)
    select branch_b,d.name from session_deals d where d.session_id=selected_b;
  select count(*) into v_count from cloned_deals
    where branch_id=branch_a and name in ('B deal','A old deal');
  if v_count <> 0 then raise exception 'FAIL: Branch A copied another branch or stale deal snapshot'; end if;
  select count(*) into v_count from cloned_deals
    where branch_id=branch_b and name in ('A deal','B old deal');
  if v_count <> 0 then raise exception 'FAIL: Branch B copied another branch or stale deal snapshot'; end if;
  if (select count(*) from cloned_deals where branch_id=branch_a and name='A deal') <> 1
     or (select count(*) from cloned_deals where branch_id=branch_b and name='B deal') <> 1 then
    raise exception 'FAIL: branch did not copy its own latest deal snapshot';
  end if;

  raise notice 'PASS: branch-scoped previous-session lookup plus menu and deal snapshot isolation';
end $$;

-- New-login branch resolution contract. The live production trigger currently
-- guesses the newest session's branch; the required behavior is explicit branch
-- preservation, single-active-branch auto-resolution only, and fail-closed
-- behavior when no unique branch exists.
create table branch_login_sessions (
  id uuid primary key,
  restaurant_id text not null references restaurants(id),
  branch_id uuid,
  foreign key (branch_id, restaurant_id)
    references restaurant_branches(id, restaurant_id)
);

create function test_resolve_login_branch()
returns trigger language plpgsql as $$
declare
  branch_count integer;
  only_branch uuid;
begin
  if new.branch_id is not null then
    -- Explicitly selected branch is retained only if it belongs to this
    -- restaurant (composite FK) and is currently active.
    if not exists (
      select 1 from restaurant_branches
      where id = new.branch_id
        and restaurant_id = new.restaurant_id
        and is_active = true
    ) then
      raise exception 'INVALID_BRANCH_SELECTION';
    end if;
    return new;
  end if;

  select count(*), min(id::text)::uuid
    into branch_count, only_branch
    from restaurant_branches
    where restaurant_id = new.restaurant_id and is_active = true;

  if branch_count <> 1 then
    raise exception 'BRANCH_SELECTION_REQUIRED';
  end if;

  new.branch_id := only_branch;
  return new;
end;
$$;

create trigger branch_login_sessions_resolve_branch
before insert on branch_login_sessions
for each row execute function test_resolve_login_branch();

do $$
declare
  selected uuid;
begin
  insert into restaurants values
    ('TEST_SINGLE_BRANCH'),('TEST_MULTI_BRANCH'),('TEST_NO_BRANCH');

  insert into restaurant_branches(id,restaurant_id,branch_name,is_active,is_default) values
    ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','TEST_SINGLE_BRANCH','Only Active Branch',true,false),
    ('d0d0d0d0-d0d0-40d0-80d0-d0d0d0d0d0d0','TEST_SINGLE_BRANCH','Inactive Default',false,true),
    ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','TEST_MULTI_BRANCH','Branch One',true,true),
    ('ffffffff-ffff-4fff-8fff-ffffffffffff','TEST_MULTI_BRANCH','Branch Two',true,false);

  -- Explicit selection must win even if another branch/session is newer.
  insert into branch_login_sessions(id,restaurant_id,branch_id)
  values ('abababab-abab-4aba-8aba-abababababab','TEST_MULTI_BRANCH',
          'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee');
  select branch_id into selected from branch_login_sessions
    where id='abababab-abab-4aba-8aba-abababababab';
  if selected <> 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee' then
    raise exception 'FAIL: explicit selected branch was not preserved';
  end if;

  -- Single active branch may be auto-resolved without another UI choice.
  insert into branch_login_sessions(id,restaurant_id,branch_id)
  values ('acacacac-acac-4aca-8aca-acacacacacac','TEST_SINGLE_BRANCH',null);
  select branch_id into selected from branch_login_sessions
    where id='acacacac-acac-4aca-8aca-acacacacacac';
  if selected <> 'dddddddd-dddd-4ddd-8ddd-dddddddddddd' then
    raise exception 'FAIL: single active branch was not auto-resolved';
  end if;

  -- Multi-branch and no-branch restaurants must not be guessed into a branch.
  begin
    insert into branch_login_sessions(id,restaurant_id,branch_id)
    values ('adadadad-adad-4ada-8ada-adadadadadad','TEST_MULTI_BRANCH',null);
    raise exception 'FAIL: ambiguous multi-branch login was accepted';
  exception when raise_exception then
    if sqlerrm <> 'BRANCH_SELECTION_REQUIRED' then raise; end if;
  end;

  begin
    insert into branch_login_sessions(id,restaurant_id,branch_id)
    values ('aeaeaeae-aeae-4aea-8aea-aeaeaeaeaeae','TEST_NO_BRANCH',null);
    raise exception 'FAIL: login without a provisioned branch was accepted';
  exception when raise_exception then
    if sqlerrm <> 'BRANCH_SELECTION_REQUIRED' then raise; end if;
  end;

  raise notice 'PASS: explicit branch selection, single-branch auto-resolution, ambiguous/no-branch fail-closed contract';
end $$;


-- Default-branch provisioning contract:
-- Model the required idempotent behavior, then prove repeat provisioning
-- retains the same active default branch and never creates a duplicate.
create function test_provision_default_branch(p_restaurant_id text)
returns uuid language plpgsql as $$
declare
  v_branch_id uuid;
  v_active_count integer;
begin
  select count(*), min(id::text)::uuid
    into v_active_count, v_branch_id
    from restaurant_branches
    where restaurant_id=p_restaurant_id and is_active and is_default;

  if v_active_count > 1 then
    raise exception 'MULTIPLE_ACTIVE_DEFAULT_BRANCHES';
  elsif v_active_count = 1 then
    return v_branch_id;
  end if;

  -- If no active default exists, reuse an active branch if one exists;
  -- otherwise create the first Main Branch.
  select id into v_branch_id
    from restaurant_branches
    where restaurant_id=p_restaurant_id and is_active
    order by created_at asc, id asc limit 1;

  if v_branch_id is not null then
    update restaurant_branches set is_default=true
      where id=v_branch_id and restaurant_id=p_restaurant_id;
    return v_branch_id;
  end if;

  v_branch_id := 'abab0001-abab-4001-8001-abab00000001';
  insert into restaurant_branches(id,restaurant_id,branch_name,is_active,is_default)
  values (v_branch_id,p_restaurant_id,'Main Branch',true,true);
  return v_branch_id;
end;
$$;

do $$
declare
  first_id uuid;
  second_id uuid;
  active_defaults integer;
begin
  insert into restaurants values ('TEST_PROVISIONING');

  first_id := test_provision_default_branch('TEST_PROVISIONING');
  second_id := test_provision_default_branch('TEST_PROVISIONING');

  if first_id <> second_id
     or first_id <> 'abab0001-abab-4001-8001-abab00000001'::uuid then
    raise exception 'FAIL: repeated provisioning changed default branch identity';
  end if;

  -- An inactive historical default may coexist with one active default.
  insert into restaurant_branches(id,restaurant_id,branch_name,is_active,is_default)
  values ('abab0002-abab-4002-8002-abab00000002','TEST_PROVISIONING','Old Branch',false,true);

  -- A second active default must fail closed at the database boundary.
  begin
    insert into restaurant_branches(id,restaurant_id,branch_name,is_active,is_default)
    values ('abab0003-abab-4003-8003-abab00000003','TEST_PROVISIONING','Second Default',true,true);
    raise exception 'FAIL: duplicate active default branch was accepted';
  exception when unique_violation then
    null;
  end;

  select count(*) into active_defaults from restaurant_branches
  where restaurant_id='TEST_PROVISIONING' and is_active and is_default;
  if active_defaults <> 1 then
    raise exception 'FAIL: restaurant does not have exactly one active default';
  end if;

  -- If a restaurant already has an active branch but no active default,
  -- provisioning must promote that existing branch instead of adding a new one.
  insert into restaurants values ('TEST_EXISTING_BRANCH');
  insert into restaurant_branches(id,restaurant_id,branch_name,is_active,is_default)
  values ('abab0004-abab-4004-8004-abab00000004','TEST_EXISTING_BRANCH','Existing Branch',true,false);
  first_id := test_provision_default_branch('TEST_EXISTING_BRANCH');
  if first_id <> 'abab0004-abab-4004-8004-abab00000004'::uuid
     or (select count(*) from restaurant_branches
         where restaurant_id='TEST_EXISTING_BRANCH' and is_active and is_default) <> 1 then
    raise exception 'FAIL: provisioning did not preserve and promote existing active branch';
  end if;

  raise notice 'PASS: idempotent default-branch provisioning and one-active-default constraint';
end $$;


-- Extend the branch snapshot contract to every configuration category copied
-- by the current shift-creation path. This remains a contract fixture, not a
-- test of the live Supabase RPC.
create table session_delivery_areas (
  id uuid primary key,
  session_id uuid not null references sessions(id),
  name text not null,
  charge numeric(10,2) not null
);
create table session_theme (
  session_id uuid primary key references sessions(id),
  theme_key text not null
);
create table session_costing (
  id uuid primary key,
  session_id uuid not null references sessions(id),
  item_name text not null,
  unit_cost numeric(10,2) not null
);
create table session_inventory (
  id uuid primary key,
  session_id uuid not null references sessions(id),
  ingredient_name text not null,
  quantity numeric(10,2) not null
);
create table session_recipes (
  id uuid primary key,
  session_id uuid not null references sessions(id),
  recipe_name text not null
);

insert into session_delivery_areas values
  ('d1111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','A delivery zone',40),
  ('d2222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222','B delivery zone',90),
  ('d3333333-3333-4333-8333-333333333333','14141414-1414-4141-8141-141414141414','A old zone',30),
  ('d4444444-4444-4444-8444-444444444444','15151515-1515-4151-8151-151515151515','B old zone',80);
insert into session_theme values
  ('11111111-1111-4111-8111-111111111111','branch-a-theme'),
  ('22222222-2222-4222-8222-222222222222','branch-b-theme');
insert into session_costing values
  ('e1111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','A ingredient',12),
  ('e2222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222','B ingredient',25);
insert into session_inventory values
  ('f1111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','A stock',100),
  ('f2222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222','B stock',200);
insert into session_recipes values
  ('a1111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','A recipe'),
  ('a2222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222','B recipe');

do $$
declare
  branch_a uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  branch_b uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  source_a uuid := '11111111-1111-4111-8111-111111111111';
  source_b uuid := '22222222-2222-4222-8222-222222222222';
  v_count integer;
begin
  create temporary table cloned_delivery(branch_id uuid,name text,charge numeric);
  insert into cloned_delivery select branch_a,name,charge from session_delivery_areas where session_id=source_a;
  insert into cloned_delivery select branch_b,name,charge from session_delivery_areas where session_id=source_b;
  if exists(select 1 from cloned_delivery where branch_id=branch_a and name like 'B %')
     or exists(select 1 from cloned_delivery where branch_id=branch_b and name like 'A %') then
    raise exception 'FAIL: delivery-area snapshot crossed branch boundary';
  end if;
  if not exists(select 1 from cloned_delivery where branch_id=branch_a and name='A delivery zone' and charge=40)
     or not exists(select 1 from cloned_delivery where branch_id=branch_b and name='B delivery zone' and charge=90) then
    raise exception 'FAIL: branch delivery-area charge snapshot was not preserved';
  end if;

  create temporary table cloned_theme(branch_id uuid,theme_key text);
  insert into cloned_theme select branch_a,theme_key from session_theme where session_id=source_a;
  insert into cloned_theme select branch_b,theme_key from session_theme where session_id=source_b;
  if not exists(select 1 from cloned_theme where branch_id=branch_a and theme_key='branch-a-theme')
     or not exists(select 1 from cloned_theme where branch_id=branch_b and theme_key='branch-b-theme')
     or (select count(*) from cloned_theme) <> 2 then
    raise exception 'FAIL: theme snapshot crossed or disappeared between branches';
  end if;

  create temporary table cloned_costing(branch_id uuid,item_name text);
  insert into cloned_costing select branch_a,item_name from session_costing where session_id=source_a;
  insert into cloned_costing select branch_b,item_name from session_costing where session_id=source_b;
  if exists(select 1 from cloned_costing where branch_id=branch_a and item_name like 'B %')
     or exists(select 1 from cloned_costing where branch_id=branch_b and item_name like 'A %') then
    raise exception 'FAIL: costing snapshot crossed branch boundary';
  end if;

  create temporary table cloned_inventory(branch_id uuid,ingredient_name text);
  insert into cloned_inventory select branch_a,ingredient_name from session_inventory where session_id=source_a;
  insert into cloned_inventory select branch_b,ingredient_name from session_inventory where session_id=source_b;
  if exists(select 1 from cloned_inventory where branch_id=branch_a and ingredient_name like 'B %')
     or exists(select 1 from cloned_inventory where branch_id=branch_b and ingredient_name like 'A %') then
    raise exception 'FAIL: inventory snapshot crossed branch boundary';
  end if;

  create temporary table cloned_recipes(branch_id uuid,recipe_name text);
  insert into cloned_recipes select branch_a,recipe_name from session_recipes where session_id=source_a;
  insert into cloned_recipes select branch_b,recipe_name from session_recipes where session_id=source_b;
  if exists(select 1 from cloned_recipes where branch_id=branch_a and recipe_name like 'B %')
     or exists(select 1 from cloned_recipes where branch_id=branch_b and recipe_name like 'A %') then
    raise exception 'FAIL: recipe snapshot crossed branch boundary';
  end if;

  raise notice 'PASS: delivery-area charges, theme, costing, inventory and recipe snapshots remain branch-specific';
end $$;


-- Negative ownership checks on UPDATE as well as INSERT. Composite ownership
-- constraints must remain effective when an existing session/config row is
-- reassigned, not only when it is first created.
do $$
declare
  other_branch uuid := 'abab1001-abab-4101-8101-abab10000001';
begin
  insert into restaurant_branches(id,restaurant_id,branch_name)
  values (other_branch,'OTHER_RESTAURANT','Other Restaurant Branch');

  begin
    update sessions
       set restaurant_id='OTHER_RESTAURANT'
     where id='11111111-1111-4111-8111-111111111111';
    raise exception 'FAIL: session update reassigned a foreign restaurant while retaining its old branch';
  exception when foreign_key_violation then
    null;
  end;

  begin
    insert into branch_menu_items(id,restaurant_id,branch_id,name,price)
    values ('abab1002-abab-4102-8102-abab10000002','TEST_RESTAURANT',other_branch,'Foreign branch menu',1);
    raise exception 'FAIL: menu configuration accepted a branch owned by another restaurant';
  exception when foreign_key_violation then
    null;
  end;

  begin
    insert into branch_deals(id,restaurant_id,branch_id,name,price)
    values ('abab1003-abab-4103-8103-abab10000003','TEST_RESTAURANT',other_branch,'Foreign branch deal',1);
    raise exception 'FAIL: deal configuration accepted a branch owned by another restaurant';
  exception when foreign_key_violation then
    null;
  end;

  begin
    insert into branch_delivery_areas(id,restaurant_id,branch_id,name,charge)
    values ('abab1004-abab-4104-8104-abab10000004','TEST_RESTAURANT',other_branch,'Foreign branch area',1);
    raise exception 'FAIL: delivery area accepted a branch owned by another restaurant';
  exception when foreign_key_violation then
    null;
  end;

  raise notice 'PASS: cross-restaurant ownership remains enforced for session reassignment and branch-owned configuration';
end $$;
