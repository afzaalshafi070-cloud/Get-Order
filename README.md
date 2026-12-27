# Get Order

QR-based restaurant ordering, counter (POS) dashboard, rider app and platform admin panel, built for restaurants in Pakistan.

> Repository and Cloudflare project identifiers still use the historical `Table-Order` name. The customer-facing product name is Get Order.

## Production

- Production URL: https://get-order.pages.dev
- Hosting: Cloudflare Pages, connected to GitHub `main` (project: `get-order`)
- Frontend: React 18 + Vite + React Router
- Backend: Supabase Postgres, Row Level Security (RLS), RPC functions and Realtime
- Customer/staff access uses Supabase Auth sessions; staff sign-in is restaurant name + PIN.
- UI styling: plain CSS and design tokens. Customer portal visual design is intentionally locked.

## Main workflows

- Dine-in/table ordering, takeaway and delivery.
- Customer QR ordering without a customer-created password account.
- Counter dashboard for order handling, menu, table billing, payment review and staff operations.
- Pay-before-order QR payment where configured.
- Dine-in pay-after-meal: customer requests the bill; staff receives an alert; staff records cash or verifies a QR payment.
- Delivery rider portal with duty controls and customer delivery PIN verification.
- Platform admin panel for restaurant and subscription administration.

Payment status and order completion are separate states. Do not treat an order as paid merely because it is marked served or delivered.

## Stack

- React 18 + Vite, React Router 6
- Supabase: Postgres, RPC (including SECURITY DEFINER functions), RLS, anonymous auth, Realtime
- Framer Motion
- Plain CSS with design tokens (no Tailwind)
- Cloudflare Pages hosting

## Routes

| Route | Who | Purpose |
|---|---|---|
| `/order/:restaurantId/:secret/:tableId` | Customer | Menu, cart, order, tracking |
| `/order/:restaurantId/:secret/takeaway` | Customer | Takeaway ordering |
| `/delivery/:restaurantId/:secret` | Customer | Branded delivery entry / area picker |
| `/rider/:restaurantId/:linkToken` | Rider | Rider PIN login, duty, deliveries |
| Counter dashboard | Staff | Orders, menu, billing, payments, shifts |
| Admin panel | Platform admin | Restaurants, plans, payments, branches, reports |

QR URL structure is fixed. Do not change it without a migration and compatibility plan.

## Design system

- **Tokens**: `src/styles/tokens.css` (`--color-*`, `--space-*`, `--radius-*`, `--shadow-*`, `--text-*`, `--duration-*`, `--ease-*`). Dark mode is driven by `html[data-color-mode="dark"]`.
- **Restaurant branding**: `src/utils/theme.js` sets `--brand-*` variables at runtime.
- **UI components**: `src/components/ui/`; styles in `src/styles/ui.css`.
- **Admin**: `src/styles/admin.css`, `src/components/admin/`.
- **Dashboard**: `src/styles/dashboard.css`, `src/components/dashboard/`.
- **Rider and branded delivery**: `src/styles/rider.css`, `src/components/rider/`.

The customer portal design is locked for the current release. Functional fixes must preserve its visual structure unless the product owner explicitly unlocks it.

## Database and security

The live Supabase project has 49 public tables with RLS enabled. Database changes are tracked in Supabase migration history and the repository's `supabase/` directory.

**Do not replay historical SQL patches blindly against production.** Before changing a live database:
1. Check the current `supabase_migrations.schema_migrations` history.
2. Review the exact migration and its prerequisites.
3. Test it against an isolated database.
4. Apply through the approved migration process and verify the result.

The application intentionally uses Supabase anonymous sign-ins for customer/staff sessions. These users receive the `authenticated` database role, so Supabase's anonymous-access advisor warnings need to be interpreted against the actual RLS policies. Do not remove those policies without replacing the app's session-based access model.

Read [Buyer Handover and Release Notes](docs/BUYER_HANDOVER.md) for deployment details, tested workflows, security findings and transfer checklist. See [Feature Readiness Matrix and Roadmap](docs/FEATURE_MATRIX_AND_ROADMAP.md) for an honest implemented / limited / missing feature breakdown and next priorities.

## Local development

```bash
npm install
npm run dev
npm run build
```

Environment variables are read from `.env`:
- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_ANON_KEY` (publishable/anon client key only)

Never put the Supabase service-role/secret key, admin key, database password, or other privileged credentials in frontend code or a public repository.

## Release checks

```bash
npm run release:check
```

This runs i18n tests, print-output checks, release i18n audit and a production build. GitHub Actions also runs the payment SQL regression suite and release checks.

## Ownership transfer

A buyer must receive control of the GitHub repository, Cloudflare account/project and Supabase project through the providers' supported ownership/transfer process. Transfer credentials securely and rotate privileged keys after transfer. Do not share secrets in source files, chat, screenshots or this repository.
