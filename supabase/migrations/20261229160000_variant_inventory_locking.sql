-- Retain the order row lock and tolerant multiplier parsing for inventory deductions.
-- The multiplier comes from the server-built order item snapshot, never the browser request.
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
