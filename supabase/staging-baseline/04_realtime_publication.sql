-- Restore application Realtime publication membership into isolated staging only.
-- No data is copied. Do not run against production.
ALTER PUBLICATION supabase_realtime ADD TABLE public."alerts", public."deals", public."delivery_areas", public."inventory_log", public."menu_items", public."order_payments", public."orders", public."raw_materials";
