-- Full replica identity is required for filtered DELETE events by session_id.
ALTER TABLE public.menu_item_variants REPLICA IDENTITY FULL;
