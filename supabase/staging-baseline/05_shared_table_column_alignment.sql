-- Reconcile pre-existing staging columns with the production definitions.
-- Existing staging rows are preserved; nullability changes are safe because null counts were checked first.
ALTER TABLE public.restaurant_plans
  ALTER COLUMN updated_at SET NOT NULL,
  ALTER COLUMN registered_via SET DEFAULT 'admin'::text,
  ALTER COLUMN registered_via SET NOT NULL;
