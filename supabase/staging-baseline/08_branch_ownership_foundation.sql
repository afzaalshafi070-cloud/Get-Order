-- Staging-only multi-branch ownership foundation.
-- Apply only to isolated staging project tycwwuzagdrfuidhbrqg.
-- No production rows or application sessions are copied or modified.
-- Nullable branch_id columns preserve compatibility while old RPCs are being migrated.
ALTER TABLE public.riders
  ADD COLUMN IF NOT EXISTS branch_id uuid;

ALTER TABLE public.rider_area_assignments
  ADD COLUMN IF NOT EXISTS branch_id uuid;

-- A composite key is needed so a branch FK can prove that the branch belongs
-- to the same restaurant recorded by the child row.
DO $branch$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.restaurant_branches'::regclass
      AND conname='restaurant_branches_id_restaurant_key'
  ) THEN
    ALTER TABLE public.restaurant_branches
      ADD CONSTRAINT restaurant_branches_id_restaurant_key
      UNIQUE (id, restaurant_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.riders'::regclass
      AND conname='riders_id_restaurant_branch_key'
  ) THEN
    ALTER TABLE public.riders
      ADD CONSTRAINT riders_id_restaurant_branch_key
      UNIQUE (id, restaurant_id, branch_id);
  END IF;
END
$branch$;

DO $branch$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.sessions'::regclass
      AND conname='sessions_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.sessions
      ADD CONSTRAINT sessions_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.branch_delivery_areas'::regclass
      AND conname='branch_delivery_areas_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.branch_delivery_areas
      ADD CONSTRAINT branch_delivery_areas_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.riders'::regclass
      AND conname='riders_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.riders
      ADD CONSTRAINT riders_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.rider_area_assignments'::regclass
      AND conname='rider_area_assignments_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.rider_area_assignments
      ADD CONSTRAINT rider_area_assignments_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.rider_area_assignments'::regclass
      AND conname='rider_area_assignments_rider_branch_fkey'
  ) THEN
    ALTER TABLE public.rider_area_assignments
      ADD CONSTRAINT rider_area_assignments_rider_branch_fkey
      FOREIGN KEY (rider_id, restaurant_id, branch_id)
      REFERENCES public.riders (id, restaurant_id, branch_id)
      NOT VALID;
  END IF;
END
$branch$;

ALTER TABLE public.sessions
  VALIDATE CONSTRAINT sessions_branch_restaurant_fkey;
ALTER TABLE public.branch_delivery_areas
  VALIDATE CONSTRAINT branch_delivery_areas_branch_restaurant_fkey;
ALTER TABLE public.riders
  VALIDATE CONSTRAINT riders_branch_restaurant_fkey;
ALTER TABLE public.rider_area_assignments
  VALIDATE CONSTRAINT rider_area_assignments_branch_restaurant_fkey;
ALTER TABLE public.rider_area_assignments
  VALIDATE CONSTRAINT rider_area_assignments_rider_branch_fkey;

CREATE INDEX IF NOT EXISTS idx_sessions_branch_restaurant
  ON public.sessions (branch_id, restaurant_id);
CREATE INDEX IF NOT EXISTS idx_branch_delivery_areas_branch_restaurant
  ON public.branch_delivery_areas (branch_id, restaurant_id);
CREATE INDEX IF NOT EXISTS idx_riders_branch_restaurant
  ON public.riders (branch_id, restaurant_id);
CREATE INDEX IF NOT EXISTS idx_rider_area_assignments_branch_restaurant
  ON public.rider_area_assignments (branch_id, restaurant_id);
