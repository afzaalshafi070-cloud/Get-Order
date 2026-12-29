-- Remove duplicate indexes left by an earlier staging draft of menu size variants.
-- Keep menu_items_id_session_key: it is required by the variant composite FK.
DROP INDEX IF EXISTS public.menu_items_id_session_uidx;
DROP INDEX IF EXISTS public.menu_item_variants_session_item_idx;
