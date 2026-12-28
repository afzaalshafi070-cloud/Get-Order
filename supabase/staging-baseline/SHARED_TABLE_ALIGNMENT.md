# Existing staging table alignment

The staging `restaurant_plans` table existed before the production baseline and had two compatibility columns with looser definitions. A read-only null check found 2 rows, with zero NULL values in `updated_at` and `registered_via`. This migration preserves both existing rows and aligns nullability/default behavior with production. Column order is intentionally not rebuilt because PostgreSQL application queries address columns by name and rebuilding would needlessly put the existing staging records at risk.

Apply only after the public schema baseline, to isolated staging project `tycwwuzagdrfuidhbrqg`.
