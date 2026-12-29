-- Get Order: secure menu size/variant support.
-- Depends on the multi-branch session model: each outlet has a separate active session.
-- Customer portal visuals are unchanged; options are only shown for menu items that enable them.

ALTER TABLE public.menu_items
  ADD COLUMN IF NOT EXISTS catalog_key uuid NOT NULL DEFAULT gen_random_uuid();

CREATE UNIQUE INDEX IF NOT EXISTS menu_items_id_session_key
  ON public.menu_items (id, session_id);
CREATE UNIQUE INDEX IF NOT EXISTS menu_items_session_catalog_key_uidx
  ON public.menu_items (session_id, catalog_key);

CREATE TABLE IF NOT EXISTS public.menu_item_variants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL REFERENCES public.sessions(id) ON DELETE CASCADE,
  menu_item_id uuid NOT NULL,
  catalog_key uuid NOT NULL,
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 40),
  description text,
  price numeric(10,2) NOT NULL CHECK (price >= 0),
  recipe_multiplier numeric(8,3) NOT NULL DEFAULT 1
    CHECK (recipe_multiplier > 0 AND recipe_multiplier <= 20),
  is_available boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT menu_item_variants_item_session_fkey
    FOREIGN KEY (menu_item_id, session_id)
    REFERENCES public.menu_items(id, session_id) ON DELETE CASCADE,
  CONSTRAINT menu_item_variants_catalog_session_fkey
    FOREIGN KEY (catalog_key, session_id)
    REFERENCES public.menu_items(catalog_key, session_id) ON DELETE CASCADE
);

ALTER TABLE public.menu_item_variants
  ADD COLUMN IF NOT EXISTS catalog_key uuid;

UPDATE public.menu_item_variants v
SET catalog_key=m.catalog_key
FROM public.menu_items m
WHERE m.id=v.menu_item_id
  AND m.session_id=v.session_id
  AND v.catalog_key IS NULL;

ALTER TABLE public.menu_item_variants
  ALTER COLUMN catalog_key SET NOT NULL;

DO $variant_fk$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.menu_item_variants'::regclass
      AND conname='menu_item_variants_catalog_session_fkey'
  ) THEN
    ALTER TABLE public.menu_item_variants
      ADD CONSTRAINT menu_item_variants_catalog_session_fkey
      FOREIGN KEY (catalog_key, session_id)
      REFERENCES public.menu_items(catalog_key, session_id)
      ON DELETE CASCADE;
  END IF;
END
$variant_fk$;

CREATE UNIQUE INDEX IF NOT EXISTS menu_item_variants_item_name_uidx
  ON public.menu_item_variants (session_id, menu_item_id, lower(name));
CREATE INDEX IF NOT EXISTS menu_item_variants_session_item_order_idx
  ON public.menu_item_variants (session_id, menu_item_id, sort_order);

ALTER TABLE public.menu_item_variants ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS menu_item_variants_select ON public.menu_item_variants;
DROP POLICY IF EXISTS menu_item_variants_staff_insert ON public.menu_item_variants;
DROP POLICY IF EXISTS menu_item_variants_staff_update ON public.menu_item_variants;
DROP POLICY IF EXISTS menu_item_variants_staff_delete ON public.menu_item_variants;
CREATE POLICY menu_item_variants_select
  ON public.menu_item_variants FOR SELECT TO authenticated
  USING (
    public.is_staff_for_session(session_id)
    OR EXISTS (
      SELECT 1 FROM public.customer_access ca
      WHERE ca.session_id = menu_item_variants.session_id
        AND ca.user_id = (SELECT auth.uid())
    )
  );

REVOKE ALL ON TABLE public.menu_item_variants FROM anon, authenticated;
GRANT SELECT ON TABLE public.menu_item_variants TO authenticated;
GRANT ALL ON TABLE public.menu_item_variants TO service_role;

-- Every write is mediated by the staff-checked RPC below. Direct client writes are
-- intentionally not granted, even though customer/staff reads remain RLS-scoped.

CREATE OR REPLACE FUNCTION public.staff_replace_menu_item_variants(
  p_session_id uuid,
  p_menu_item_id uuid,
  p_variants jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_item public.menu_items%ROWTYPE;
  v_variant jsonb;
  v_name text;
  v_description text;
  v_price numeric(10,2);
  v_multiplier numeric(8,3);
  v_available boolean;
  v_count integer := 0;
BEGIN
  IF NOT public.is_staff_for_session(p_session_id) THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;
  SELECT * INTO v_item
  FROM public.menu_items
  WHERE id=p_menu_item_id AND session_id=p_session_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Menu item not found'; END IF;

  IF p_variants IS NULL OR jsonb_typeof(p_variants) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Invalid menu options';
  END IF;
  IF jsonb_array_length(p_variants) > 12 THEN
    RAISE EXCEPTION 'Invalid menu options';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_variants) x
    GROUP BY lower(btrim(coalesce(x->>'name','')))
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Duplicate menu option name';
  END IF;

  DELETE FROM public.menu_item_variants
  WHERE session_id=p_session_id AND menu_item_id=p_menu_item_id;

  FOR v_variant IN SELECT value FROM jsonb_array_elements(p_variants)
  LOOP
    v_name := btrim(coalesce(v_variant->>'name',''));
    v_description := nullif(btrim(coalesce(v_variant->>'description','')),'');
    BEGIN
      v_price := (v_variant->>'price')::numeric(10,2);
      v_multiplier := coalesce(nullif(v_variant->>'recipe_multiplier','')::numeric,1);
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid menu option price or recipe multiplier';
    END;
    v_available := coalesce((v_variant->>'is_available')::boolean,true);

    IF length(v_name) < 1 OR length(v_name) > 40
       OR v_price < 0
       OR v_multiplier <= 0 OR v_multiplier > 20
       OR (v_description IS NOT NULL AND length(v_description)>120) THEN
      RAISE EXCEPTION 'Invalid menu option details';
    END IF;

    INSERT INTO public.menu_item_variants(
      session_id, menu_item_id, catalog_key, name, description,
      price, recipe_multiplier, is_available, sort_order
    ) VALUES (
      p_session_id, p_menu_item_id, v_item.catalog_key, v_name, v_description,
      v_price, v_multiplier, v_available, v_count
    );
    v_count := v_count + 1;
  END LOOP;

  RETURN jsonb_build_object('ok',true,'menu_item_id',p_menu_item_id,'count',v_count);
END;
$function$;

REVOKE ALL ON FUNCTION public.staff_replace_menu_item_variants(uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.staff_replace_menu_item_variants(uuid,uuid,jsonb) TO authenticated, service_role;

-- Preserve size/price configuration when a branch starts a new shift. When a new
-- outlet is first initialised from the default outlet, it gets a separate copy and
-- can then change its own prices/options without affecting the source branch.
CREATE OR REPLACE FUNCTION public.inherit_menu_item_catalog_key()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_catalog_key uuid;
  v_restaurant_id text;
  v_branch_id uuid;
BEGIN
  SELECT restaurant_id, branch_id INTO v_restaurant_id, v_branch_id
  FROM public.sessions WHERE id=NEW.session_id;
  IF NOT FOUND THEN RETURN NEW; END IF;

  SELECT source_item.catalog_key INTO v_catalog_key
  FROM public.menu_items source_item
  JOIN public.sessions source_session ON source_session.id=source_item.session_id
  LEFT JOIN public.restaurant_branches source_branch ON source_branch.id=source_session.branch_id
  WHERE source_session.restaurant_id=v_restaurant_id
    AND source_session.id<>NEW.session_id
    AND source_item.category IS NOT DISTINCT FROM NEW.category
    AND source_item.name IS NOT DISTINCT FROM NEW.name
    AND source_item.sort_order=NEW.sort_order
    AND (
      source_session.branch_id=v_branch_id
      OR coalesce(source_branch.is_default,false)
    )
  ORDER BY (source_session.branch_id=v_branch_id) DESC,
           source_session.created_at DESC,
           source_item.created_at DESC
  LIMIT 1;

  IF v_catalog_key IS NOT NULL THEN
    NEW.catalog_key := v_catalog_key;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.copy_menu_item_variants_after_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_restaurant_id text;
  v_branch_id uuid;
  v_source_session_id uuid;
BEGIN
  SELECT restaurant_id, branch_id INTO v_restaurant_id, v_branch_id
  FROM public.sessions WHERE id=NEW.session_id;
  IF NOT FOUND THEN RETURN NEW; END IF;

  SELECT source_variant.session_id INTO v_source_session_id
  FROM public.menu_item_variants source_variant
  JOIN public.menu_items source_item
    ON source_item.id=source_variant.menu_item_id
   AND source_item.session_id=source_variant.session_id
  JOIN public.sessions source_session ON source_session.id=source_variant.session_id
  LEFT JOIN public.restaurant_branches source_branch ON source_branch.id=source_session.branch_id
  WHERE source_item.catalog_key=NEW.catalog_key
    AND source_variant.session_id<>NEW.session_id
    AND source_session.restaurant_id=v_restaurant_id
    AND (
      source_session.branch_id=v_branch_id
      OR coalesce(source_branch.is_default,false)
    )
  ORDER BY (source_session.branch_id=v_branch_id) DESC,
           source_session.created_at DESC
  LIMIT 1;

  IF v_source_session_id IS NULL THEN RETURN NEW; END IF;

  INSERT INTO public.menu_item_variants(
    session_id, menu_item_id, catalog_key, name, description,
    price, recipe_multiplier, is_available, sort_order
  )
  SELECT NEW.session_id, NEW.id, NEW.catalog_key, v.name, v.description,
         v.price, v.recipe_multiplier, v.is_available, v.sort_order
  FROM public.menu_item_variants v
  WHERE v.session_id=v_source_session_id
    AND v.catalog_key=NEW.catalog_key
  ON CONFLICT DO NOTHING;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.inherit_menu_item_catalog_key() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.copy_menu_item_variants_after_insert() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS menu_item_inherit_catalog_key ON public.menu_items;
CREATE TRIGGER menu_item_inherit_catalog_key
  BEFORE INSERT ON public.menu_items
  FOR EACH ROW EXECUTE FUNCTION public.inherit_menu_item_catalog_key();

DROP TRIGGER IF EXISTS menu_item_copy_variants_after_insert ON public.menu_items;
CREATE TRIGGER menu_item_copy_variants_after_insert
  AFTER INSERT ON public.menu_items
  FOR EACH ROW EXECUTE FUNCTION public.copy_menu_item_variants_after_insert();

CREATE OR REPLACE FUNCTION public.place_customer_order(p_session_id uuid, p_table_id text, p_items jsonb, p_note text DEFAULT ''::text, p_fulfillment text DEFAULT NULL::text, p_customer_name text DEFAULT NULL::text, p_customer_phone text DEFAULT NULL::text, p_customer_address text DEFAULT NULL::text, p_area_name text DEFAULT NULL::text)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  uid uuid := auth.uid();
  s sessions%rowtype;
  item jsonb;
  v_item_id uuid;
  v_variant_id uuid;
  v_variant_name text;
  v_variant_description text;
  v_recipe_multiplier numeric(8,3) := 1;
  v_has_variants boolean := false;
  qty int;
  v_name text;
  v_price numeric(10,2);
  typ text;
  v_rows jsonb := '[]'::jsonb;
  subtotal numeric(10,2) := 0;
  tax numeric(10,2) := 0;
  delivery numeric(10,2) := 0;
  total numeric(10,2) := 0;
  area_charge numeric(10,2);
  o orders%rowtype;
  c int;
begin
  if uid is null then raise exception 'Authentication required'; end if;
  select * into s from sessions where id = p_session_id and is_active = true;
  if not found or not exists(select 1 from customer_access ca where ca.session_id = p_session_id and ca.table_id = trim(p_table_id) and ca.user_id = uid) then
    raise exception 'Customer session expired';
  end if;
  perform ensure_restaurant_plan_access(s.restaurant_id, s.restaurant_name);
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 30 then
    raise exception 'Invalid order items';
  end if;
  if length(coalesce(p_note, '')) > 1000 then raise exception 'Note too long'; end if;
  if p_fulfillment not in ('delivery', 'takeaway') and p_fulfillment is not null then raise exception 'Invalid fulfillment'; end if;
  if p_fulfillment = 'delivery' and lower(trim(p_table_id)) <> 'takeaway' then raise exception 'Delivery is only available from delivery/takeaway QR'; end if;
  if p_fulfillment = 'takeaway' and lower(trim(p_table_id)) <> 'takeaway' then raise exception 'Invalid takeaway order'; end if;
  select count(*) into c from orders where customer_user_id = uid and created_at > now() - interval '60 seconds';
  if c >= 5 then raise exception 'RATE_LIMIT'; end if;
  if p_fulfillment = 'delivery' then
    if coalesce(trim(p_customer_name), '') = '' or coalesce(trim(p_customer_phone), '') = '' or coalesce(trim(p_customer_address), '') = '' or coalesce(trim(p_area_name), '') = '' then
      raise exception 'Delivery details required';
    end if;
    select da.charge into area_charge from delivery_areas da
      where da.session_id = p_session_id and lower(trim(da.name)) = lower(trim(p_area_name));
    if not found then raise exception 'Invalid delivery area'; end if;
    delivery := coalesce(area_charge, 0);
  end if;

  for item in select * from jsonb_array_elements(p_items) loop
    qty := greatest(0, least(coalesce((item->>'qty')::int, 0), 20));
    if qty < 1 then raise exception 'Invalid quantity'; end if;
    typ := coalesce(item->>'type', 'item');
    if typ = 'deal' then
      begin v_item_id := (item->>'id')::uuid; exception when others then raise exception 'Invalid deal'; end;
      select d.name, d.price into v_name, v_price from deals d
        where d.id = v_item_id and d.session_id = p_session_id and d.is_active = true
          and (d.valid_from is null or d.valid_from <= current_date)
          and (d.valid_until is null or d.valid_until >= current_date);
      if not found then raise exception 'Deal unavailable'; end if;
      v_rows := v_rows || jsonb_build_array(jsonb_build_object('id', v_item_id, 'name', v_name, 'price', v_price, 'qty', qty, 'type', 'deal'));
    else
      begin v_item_id := (item->>'id')::uuid; exception when others then raise exception 'Invalid menu item'; end;
      select m.name, m.price into v_name, v_price from menu_items m
        where m.id = v_item_id and m.session_id = p_session_id and m.is_available = true;
      if not found then raise exception 'Menu item unavailable'; end if;

      select exists(
        select 1 from public.menu_item_variants v
        where v.session_id = p_session_id and v.menu_item_id = v_item_id
      ) into v_has_variants;

      v_variant_id := null;
      v_variant_name := null;
      v_variant_description := null;
      v_recipe_multiplier := 1;

      if v_has_variants then
        if nullif(item->>'variant_id','') is null then
          raise exception 'MENU_VARIANT_REQUIRED';
        end if;
        begin
          v_variant_id := (item->>'variant_id')::uuid;
        exception when others then
          raise exception 'Invalid menu variant';
        end;
        select v.name, v.description, v.price, v.recipe_multiplier
          into v_variant_name, v_variant_description, v_price, v_recipe_multiplier
        from public.menu_item_variants v
        where v.id = v_variant_id
          and v.session_id = p_session_id
          and v.menu_item_id = v_item_id
          and v.is_available = true;
        if not found then raise exception 'Menu variant unavailable'; end if;
      elsif nullif(item->>'variant_id','') is not null then
        raise exception 'Menu variant unavailable';
      end if;

      v_rows := v_rows || jsonb_build_array(jsonb_build_object(
        'id', v_item_id,
        'name', v_name,
        'price', v_price,
        'qty', qty,
        'type', 'item',
        'variant_id', v_variant_id,
        'variant_name', v_variant_name,
        'variant_description', v_variant_description,
        'cost_multiplier', v_recipe_multiplier
      ));
    end if;
    subtotal := subtotal + (v_price * qty);
  end loop;

  tax := round(subtotal * coalesce(s.tax_percent, 0) / 100, 2);
  total := subtotal + tax + delivery;

  insert into orders(session_id, table_id, items, note, total, delivery_charge, status, fulfillment, customer_name, customer_phone, customer_address, area_name, customer_user_id)
  values(p_session_id, trim(p_table_id), v_rows, coalesce(p_note, ''), total, delivery, 'pending', p_fulfillment,
         nullif(trim(p_customer_name), ''), nullif(trim(p_customer_phone), ''), nullif(trim(p_customer_address), ''), nullif(trim(p_area_name), ''), uid)
  returning * into o;

  if p_fulfillment = 'delivery' then
    perform dispatch_delivery_order(o.id, 15);
    select * into o from orders where id = o.id;
  end if;
  return o;
end $function$;


CREATE OR REPLACE FUNCTION public.deduct_stock_for_order_impl(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_item jsonb;
  v_menu_item_id uuid;
  v_qty integer;
  v_recipe record;
  v_deduct numeric;
  v_cost_multiplier numeric(10,4);
  v_results jsonb := '[]'::jsonb;
  v_already boolean;
BEGIN
  SELECT * INTO v_order
  FROM public.orders
  WHERE id=p_order_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.inventory_log
    WHERE reference_id=p_order_id AND type='usage'
  ) INTO v_already;
  IF v_already THEN
    RETURN jsonb_build_object('ok',true,'message','Already deducted','items','[]'::jsonb);
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(v_order.items)
  LOOP
    BEGIN
      v_menu_item_id := (v_item->>'id')::uuid;
    EXCEPTION WHEN OTHERS THEN
      CONTINUE;
    END;

    v_qty := coalesce((v_item->>'qty')::integer,1);
    IF v_qty<=0 THEN CONTINUE; END IF;

    BEGIN
      v_cost_multiplier := coalesce(nullif(v_item->>'cost_multiplier','')::numeric,1);
    EXCEPTION WHEN OTHERS THEN
      v_cost_multiplier := 1;
    END;
    v_cost_multiplier := greatest(0.01,least(v_cost_multiplier,20));

    FOR v_recipe IN
      SELECT r.quantity,r.raw_material_id,rm.name,rm.current_stock,rm.avg_cost_per_unit
      FROM public.recipes r
      JOIN public.raw_materials rm ON rm.id=r.raw_material_id
      WHERE r.menu_item_id=v_menu_item_id
        AND rm.session_id=v_order.session_id
        AND rm.is_active=true
    LOOP
      v_deduct := v_recipe.quantity*v_qty*v_cost_multiplier;

      UPDATE public.raw_materials
      SET current_stock=current_stock-v_deduct,updated_at=now()
      WHERE id=v_recipe.raw_material_id;

      INSERT INTO public.inventory_log(
        session_id,raw_material_id,type,quantity,unit_cost,reference_id,notes
      ) VALUES (
        v_order.session_id,v_recipe.raw_material_id,'usage',-v_deduct,
        v_recipe.avg_cost_per_unit,p_order_id,
        format('Order usage: %s x %s (recipe multiplier %s)',
          v_qty,coalesce(v_item->>'name','item'),v_cost_multiplier)
      );

      v_results := v_results || jsonb_build_object(
        'material',v_recipe.name,
        'deducted',v_deduct,
        'remaining',v_recipe.current_stock-v_deduct
      );
    END LOOP;
  END LOOP;

  RETURN jsonb_build_object('ok',true,'items',v_results);
END;
$function$;
