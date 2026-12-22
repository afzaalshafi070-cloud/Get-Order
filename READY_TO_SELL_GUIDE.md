# Table Order — Ready-to-Sell Commercial Edition

## 1. Supabase Database Step (1 File Only)
Run **`supabase/READY_TO_SELL_FINAL_PATCH.sql`** in your **Supabase Dashboard → SQL Editor** (after your existing base schema / phase migrations). It is idempotent and preserves all existing data.

### What this patch fixes & adds:
- **Menu Shift Copy Fix:** `staff_login()` now copies `photo_url`, `badge`, `stock_quantity`, and `translations` cleanly across shifts (removing the broken `description`/`image_url` references).
- **Costing Persistence Across Shifts:** `raw_materials`, `overheads`, and `recipes` now automatically copy to each new shift.
- **Persistent Customer Order Tracking:** Customers keep live tracking even if they close and reopen their browser tab (`customer_bind_order_token` + `customer_lookup_orders`).
- **Admin Login Rate Limiting:** `admin_verify_key()` protects `/admin` against brute-force key guessing.
- **3 Paid SaaS Tiers (`starter`, `growth`, `pro`):** Full database & billing support for tiered pricing and feature gating.

Also ensure in **Supabase Dashboard → Authentication → Providers**:
- **Anonymous Sign-Ins** is enabled.
- Set a strong Admin key if not already set:
  ```sql
  UPDATE app_settings SET value = 'YOUR-32-CHAR-SECURE-ADMIN-KEY' WHERE key = 'admin_key';
  ```

---

## 2. Cloudflare Pages Deployment
1. Build command: `npm run build`
2. Build output directory: `dist`
3. Environment variables (Production & Preview):
   - `VITE_SUPABASE_URL`
   - `VITE_SUPABASE_ANON_KEY`

---

## 3. SaaS Plans & Pricing (Editable in `/admin → Settings`)
Every new restaurant receives a **14-day Trial with full Pro Preview** ("reverse trial"). After trial, they choose a plan via Bank Transfer, JazzCash, Easypaisa, or Raast:

| Tier | Default Price (PKR/mo) | Included Capabilities |
|---|---|---|
| **Starter** | 3,500 | QR Table & Takeaway Ordering, Counter POS + Sound Alerts, KOT & Thermal Bill Print, Up to 15 Menu Items, Branded QRs, Logo Auto-Theme |
| **Growth** *(Popular)* | 6,500 | Everything in Starter + Unlimited Menu & Combo Deals, 26-Language Translations, Branded Home Delivery & Area Fees, JazzCash/Easypaisa/Raast Payment Verification + Delivery PIN, Promo Popups |
| **Pro Luxury** | 12,000 | Everything in Growth + Rider Live GPS App & PIN Handover, Kitchen Costing / Recipes / Waste & Theft Alerts, Multi-Branch Area Routing, Tax/NTN Bill Identity |

---

## 4. Verification Checklist Before Selling
Run locally with Node.js 18+:
```bash
npm install
npm run release:check
```
Then verify on your Cloudflare Pages URL:
1. `/` loads the Luxury SaaS Landing Page (EN & Roman Urdu toggle, ROI calculator, 3-tier pricing).
2. `/dashboard?mode=register` registers a test restaurant, prints activation + recovery codes, and opens Counter Dashboard.
3. Add a menu item with a photo, close shift, log back in, and verify the item & photo persist.
4. Scan a Table QR and Delivery QR, place an order, test KOT/Bill print, and verify in `/admin`.
