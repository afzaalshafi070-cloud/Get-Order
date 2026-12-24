# Currency foundation (Phase A1)

This phase adds a shared formatting utility only. It is intentionally not wired into any existing screen yet.

## Safety properties
- Existing behavior remains PKR by default.
- The helper requires callers to pass a tenant/order currency explicitly; it does not read a global currency setting.
- Invalid currency codes and invalid amounts fall back safely.
- It changes no database schema, existing order records, payment flow, or customer-facing UI.

## Next steps before wiring into screens
1. Add a per-restaurant ISO 4217 currency setting with a backward-compatible PKR default.
2. Add immutable currency snapshots to new orders and payment records.
3. Backfill historical rows as PKR only after confirming all existing records were created under PKR.
4. Wire this formatter into receipts, reports, customer totals, counter totals, tax and delivery displays in reviewed batches.
5. Run regression tests and compare every affected screen against current PKR output.

Do not switch the production global currency or deploy a non-PKR tenant until steps 1-4 and regression tests are complete.
