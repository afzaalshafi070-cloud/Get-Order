-- Generic option/size pricing for any menu item (pizza sizes, drinks, portions, etc.).
-- Legacy items with no variants continue to use menu_items.price unchanged.
-- Client-supplied prices are never used for order totals.

DO $constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.menu_items'::regclass
      AND conname='menu_items_id_session_key'
  ) THEN
    ALTER TABLE public.menu_items
      ADD CONSTRAINT menu_items_id_session_key UNIQUE (id, session_id);
  END IF;
END
$constraint$;

CREATE TABLE IF NOT EXISTS public.menu_item_variants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL REFERENCES public.sessions(id) ON DELETE CASCADE,
  menu_item_id uuid NOT NULL,
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 40),
  description text,
  price numeric(10,2) NOT NULL CHECK (price >= 0),
  recipe_multiplier numeric(10,4) NOT NULL DEFAULT 1 CHECK (recipe_multiplier > 0 AND recipe_multiplier <= 20),
  is_available boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT menu_item_variants_menu_item_session_fkey
    FOREIGN KEY (menu_item_id, session_id)
    REFERENCES public.menu_items(id, session_id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS menu_item_variants_name_uidx
  ON public.menu_item_variants (menu_item_id, lower(name));
CREATE INDEX IF NOT EXISTS menu_item_variants_session_item_order_idx
  ON public.menu_item_variants (session_id, menu_item_id, sort_order);

ALTER TABLE public.menu_item_variants ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.menu_item_variants FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.menu_item_variants TO authenticated;

DROP POLICY IF EXISTS menu_item_variants_select ON public.menu_item_variants;
CREATE POLICY menu_item_variants_select
ON public.menu_item_variants FOR SELECT TO authenticated
USING (
  public.is_staff_for_session(session_id)
  OR EXISTS (
    SELECT 1 FROM public.customer_access ca
    WHERE ca.session_id=menu_item_variants.session_id
      AND ca.user_id=(SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS menu_item_variants_staff_insert ON public.menu_item_variants;
CREATE POLICY menu_item_variants_staff_insert
ON public.menu_item_variants FOR INSERT TO authenticated
WITH CHECK (public.is_staff_for_session(session_id));

DROP POLICY IF EXISTS menu_item_variants_staff_update ON public.menu_item_variants;
CREATE POLICY menu_item_variants_staff_update
ON public.menu_item_variants FOR UPDATE TO authenticated
USING (public.is_staff_for_session(session_id))
WITH CHECK (public.is_staff_for_session(session_id));

DROP POLICY IF EXISTS menu_item_variants_staff_delete ON public.menu_item_variants;
CREATE POLICY menu_item_variants_staff_delete
ON public.menu_item_variants FOR DELETE TO authenticated
USING (public.is_staff_for_session(session_id));

-- Ensure live menu option changes update the customer portal through Realtime.
DO $publication$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_publication
    WHERE pubname='supabase_realtime' AND puballtables=false
  ) AND NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname='supabase_realtime'
      AND schemaname='public'
      AND tablename='menu_item_variants'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.menu_item_variants;
  END IF;
END
$publication$;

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
  v_row jsonb;
  v_name text;
  v_description text;
  v_price numeric(10,2);
  v_multiplier numeric(10,4);
  v_available boolean;
  v_count integer := 0;
BEGIN
  IF NOT public.is_staff_for_session(p_session_id) THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.menu_items
    WHERE id=p_menu_item_id AND session_id=p_session_id
  ) THEN
    RAISE EXCEPTION 'MENU_ITEM_NOT_FOUND';
  END IF;
  IF p_variants IS NULL OR jsonb_typeof(p_variants)<>'array'
     OR jsonb_array_length(p_variants)>12 THEN
    RAISE EXCEPTION 'INVALID_VARIANTS';
  END IF;

  FOR v_row IN SELECT value FROM jsonb_array_elements(p_variants)
  LOOP
    v_name := btrim(coalesce(v_row->>'name',''));
    v_description := nullif(btrim(coalesce(v_row->>'description','')),'');
    IF length(v_name)<1 OR length(v_name)>40 THEN
      RAISE EXCEPTION 'INVALID_VARIANT_NAME';
    END IF;
    IF length(coalesce(v_description,''))>120 THEN
      RAISE EXCEPTION 'INVALID_VARIANT_DESCRIPTION';
    END IF;
    BEGIN
      v_price := (v_row->>'price')::numeric(10,2);
      v_multiplier := coalesce(nullif(v_row->>'recipe_multiplier','')::numeric,1);
      v_available := coalesce((v_row->>'is_available')::boolean,true);
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'INVALID_VARIANT_VALUES';
    END;
    IF v_price<0 OR v_multiplier<=0 OR v_multiplier>20 THEN
      RAISE EXCEPTION 'INVALID_VARIANT_VALUES';
    END IF;
    v_count := v_count+1;
  END LOOP;

  DELETE FROM public.menu_item_variants
  WHERE menu_item_id=p_menu_item_id AND session_id=p_session_id;

  v_count := 0;
  FOR v_row IN SELECT value FROM jsonb_array_elements(p_variants)
  LOOP
    INSERT INTO public.menu_item_variants(
      session_id,menu_item_id,name,description,price,recipe_multiplier,is_available,sort_order
    ) VALUES (
      p_session_id,p_menu_item_id,btrim(v_row->>'name'),
      nullif(btrim(coalesce(v_row->>'description','')),''),
      (v_row->>'price')::numeric(10,2),
      coalesce(nullif(v_row->>'recipe_multiplier','')::numeric,1),
      coalesce((v_row->>'is_available')::boolean,true),
      v_count
    );
    v_count := v_count+1;
  END LOOP;

  RETURN jsonb_build_object('ok',true,'menu_item_id',p_menu_item_id,'variant_count',v_count);
END;
$function$;

REVOKE ALL ON FUNCTION public.staff_replace_menu_item_variants(uuid,uuid,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_replace_menu_item_variants(uuid,uuid,jsonb) TO authenticated, service_role;

-- Keep the existing RPC signature so place_customer_order_with_location remains compatible.
CREATE OR REPLACE FUNCTION public.place_customer_order(
  p_session_id uuid,
  p_table_id text,
  p_items jsonb,
  p_note text DEFAULT ''::text,
  p_fulfillment text DEFAULT NULL::text,
  p_customer_name text DEFAULT NULL::text,
  p_customer_phone text DEFAULT NULL::text,
  p_customer_address text DEFAULT NULL::text,
  p_area_name text DEFAULT NULL::text
)
RETURNS public.orders
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  uid uuid := auth.uid();
  s public.sessions%rowtype;
  item jsonb;
  v_item_id uuid;
  v_variant_id uuid;
  v_variant_name text;
  v_cost_multiplier numeric(10,4);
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
  o public.orders%rowtype;
  c int;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT * INTO s FROM public.sessions WHERE id=p_session_id AND is_active=true;
  IF NOT FOUND OR NOT EXISTS (
    SELECT 1 FROM public.customer_access ca
    WHERE ca.session_id=p_session_id
      AND ca.table_id=trim(p_table_id)
      AND ca.user_id=uid
  ) THEN
    RAISE EXCEPTION 'Customer session expired';
  END IF;
  PERFORM public.ensure_restaurant_plan_access(s.restaurant_id,s.restaurant_name);
  IF jsonb_typeof(p_items)<>'array' OR jsonb_array_length(p_items)<1 OR jsonb_array_length(p_items)>30 THEN
    RAISE EXCEPTION 'Invalid order items';
  END IF;
  IF length(coalesce(p_note,''))>1000 THEN RAISE EXCEPTION 'Note too long'; END IF;
  IF p_fulfillment NOT IN ('delivery','takeaway') AND p_fulfillment IS NOT NULL THEN
    RAISE EXCEPTION 'Invalid fulfillment';
  END IF;
  IF p_fulfillment='delivery' AND lower(trim(p_table_id))<>'takeaway' THEN
    RAISE EXCEPTION 'Delivery is only available from delivery/takeaway QR';
  END IF;
  IF p_fulfillment='takeaway' AND lower(trim(p_table_id))<>'takeaway' THEN
    RAISE EXCEPTION 'Invalid takeaway order';
  END IF;
  SELECT count(*) INTO c FROM public.orders
  WHERE customer_user_id=uid AND created_at>now()-interval '60 seconds';
  IF c>=5 THEN RAISE EXCEPTION 'RATE_LIMIT'; END IF;

  IF p_fulfillment='delivery' THEN
    IF coalesce(trim(p_customer_name),'')=''
       OR coalesce(trim(p_customer_phone),'')=''
       OR coalesce(trim(p_customer_address),'')=''
       OR coalesce(trim(p_area_name),'')='' THEN
      RAISE EXCEPTION 'Delivery details required';
    END IF;
    SELECT da.charge INTO area_charge FROM public.delivery_areas da
    WHERE da.session_id=p_session_id AND lower(trim(da.name))=lower(trim(p_area_name));
    IF NOT FOUND THEN RAISE EXCEPTION 'Invalid delivery area'; END IF;
    delivery := coalesce(area_charge,0);
  END IF;

  FOR item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    qty := greatest(0,least(coalesce((item->>'qty')::int,0),20));
    IF qty<1 THEN RAISE EXCEPTION 'Invalid quantity'; END IF;
    typ := coalesce(item->>'type','item');
    v_variant_id := NULL;
    v_variant_name := NULL;
    v_cost_multiplier := 1;

    IF typ='deal' THEN
      BEGIN
        v_item_id := (item->>'id')::uuid;
      EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'Invalid deal';
      END;
      SELECT d.name,d.price INTO v_name,v_price
      FROM public.deals d
      WHERE d.id=v_item_id AND d.session_id=p_session_id AND d.is_active=true
        AND (d.valid_from IS NULL OR d.valid_from<=current_date)
        AND (d.valid_until IS NULL OR d.valid_until>=current_date);
      IF NOT FOUND THEN RAISE EXCEPTION 'Deal unavailable'; END IF;
      v_rows := v_rows || jsonb_build_array(jsonb_build_object(
        'id',v_item_id,'name',v_name,'price',v_price,'qty',qty,'type','deal'
      ));
    ELSE
      BEGIN
        v_item_id := (item->>'id')::uuid;
      EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'Invalid menu item';
      END;
      SELECT m.name,m.price INTO v_name,v_price
      FROM public.menu_items m
      WHERE m.id=v_item_id AND m.session_id=p_session_id AND m.is_available=true;
      IF NOT FOUND THEN RAISE EXCEPTION 'Menu item unavailable'; END IF;

      IF nullif(btrim(item->>'variant_id'),'') IS NOT NULL THEN
        BEGIN
          v_variant_id := (item->>'variant_id')::uuid;
        EXCEPTION WHEN OTHERS THEN
          RAISE EXCEPTION 'Invalid menu variant';
        END;
        SELECT mv.name,mv.price,mv.recipe_multiplier
        INTO v_variant_name,v_price,v_cost_multiplier
        FROM public.menu_item_variants mv
        WHERE mv.id=v_variant_id
          AND mv.menu_item_id=v_item_id
          AND mv.session_id=p_session_id
          AND mv.is_available=true;
        IF NOT FOUND THEN RAISE EXCEPTION 'Menu variant unavailable'; END IF;
      ELSIF EXISTS (
        SELECT 1 FROM public.menu_item_variants mv
        WHERE mv.menu_item_id=v_item_id AND mv.session_id=p_session_id
      ) THEN
        RAISE EXCEPTION 'MENU_VARIANT_REQUIRED';
      END IF;

      v_rows := v_rows || jsonb_build_array(
        jsonb_build_object('id',v_item_id,'name',v_name,'price',v_price,'qty',qty,'type','item')
        || CASE WHEN v_variant_id IS NOT NULL THEN
          jsonb_build_object(
            'variant_id',v_variant_id,
            'variant_name',v_variant_name,
            'cost_multiplier',v_cost_multiplier
          )
        ELSE '{}'::jsonb END
      );
    END IF;
    subtotal := subtotal+(v_price*qty);
  END LOOP;

  tax := round(subtotal*coalesce(s.tax_percent,0)/100,2);
  total := subtotal+tax+delivery;
  INSERT INTO public.orders(
    session_id,table_id,items,note,total,delivery_charge,status,fulfillment,
    customer_name,customer_phone,customer_address,area_name,customer_user_id
  )
  VALUES(
    p_session_id,trim(p_table_id),v_rows,coalesce(p_note,''),total,delivery,'pending',p_fulfillment,
    nullif(trim(p_customer_name),''),nullif(trim(p_customer_phone),''),
    nullif(trim(p_customer_address),''),nullif(trim(p_area_name),''),uid
  ) RETURNING * INTO o;

  IF p_fulfillment='delivery' THEN
    PERFORM public.dispatch_delivery_order(o.id,15);
    SELECT * INTO o FROM public.orders WHERE id=o.id;
  END IF;
  RETURN o;
END;
$function$;

-- Preserve old order snapshots; new variant snapshots scale the existing recipe for inventory.
CREATE OR REPLACE FUNCTION public.deduct_stock_for_order_impl(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE
  v_order public.orders%rowtype;
  v_item jsonb;
  v_menu_item_id uuid;
  v_qty int;
  v_recipe record;
  v_deduct numeric;
  v_cost_multiplier numeric(10,4);
  v_results jsonb := '[]'::jsonb;
  v_already boolean;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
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
    v_qty := coalesce((v_item->>'qty')::int,1);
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
        format('Order usage: %s x %s (recipe multiplier %s)',v_qty,coalesce(v_item->>'name','item'),v_cost_multiplier)
      );
      v_results := v_results || jsonb_build_object(
        'material',v_recipe.name,'deducted',v_deduct,'remaining',v_recipe.current_stock-v_deduct
      );
    END LOOP;
  END LOOP;
  RETURN jsonb_build_object('ok',true,'items',v_results);
END;
$function$;

COMMENT ON TABLE public.menu_item_variants IS
  'Branch-session scoped menu option prices. The browser never supplies authoritative unit prices.';
