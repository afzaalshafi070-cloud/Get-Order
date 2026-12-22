# Get Order UI Cleanup Patch

## Updated
- Removed customer-portal extras: Tic-Tac-Toe, Ball Jump, Mood Selector, Name Meaning, and the unused Waiting Screen component.
- Added a visible ordering hint and made the add action larger and labelled `+ ADD`.
- Increased menu food-photo presentation to a square crop with full card width.
- Reworked logo palette selection to prioritize ColorThief's dominant/frequency-ordered colors rather than sorting rare saturated accents to the top.
- Added logo file type/size validation and now surface database save errors instead of silently treating the logo as saved.
- Added a mobile Counter Dashboard brand bar so the restaurant logo/name remain visible above the bottom navigation.
- Simplified customer payment confirmation wording to one clear `I've Sent the Payment` action and clearer pending/verified states.
- Updated app title, PWA manifest and service-worker cache version to Get Order.

## Validation
- `node --test tests/i18n.test.mjs`: 9 tests passed.
- `node scripts/check-print-output.mjs`: all 11 source-level print checks passed.
- `node scripts/audit-i18n-release.mjs`: all 26 language dictionaries report 100% app-key coverage.
- `npm run build` could not be completed in this environment because dependencies could not be installed before the execution time limit; do not deploy this ZIP until a local build succeeds.

## Not included in this patch
- Restaurant/customer review system and platform reviews. The live database currently has rider ratings and order-level rating fields, but no dedicated restaurant-review or platform-review tables/RPCs. Those require a carefully designed database migration, RLS and UI moderation workflow.
- Full Admin Panel information-architecture redesign. Existing admin functions were preserved to avoid changing production workflows without a tested replacement.
