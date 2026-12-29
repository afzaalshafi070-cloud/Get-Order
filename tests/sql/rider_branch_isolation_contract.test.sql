-- Rider branch-isolation contract fixture (PostgreSQL 16).
-- This models the required data/security invariants; it does not execute live RPCs.
\set ON_ERROR_STOP 1

create table restaurants(id text primary key);
create table branches(
  id uuid primary key,
  restaurant_id text not null references restaurants(id),
  active boolean not null default true,
  unique(id, restaurant_id)
);
create table staff_sessions(
  id uuid primary key,
  restaurant_id text not null references restaurants(id),
  branch_id uuid not null,
  active boolean not null default true,
  foreign key(branch_id, restaurant_id) references branches(id, restaurant_id)
);
create table configured_delivery_areas(
  session_id uuid not null references staff_sessions(id),
  area_name text not null,
  primary key(session_id, area_name)
);
create table riders(
  id uuid primary key,
  restaurant_id text not null references restaurants(id),
  branch_id uuid not null,
  active boolean not null default true,
  on_duty boolean not null default true,
  primary_area text,
  foreign key(branch_id, restaurant_id) references branches(id, restaurant_id),
  unique(id, restaurant_id, branch_id)
);
create table rider_area_assignments(
  rider_id uuid not null references riders(id),
  restaurant_id text not null,
  branch_id uuid not null,
  area_name text not null,
  primary key(rider_id, branch_id, area_name),
  foreign key(branch_id, restaurant_id) references branches(id, restaurant_id),
  foreign key(rider_id, restaurant_id, branch_id)
    references riders(id, restaurant_id, branch_id)
);
create table delivery_orders(
  id uuid primary key,
  session_id uuid not null references staff_sessions(id),
  area_name text not null
);

create function assign_rider_area(p_rider uuid, p_staff_session uuid, p_area text)
returns void language plpgsql as $$
declare
  r riders%rowtype;
  s staff_sessions%rowtype;
begin
  select * into strict r from riders where id=p_rider for update;
  select * into strict s from staff_sessions where id=p_staff_session;
  if not s.active or not r.active or r.restaurant_id <> s.restaurant_id
     or r.branch_id <> s.branch_id then
    raise exception 'BRANCH_SCOPE_DENIED';
  end if;
  if not exists (
    select 1 from configured_delivery_areas a
    where a.session_id=s.id and lower(trim(a.area_name))=lower(trim(p_area))
  ) then
    raise exception 'AREA_NOT_CONFIGURED_FOR_BRANCH';
  end if;
  insert into rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
  values(r.id,r.restaurant_id,s.branch_id,lower(trim(p_area)))
  on conflict(rider_id,branch_id,area_name) do nothing;
end;
$$;

-- Rider self-profile edits must not be able to change approved routing.
create function rider_self_edit_primary_area(p_rider uuid,p_requested_area text)
returns void language plpgsql as $$
begin
  update riders set primary_area=primary_area where id=p_rider;
  -- p_requested_area intentionally ignored. Only staff assignment controls routing.
end;
$$;

create function pick_branch_rider(p_order uuid)
returns uuid language sql as $$
  select r.id
  from delivery_orders o
  join staff_sessions s on s.id=o.session_id and s.active
  join rider_area_assignments a
    on a.restaurant_id=s.restaurant_id
   and a.branch_id=s.branch_id
   and a.area_name=lower(trim(o.area_name))
  join riders r
    on r.id=a.rider_id
   and r.restaurant_id=s.restaurant_id
   and r.branch_id=s.branch_id
   and r.active and r.on_duty
  where o.id=p_order
  order by r.id
  limit 1
$$;

do $$
declare
  ra uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  rb uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  sa uuid := '11111111-1111-4111-8111-111111111111';
  sb uuid := '22222222-2222-4222-8222-222222222222';
  rider_a uuid := '33333333-3333-4333-8333-333333333333';
  rider_b uuid := '44444444-4444-4444-8444-444444444444';
  order_a uuid := '55555555-5555-4555-8555-555555555555';
  order_b uuid := '66666666-6666-4666-8666-666666666666';
  picked uuid;
begin
  insert into restaurants values ('R1'),('R2');
  insert into branches values (ra,'R1',true),(rb,'R1',true);
  insert into staff_sessions values (sa,'R1',ra,true),(sb,'R1',rb,true);
  insert into configured_delivery_areas values (sa,'North'),(sb,'South');
  insert into riders(id,restaurant_id,branch_id,primary_area) values
    (rider_a,'R1',ra,'north'),(rider_b,'R1',rb,'south');

  perform assign_rider_area(rider_a,sa,'North');
  perform assign_rider_area(rider_b,sb,'South');

  -- A rider cannot be assigned to an area that is not configured for the staff branch.
  begin
    perform assign_rider_area(rider_a,sa,'South');
    raise exception 'FAIL: unconfigured cross-branch area was accepted';
  exception when raise_exception then
    if sqlerrm <> 'AREA_NOT_CONFIGURED_FOR_BRANCH' then raise; end if;
  end;

  -- Staff from Branch B cannot manage a Branch A rider.
  begin
    perform assign_rider_area(rider_a,sb,'South');
    raise exception 'FAIL: cross-branch staff assignment was accepted';
  exception when raise_exception then
    if sqlerrm <> 'BRANCH_SCOPE_DENIED' then raise; end if;
  end;

  insert into delivery_orders values (order_a,sa,'North'),(order_b,sb,'South');
  picked := pick_branch_rider(order_a);
  if picked is distinct from rider_a then
    raise exception 'FAIL: Branch A dispatch did not choose its assigned rider';
  end if;
  picked := pick_branch_rider(order_b);
  if picked is distinct from rider_b then
    raise exception 'FAIL: Branch B dispatch did not choose its assigned rider';
  end if;

  -- No assignment means no fallback to any restaurant-wide rider.
  delete from rider_area_assignments where rider_id=rider_b;
  picked := pick_branch_rider(order_b);
  if picked is not null then
    raise exception 'FAIL: dispatch fell back to an unassigned rider';
  end if;

  -- A branch from another restaurant cannot be attached to a rider.
  begin
    insert into branches values ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','R2',true);
    insert into riders(id,restaurant_id,branch_id)
    values ('77777777-7777-4777-8777-777777777777','R1','cccccccc-cccc-4ccc-8ccc-cccccccccccc');
    raise exception 'FAIL: rider accepted a branch owned by another restaurant';
  exception when foreign_key_violation then
    null;
  end;

  -- An assignment tuple cannot claim another restaurant/branch for an existing rider.
  begin
    insert into rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
    values (rider_a,'R2',rb,'South');
    raise exception 'FAIL: rider assignment accepted mismatched ownership tuple';
  exception when foreign_key_violation then
    null;
  end;

  -- Inactive or off-duty riders must never be selected for dispatch.
  update riders set on_duty=false where id=rider_a;
  picked := pick_branch_rider(order_a);
  if picked is not null then
    raise exception 'FAIL: dispatch selected an off-duty rider';
  end if;
  update riders set on_duty=true, active=false where id=rider_a;
  picked := pick_branch_rider(order_a);
  if picked is not null then
    raise exception 'FAIL: dispatch selected an inactive rider';
  end if;

  -- Self-edit request must not overwrite the staff-approved routing area.
  perform rider_self_edit_primary_area(rider_a,'South');
  if (select primary_area from riders where id=rider_a) is distinct from 'north' then
    raise exception 'FAIL: rider self-edit changed approved routing area';
  end if;

  raise notice 'PASS: branch-bound rider assignments, configured-area validation, branch-only dispatch, no fallback, and protected primary area';
end $$;
