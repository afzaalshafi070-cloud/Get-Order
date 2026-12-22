# Get Order next-phase patch

## Included in this build
- Retains the earlier customer portal cleanup, clearer add-to-order action, dominant-logo colour extraction, mobile counter brand bar, and Get Order branding updates.
- Adds a customer restaurant-review flow after an order is served. A customer can submit 1–5 stars, a display name, and an optional comment.
- Reviews are stored as `pending`; they do not become public until approved in Admin Panel → Reviews.
- Approved reviews and average rating are shown in the restaurant customer portal.
- Adds Admin Panel → Reviews with pending/approved/rejected filters and approve/reject actions.
- Keeps the existing order/rider rating action separate and no longer removes the completed order immediately after the rating, so the customer can still submit a restaurant review.

## Supabase
- Added `supabase/GET_ORDER_RESTAURANT_REVIEWS.sql` as the reproducible schema/function script.
- The matching SQL was applied to the connected Supabase project and checked.
- `restaurant_reviews` has RLS enabled and no direct table privileges for anon/authenticated. Customer and admin actions go through scoped RPCs.
- Customer submission verifies the active QR secret, restaurant session, table ID, and served order. Each order can be reviewed once.
- Admin RPCs call the existing `_admin_assert(p_admin_key)` check.

## Verification
- `node --test tests/i18n.test.mjs`: 9 passed.
- `node scripts/check-print-output.mjs`: 11 source-level print checks passed.
- `node scripts/audit-i18n-release.mjs`: 26 languages, 285/285 app keys each, no placeholder errors. Original audit artifacts were restored after running the audit so unrelated generated files are not included as changes.
- TypeScript transpile parser: JSX syntax passed for all changed JSX files.
- Supabase privilege check: RLS enabled; direct table SELECT denied to anon/authenticated; customer review RPCs callable by authenticated anonymous sessions; admin moderation RPC callable by authenticated role and still requires admin key.
- Full Vite production build is **not verified**. `npm ci` timed out in this environment before dependencies were available, so do not treat this as a production-build pass.

## Not included yet
- Platform/Get Order software reviews and landing-page review showcase.
- Full landing page, rider portal, counter dashboard, and Admin Panel visual redesign.
- Subscription payment flow redesign.
