-- Get Order production public-schema snapshot for isolated staging.
-- Generated 2026-12-28 from read-only catalog inspection of project vawynibsdxjppcaibdvo.
-- SCHEMA ONLY: no production rows, credentials, tokens, hashes, or storage objects are included.
-- DO NOT RUN AGAINST PRODUCTION. This file is for controlled staging reconstruction only.
-- Staging-only staging_admin_key and its two recovery test helpers are deliberately preserved.
-- Auth/Storage managed schemas, bucket metadata, storage policies, Auth provider settings, Vault secrets, and Realtime publication membership are handled separately.
SET search_path = public, extensions, auth, pg_temp;

-- 1. Required extensions. Existing target extension installs remain in place.
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS supabase_vault WITH SCHEMA vault;

-- 2. Public tables and any missing columns in pre-existing shared staging tables.
CREATE TABLE IF NOT EXISTS public."activation_codes" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "code" text NOT NULL,
  "is_used" boolean DEFAULT false,
  "used_by" text,
  "created_at" timestamp with time zone DEFAULT now(),
  "created_by" text,
  "restaurant_id" text,
  "initial_pin_hash" text,
  "assigned_at" timestamp with time zone,
  "used_at" timestamp with time zone,
  "status" text,
  "revoked_at" timestamp with time zone,
  "expires_at" timestamp with time zone,
  "notes" text,
  "is_revoked" boolean DEFAULT false NOT NULL
);
ALTER TABLE public."activation_codes" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."admin_audit_log" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "action_type" text NOT NULL,
  "restaurant_id" text,
  "result" text DEFAULT 'ok'::text NOT NULL,
  "metadata" jsonb DEFAULT '{}'::jsonb NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "details" jsonb DEFAULT '{}'::jsonb NOT NULL
);
ALTER TABLE public."admin_audit_log" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."admin_login_attempts" (
  "ip_address" text NOT NULL,
  "attempt_count" integer DEFAULT 1 NOT NULL,
  "last_attempt" timestamp with time zone DEFAULT now() NOT NULL,
  "blocked_until" timestamp with time zone,
  "attempt_key" text DEFAULT 'global'::text NOT NULL,
  "succeeded" boolean DEFAULT false NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."admin_login_attempts" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."admin_users" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "email" text NOT NULL,
  "name" text,
  "password_hash" text NOT NULL,
  "role" text DEFAULT 'admin'::text NOT NULL,
  "is_active" boolean DEFAULT true NOT NULL,
  "last_login_at" timestamp with time zone,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."admin_users" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."alerts" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "table_id" text NOT NULL,
  "type" text NOT NULL,
  "resolved" boolean DEFAULT false NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "resolved_at" timestamp with time zone,
  "order_id" uuid
);
ALTER TABLE public."alerts" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."app_settings" (
  "key" text NOT NULL,
  "value" text NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."app_settings" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."audit_logs" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "actor" text,
  "actor_type" text,
  "action" text NOT NULL,
  "entity_type" text,
  "entity_id" text,
  "details" jsonb DEFAULT '{}'::jsonb,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."audit_logs" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."branch_delivery_areas" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "branch_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "area_name" text NOT NULL,
  "charge" numeric(10,2) DEFAULT 0 NOT NULL
);
ALTER TABLE public."branch_delivery_areas" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."branch_requests" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "restaurant_name" text DEFAULT ''::text NOT NULL,
  "branch_name" text NOT NULL,
  "address" text DEFAULT ''::text,
  "area" text DEFAULT ''::text,
  "phone" text DEFAULT ''::text,
  "notes" text DEFAULT ''::text,
  "status" text DEFAULT 'pending'::text NOT NULL,
  "requested_at" timestamp with time zone DEFAULT now() NOT NULL,
  "reviewed_at" timestamp with time zone,
  "reviewed_by" text,
  "admin_note" text DEFAULT ''::text,
  "requested_by_session_id" uuid,
  "created_branch_id" uuid
);
ALTER TABLE public."branch_requests" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."customer_access" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "table_id" text NOT NULL,
  "last_seen_at" timestamp with time zone DEFAULT now() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."customer_access" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."daily_profit_snapshots" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "snapshot_date" date DEFAULT CURRENT_DATE NOT NULL,
  "total_sales" numeric(12,2) DEFAULT 0 NOT NULL,
  "total_cogs" numeric(12,2) DEFAULT 0 NOT NULL,
  "total_overhead_share" numeric(12,2) DEFAULT 0 NOT NULL,
  "net_profit" numeric(12,2) DEFAULT 0 NOT NULL,
  "waste_value" numeric(12,2) DEFAULT 0 NOT NULL,
  "plates_sold" integer DEFAULT 0 NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."daily_profit_snapshots" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."deals" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "name" text NOT NULL,
  "description" text DEFAULT ''::text NOT NULL,
  "price" numeric(10,2) DEFAULT 0 NOT NULL,
  "original_price" numeric(10,2),
  "photo_url" text,
  "is_active" boolean DEFAULT true NOT NULL,
  "valid_from" date,
  "valid_until" date,
  "mood_tags" text DEFAULT ''::text NOT NULL,
  "sort_order" integer DEFAULT 0 NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."deals" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."delivery_areas" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "name" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "delivery_charge" numeric(10,2) DEFAULT 0 NOT NULL,
  "charge" numeric(10,2) DEFAULT 0 NOT NULL
);
ALTER TABLE public."delivery_areas" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."inventory_log" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "raw_material_id" uuid NOT NULL,
  "type" text NOT NULL,
  "quantity" numeric(12,3) NOT NULL,
  "unit_cost" numeric(12,4),
  "reference_id" uuid,
  "notes" text,
  "created_by" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."inventory_log" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."loyalty_order_credits" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "customer_user_id" uuid NOT NULL,
  "order_id" uuid NOT NULL,
  "session_id" uuid,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."loyalty_order_credits" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."menu_items" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "category" text NOT NULL,
  "name" text NOT NULL,
  "price" numeric(10,2) DEFAULT 0 NOT NULL,
  "photo_url" text,
  "is_available" boolean DEFAULT true NOT NULL,
  "sort_order" integer DEFAULT 0 NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "badge" text,
  "restaurant_id" text,
  "description" text,
  "updated_at" timestamp with time zone DEFAULT now(),
  "stock_quantity" integer,
  "translations" jsonb DEFAULT '{}'::jsonb NOT NULL
);
ALTER TABLE public."menu_items" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."order_delivery_pins" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "order_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "pin_hash" text NOT NULL,
  "expires_at" timestamp with time zone NOT NULL,
  "attempts" integer DEFAULT 0 NOT NULL,
  "max_attempts" integer DEFAULT 5 NOT NULL,
  "issued_by_user_id" uuid,
  "rider_id" uuid,
  "used_at" timestamp with time zone,
  "invalidated_at" timestamp with time zone,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "pin_cipher" bytea
);
ALTER TABLE public."order_delivery_pins" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."order_payments" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "order_id" uuid NOT NULL,
  "session_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "payment_method_id" uuid,
  "method_code" text NOT NULL,
  "method_name" text NOT NULL,
  "amount" numeric(10,2) NOT NULL,
  "status" text DEFAULT 'PAYMENT_PENDING'::text NOT NULL,
  "claim_count" integer DEFAULT 0 NOT NULL,
  "claimed_at" timestamp with time zone,
  "verified_by" uuid,
  "verified_at" timestamp with time zone,
  "rejected_at" timestamp with time zone,
  "rejection_reason" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."order_payments" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."orders" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "table_id" text NOT NULL,
  "items" jsonb NOT NULL,
  "note" text DEFAULT ''::text,
  "total" numeric(10,2) DEFAULT 0 NOT NULL,
  "status" text DEFAULT 'pending'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "fulfillment" text,
  "area_name" text,
  "customer_name" text,
  "customer_phone" text,
  "customer_address" text,
  "rider_lat" double precision,
  "rider_lng" double precision,
  "rating" integer,
  "delivery_charge" numeric(10,2) DEFAULT 0 NOT NULL,
  "restaurant_id" text,
  "subtotal" numeric(12,2) DEFAULT 0,
  "tax_amount" numeric(12,2) DEFAULT 0,
  "tax_percent" numeric(5,2) DEFAULT 0,
  "rider_id" text,
  "assigned_at" timestamp with time zone,
  "picked_up_at" timestamp with time zone,
  "delivered_at" timestamp with time zone,
  "payment_method" text DEFAULT 'cash'::text,
  "payment_status" text DEFAULT 'pending'::text,
  "customer_user_id" uuid,
  "assigned_rider_user_id" uuid,
  "rider_claimed_at" timestamp with time zone,
  "assigned_rider_id" uuid,
  "assignment_status" text,
  "offer_expires_at" timestamp with time zone,
  "customer_lat" double precision,
  "customer_lng" double precision,
  "prep_minutes" integer,
  "prep_ready_at" timestamp with time zone,
  "paid_at" timestamp with time zone,
  "delivery_verification_required" boolean DEFAULT false NOT NULL,
  "customer_token" text
);
ALTER TABLE public."orders" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."overheads" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "name" text NOT NULL,
  "monthly_amount" numeric(12,2) DEFAULT 0 NOT NULL,
  "allocation_method" text DEFAULT 'per_plate'::text NOT NULL,
  "expected_monthly_plates" integer DEFAULT 1000 NOT NULL,
  "is_active" boolean DEFAULT true NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."overheads" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."payment_accounts" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "label" text NOT NULL,
  "bank_name" text NOT NULL,
  "account_title" text NOT NULL,
  "account_number" text NOT NULL,
  "iban" text,
  "country" text DEFAULT 'PK'::text,
  "is_active" boolean DEFAULT true NOT NULL,
  "sort_order" integer DEFAULT 0 NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "method_type" text DEFAULT 'bank'::text,
  "qr_url" text,
  "instructions" text
);
ALTER TABLE public."payment_accounts" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."payment_events" (
  "id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  "order_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "event_type" text NOT NULL,
  "from_status" text,
  "to_status" text,
  "actor_type" text NOT NULL,
  "actor_user_id" uuid,
  "amount" numeric(10,2),
  "method_code" text,
  "reason" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."payment_events" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."payment_records" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "amount" numeric(12,2) DEFAULT 0 NOT NULL,
  "currency" text DEFAULT 'PKR'::text NOT NULL,
  "method" text,
  "reference_note" text,
  "admin_note" text,
  "payment_date" timestamp with time zone DEFAULT now() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "payment_source" text DEFAULT 'manual'::text,
  "plan_tier" text DEFAULT 'growth'::text NOT NULL
);
ALTER TABLE public."payment_records" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."payments" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "amount" numeric(12,2) NOT NULL,
  "currency" text DEFAULT 'PKR'::text NOT NULL,
  "method" text NOT NULL,
  "txn_id" text,
  "reference_no" text,
  "status" text DEFAULT 'pending'::text NOT NULL,
  "period_start" timestamp with time zone,
  "period_end" timestamp with time zone,
  "notes" text,
  "recorded_by" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."payments" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."private_system_secrets" (
  "secret_name" text NOT NULL,
  "secret_value" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."private_system_secrets" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rate_limit_counters" (
  "bucket_key" text NOT NULL,
  "window_start" timestamp with time zone DEFAULT now() NOT NULL,
  "failures" integer DEFAULT 0 NOT NULL,
  "blocked_until" timestamp with time zone
);
ALTER TABLE public."rate_limit_counters" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."raw_materials" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "name" text NOT NULL,
  "unit" text DEFAULT 'kg'::text NOT NULL,
  "current_stock" numeric(12,3) DEFAULT 0 NOT NULL,
  "avg_cost_per_unit" numeric(12,4) DEFAULT 0 NOT NULL,
  "last_purchase_price" numeric(12,4) DEFAULT 0 NOT NULL,
  "min_stock_alert" numeric(12,3) DEFAULT 0 NOT NULL,
  "is_active" boolean DEFAULT true NOT NULL,
  "notes" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."raw_materials" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."recipes" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "menu_item_id" uuid NOT NULL,
  "raw_material_id" uuid NOT NULL,
  "quantity" numeric(12,4) NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."recipes" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."registration_rate_limits" (
  "rate_key" text NOT NULL,
  "attempt_count" integer DEFAULT 0 NOT NULL,
  "window_started_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."registration_rate_limits" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurant_branches" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "branch_name" text NOT NULL,
  "address" text DEFAULT ''::text,
  "area" text DEFAULT ''::text,
  "phone" text DEFAULT ''::text,
  "is_active" boolean DEFAULT true NOT NULL,
  "is_default" boolean DEFAULT false NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."restaurant_branches" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurant_management" (
  "restaurant_id" text NOT NULL,
  "restaurant_name" text NOT NULL,
  "activation_code" text,
  "activation_status" text DEFAULT 'active'::text NOT NULL,
  "joining_date" timestamp with time zone DEFAULT now() NOT NULL,
  "initial_pin_hash" text,
  "encrypted_pin" text,
  "pin_changed_at" timestamp with time zone,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."restaurant_management" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurant_payment_methods" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "method_code" text NOT NULL,
  "display_name" text NOT NULL,
  "account_title" text DEFAULT ''::text NOT NULL,
  "account_number" text DEFAULT ''::text NOT NULL,
  "qr_url" text DEFAULT ''::text NOT NULL,
  "instructions" text DEFAULT ''::text NOT NULL,
  "is_enabled" boolean DEFAULT true NOT NULL,
  "sort_order" integer DEFAULT 0 NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."restaurant_payment_methods" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurant_payments" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "amount" numeric(12,2) DEFAULT 0 NOT NULL,
  "currency" text DEFAULT 'PKR'::text NOT NULL,
  "payment_date" timestamp with time zone DEFAULT now() NOT NULL,
  "due_date" timestamp with time zone,
  "method" text,
  "reference_note" text,
  "admin_note" text,
  "status" text DEFAULT 'recorded'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."restaurant_payments" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurant_plans" (
  "restaurant_id" text NOT NULL,
  "restaurant_name" text,
  "plan_status" text DEFAULT 'trial'::text NOT NULL,
  "trial_ends_at" timestamp with time zone,
  "paid_until" timestamp with time zone,
  "activated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "notes" text,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "billing_cycle" text DEFAULT 'month'::text,
  "grace_ends_at" timestamp with time zone,
  "sold_out_at" timestamp with time zone,
  "archived_at" timestamp with time zone,
  "suspended_at" timestamp with time zone,
  "activation_required" boolean DEFAULT false NOT NULL,
  "initial_pin_hash" text,
  "contact_name" text,
  "contact_phone" text,
  "contact_email" text,
  "address" text,
  "city" text,
  "device_hash" text,
  "registered_via" text DEFAULT 'admin'::text NOT NULL,
  "recovery_hash" text,
  "plan_tier" text DEFAULT 'growth'::text NOT NULL
);
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "restaurant_name" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "plan_status" text DEFAULT 'trial'::text NOT NULL;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "trial_ends_at" timestamp with time zone;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "paid_until" timestamp with time zone;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "activated_at" timestamp with time zone DEFAULT now() NOT NULL;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "notes" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "billing_cycle" text DEFAULT 'month'::text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "grace_ends_at" timestamp with time zone;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "sold_out_at" timestamp with time zone;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "archived_at" timestamp with time zone;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "suspended_at" timestamp with time zone;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "activation_required" boolean DEFAULT false NOT NULL;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "initial_pin_hash" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "contact_name" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "contact_phone" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "contact_email" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "address" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "city" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "device_hash" text;
ALTER TABLE public."restaurant_plans" ADD COLUMN IF NOT EXISTS "plan_tier" text DEFAULT 'growth'::text NOT NULL;
ALTER TABLE public."restaurant_plans" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurant_reviews" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "order_id" uuid NOT NULL,
  "customer_user_id" uuid,
  "display_name" text DEFAULT 'Customer'::text NOT NULL,
  "stars" integer NOT NULL,
  "review_text" text DEFAULT ''::text NOT NULL,
  "status" text DEFAULT 'pending'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "reviewed_at" timestamp with time zone,
  "reviewed_by" text
);
ALTER TABLE public."restaurant_reviews" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurant_settings" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "key" text NOT NULL,
  "value" jsonb,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."restaurant_settings" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."restaurants" (
  "id" text NOT NULL,
  "restaurant_name" text NOT NULL,
  "owner_name" text,
  "owner_phone" text,
  "owner_email" text,
  "city" text,
  "address" text,
  "logo_url" text,
  "theme" jsonb DEFAULT '{}'::jsonb,
  "subscription_status" text DEFAULT 'trial'::text NOT NULL,
  "subscription_plan" text DEFAULT 'trial'::text NOT NULL,
  "trial_started_at" timestamp with time zone DEFAULT now() NOT NULL,
  "trial_ends_at" timestamp with time zone DEFAULT (now() + '14 days'::interval) NOT NULL,
  "subscription_started_at" timestamp with time zone,
  "subscription_ends_at" timestamp with time zone,
  "is_suspended" boolean DEFAULT false NOT NULL,
  "suspended_reason" text,
  "notes" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."restaurants" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_access" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "area_name" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."rider_access" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_area_assignments" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "rider_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "area_name" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."rider_area_assignments" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_assignment_history" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "order_id" uuid NOT NULL,
  "rider_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "session_id" uuid,
  "area_name" text,
  "status" text DEFAULT 'ASSIGNED'::text NOT NULL,
  "assigned_at" timestamp with time zone DEFAULT now() NOT NULL,
  "offer_expires_at" timestamp with time zone,
  "accepted_at" timestamp with time zone,
  "completed_at" timestamp with time zone,
  "reassign_reason" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."rider_assignment_history" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_availability" (
  "session_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "area_name" text DEFAULT ''::text NOT NULL,
  "is_available" boolean DEFAULT true NOT NULL,
  "available_since" timestamp with time zone DEFAULT now() NOT NULL,
  "last_seen_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."rider_availability" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_invitations" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "invite_token" text DEFAULT encode(gen_random_bytes(24), 'hex'::text) NOT NULL,
  "created_by_session_id" uuid,
  "note" text,
  "expires_at" timestamp with time zone DEFAULT (now() + '7 days'::interval) NOT NULL,
  "used_at" timestamp with time zone,
  "used_by_rider_id" uuid,
  "is_revoked" boolean DEFAULT false NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "rider_id_assigned" uuid
);
ALTER TABLE public."rider_invitations" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_portal_links" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "rider_id" uuid NOT NULL,
  "link_token" text DEFAULT encode(gen_random_bytes(32), 'hex'::text) NOT NULL,
  "is_revoked" boolean DEFAULT false NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "revoked_at" timestamp with time zone
);
ALTER TABLE public."rider_portal_links" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_portal_sessions" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "rider_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "auth_user_id" uuid,
  "token_hash" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "last_seen_at" timestamp with time zone DEFAULT now() NOT NULL,
  "revoked_at" timestamp with time zone
);
ALTER TABLE public."rider_portal_sessions" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."rider_ratings" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "order_id" uuid NOT NULL,
  "rider_id" uuid NOT NULL,
  "restaurant_id" text NOT NULL,
  "customer_user_id" uuid,
  "stars" integer NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."rider_ratings" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."riders" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "full_name" text NOT NULL,
  "phone" text NOT NULL,
  "email" text,
  "whatsapp" text,
  "photo_url" text,
  "pin_hash" text NOT NULL,
  "duty_status" text DEFAULT 'OFF_DUTY'::text NOT NULL,
  "is_active" boolean DEFAULT true NOT NULL,
  "primary_area" text,
  "last_assigned_at" timestamp with time zone,
  "last_accepted_at" timestamp with time zone,
  "last_delivered_at" timestamp with time zone,
  "last_available_at" timestamp with time zone,
  "last_seen_at" timestamp with time zone,
  "last_lat" double precision,
  "last_lng" double precision,
  "deliveries_completed_count" integer DEFAULT 0 NOT NULL,
  "rating_sum" integer DEFAULT 0 NOT NULL,
  "rating_count" integer DEFAULT 0 NOT NULL,
  "auth_user_id" uuid,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "rider_secret" text,
  "active_device_token" text,
  "active_device_label" text,
  "active_device_at" timestamp with time zone,
  "bike_number" text
);
ALTER TABLE public."riders" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."sessions" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "restaurant_name" text,
  "pin" text,
  "activation_code" text,
  "is_active" boolean DEFAULT true,
  "created_at" timestamp without time zone DEFAULT now(),
  "pin_hash" text,
  "qr_secret" text DEFAULT encode(gen_random_bytes(16), 'hex'::text),
  "rider_secret" text DEFAULT encode(gen_random_bytes(24), 'hex'::text),
  "shift_started_at" timestamp with time zone,
  "last_seen_at" timestamp with time zone,
  "closed_at" timestamp with time zone,
  "logo_url" text,
  "theme" jsonb,
  "tax_percent" numeric(6,2),
  "tax_label" text,
  "branch_id" uuid,
  "active_promo_text" text,
  "active_promo_image_url" text,
  "active_promo_updated_at" timestamp with time zone
);
ALTER TABLE public."sessions" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."staff_access" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "session_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "tab_secret" text NOT NULL,
  "last_seen_at" timestamp with time zone DEFAULT now() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public."staff_access" ENABLE ROW LEVEL SECURITY;
CREATE TABLE IF NOT EXISTS public."subscription_payment_requests" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "restaurant_id" text NOT NULL,
  "amount" numeric(12,2) NOT NULL,
  "currency" text DEFAULT 'PKR'::text NOT NULL,
  "method" text,
  "transaction_id" text,
  "payment_date" timestamp with time zone DEFAULT now() NOT NULL,
  "proof_url" text,
  "status" text DEFAULT 'pending'::text NOT NULL,
  "admin_note" text,
  "billing_cycle" text DEFAULT 'month'::text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "reviewed_at" timestamp with time zone,
  "created_by_session" uuid,
  "payment_account_id" uuid,
  "customer_confirmed" boolean DEFAULT false NOT NULL,
  "price_locked" numeric(12,2),
  "currency_locked" text,
  "plan_tier" text DEFAULT 'growth'::text NOT NULL
);
ALTER TABLE public."subscription_payment_requests" ENABLE ROW LEVEL SECURITY;

-- 3. Constraints (existing same-name constraints are retained).
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.activation_codes'::regclass AND conname='activation_codes_pkey') THEN ALTER TABLE public."activation_codes" ADD CONSTRAINT "activation_codes_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.admin_audit_log'::regclass AND conname='admin_audit_log_pkey') THEN ALTER TABLE public."admin_audit_log" ADD CONSTRAINT "admin_audit_log_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.admin_login_attempts'::regclass AND conname='admin_login_attempts_pkey') THEN ALTER TABLE public."admin_login_attempts" ADD CONSTRAINT "admin_login_attempts_pkey" PRIMARY KEY (ip_address); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.admin_users'::regclass AND conname='admin_users_email_key') THEN ALTER TABLE public."admin_users" ADD CONSTRAINT "admin_users_email_key" UNIQUE (email); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.admin_users'::regclass AND conname='admin_users_pkey') THEN ALTER TABLE public."admin_users" ADD CONSTRAINT "admin_users_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.alerts'::regclass AND conname='alerts_pkey') THEN ALTER TABLE public."alerts" ADD CONSTRAINT "alerts_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.alerts'::regclass AND conname='alerts_type_check') THEN ALTER TABLE public."alerts" ADD CONSTRAINT "alerts_type_check" CHECK (type = ANY (ARRAY['water'::text, 'waiter'::text, 'bill'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.app_settings'::regclass AND conname='app_settings_pkey') THEN ALTER TABLE public."app_settings" ADD CONSTRAINT "app_settings_pkey" PRIMARY KEY (key); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.audit_logs'::regclass AND conname='audit_logs_pkey') THEN ALTER TABLE public."audit_logs" ADD CONSTRAINT "audit_logs_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_delivery_areas'::regclass AND conname='branch_delivery_areas_branch_id_area_name_key') THEN ALTER TABLE public."branch_delivery_areas" ADD CONSTRAINT "branch_delivery_areas_branch_id_area_name_key" UNIQUE (branch_id, area_name); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_delivery_areas'::regclass AND conname='branch_delivery_areas_pkey') THEN ALTER TABLE public."branch_delivery_areas" ADD CONSTRAINT "branch_delivery_areas_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_requests'::regclass AND conname='branch_requests_pkey') THEN ALTER TABLE public."branch_requests" ADD CONSTRAINT "branch_requests_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_requests'::regclass AND conname='branch_requests_status_check') THEN ALTER TABLE public."branch_requests" ADD CONSTRAINT "branch_requests_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.customer_access'::regclass AND conname='customer_access_pkey') THEN ALTER TABLE public."customer_access" ADD CONSTRAINT "customer_access_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.customer_access'::regclass AND conname='customer_access_session_id_user_id_table_id_key') THEN ALTER TABLE public."customer_access" ADD CONSTRAINT "customer_access_session_id_user_id_table_id_key" UNIQUE (session_id, user_id, table_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.daily_profit_snapshots'::regclass AND conname='daily_profit_snapshots_pkey') THEN ALTER TABLE public."daily_profit_snapshots" ADD CONSTRAINT "daily_profit_snapshots_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.daily_profit_snapshots'::regclass AND conname='daily_profit_snapshots_session_id_snapshot_date_key') THEN ALTER TABLE public."daily_profit_snapshots" ADD CONSTRAINT "daily_profit_snapshots_session_id_snapshot_date_key" UNIQUE (session_id, snapshot_date); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.deals'::regclass AND conname='deals_pkey') THEN ALTER TABLE public."deals" ADD CONSTRAINT "deals_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.delivery_areas'::regclass AND conname='delivery_areas_pkey') THEN ALTER TABLE public."delivery_areas" ADD CONSTRAINT "delivery_areas_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.inventory_log'::regclass AND conname='inventory_log_pkey') THEN ALTER TABLE public."inventory_log" ADD CONSTRAINT "inventory_log_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.inventory_log'::regclass AND conname='inventory_log_type_check') THEN ALTER TABLE public."inventory_log" ADD CONSTRAINT "inventory_log_type_check" CHECK (type = ANY (ARRAY['purchase'::text, 'usage'::text, 'adjustment'::text, 'waste'::text, 'opening'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.loyalty_order_credits'::regclass AND conname='loyalty_order_credits_pkey') THEN ALTER TABLE public."loyalty_order_credits" ADD CONSTRAINT "loyalty_order_credits_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.loyalty_order_credits'::regclass AND conname='loyalty_order_credits_restaurant_id_order_id_key') THEN ALTER TABLE public."loyalty_order_credits" ADD CONSTRAINT "loyalty_order_credits_restaurant_id_order_id_key" UNIQUE (restaurant_id, order_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.menu_items'::regclass AND conname='menu_items_pkey') THEN ALTER TABLE public."menu_items" ADD CONSTRAINT "menu_items_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_delivery_pins'::regclass AND conname='order_delivery_pins_attempts_check') THEN ALTER TABLE public."order_delivery_pins" ADD CONSTRAINT "order_delivery_pins_attempts_check" CHECK (attempts >= 0); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_delivery_pins'::regclass AND conname='order_delivery_pins_max_attempts_check') THEN ALTER TABLE public."order_delivery_pins" ADD CONSTRAINT "order_delivery_pins_max_attempts_check" CHECK (max_attempts >= 1 AND max_attempts <= 10); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_delivery_pins'::regclass AND conname='order_delivery_pins_pkey') THEN ALTER TABLE public."order_delivery_pins" ADD CONSTRAINT "order_delivery_pins_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_amount_check') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_amount_check" CHECK (amount >= 0::numeric); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_order_id_key') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_order_id_key" UNIQUE (order_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_pkey') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_status_check') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_status_check" CHECK (status = ANY (ARRAY['PAYMENT_PENDING'::text, 'PAYMENT_CLAIMED'::text, 'VERIFIED'::text, 'REJECTED'::text, 'FAILED'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.orders'::regclass AND conname='orders_pkey') THEN ALTER TABLE public."orders" ADD CONSTRAINT "orders_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.orders'::regclass AND conname='orders_rating_range') THEN ALTER TABLE public."orders" ADD CONSTRAINT "orders_rating_range" CHECK (rating IS NULL OR rating >= 1 AND rating <= 5); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.orders'::regclass AND conname='orders_status_check') THEN ALTER TABLE public."orders" ADD CONSTRAINT "orders_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'cooking'::text, 'served'::text, 'cancelled'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.orders'::regclass AND conname='orders_total_non_negative') THEN ALTER TABLE public."orders" ADD CONSTRAINT "orders_total_non_negative" CHECK (total >= 0::numeric); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.overheads'::regclass AND conname='overheads_allocation_method_check') THEN ALTER TABLE public."overheads" ADD CONSTRAINT "overheads_allocation_method_check" CHECK (allocation_method = ANY (ARRAY['per_plate'::text, 'percentage_of_sales'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.overheads'::regclass AND conname='overheads_pkey') THEN ALTER TABLE public."overheads" ADD CONSTRAINT "overheads_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payment_accounts'::regclass AND conname='payment_accounts_pkey') THEN ALTER TABLE public."payment_accounts" ADD CONSTRAINT "payment_accounts_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payment_events'::regclass AND conname='payment_events_actor_type_check') THEN ALTER TABLE public."payment_events" ADD CONSTRAINT "payment_events_actor_type_check" CHECK (actor_type = ANY (ARRAY['customer'::text, 'staff'::text, 'rider'::text, 'system'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payment_events'::regclass AND conname='payment_events_pkey') THEN ALTER TABLE public."payment_events" ADD CONSTRAINT "payment_events_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payment_records'::regclass AND conname='payment_records_pkey') THEN ALTER TABLE public."payment_records" ADD CONSTRAINT "payment_records_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payments'::regclass AND conname='payments_pkey') THEN ALTER TABLE public."payments" ADD CONSTRAINT "payments_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.private_system_secrets'::regclass AND conname='private_system_secrets_pkey') THEN ALTER TABLE public."private_system_secrets" ADD CONSTRAINT "private_system_secrets_pkey" PRIMARY KEY (secret_name); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rate_limit_counters'::regclass AND conname='rate_limit_counters_pkey') THEN ALTER TABLE public."rate_limit_counters" ADD CONSTRAINT "rate_limit_counters_pkey" PRIMARY KEY (bucket_key); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.raw_materials'::regclass AND conname='raw_materials_pkey') THEN ALTER TABLE public."raw_materials" ADD CONSTRAINT "raw_materials_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.recipes'::regclass AND conname='recipes_pkey') THEN ALTER TABLE public."recipes" ADD CONSTRAINT "recipes_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.recipes'::regclass AND conname='recipes_quantity_check') THEN ALTER TABLE public."recipes" ADD CONSTRAINT "recipes_quantity_check" CHECK (quantity > 0::numeric); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.registration_rate_limits'::regclass AND conname='registration_rate_limits_pkey') THEN ALTER TABLE public."registration_rate_limits" ADD CONSTRAINT "registration_rate_limits_pkey" PRIMARY KEY (rate_key); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_branches'::regclass AND conname='restaurant_branches_pkey') THEN ALTER TABLE public."restaurant_branches" ADD CONSTRAINT "restaurant_branches_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_management'::regclass AND conname='restaurant_management_activation_code_key') THEN ALTER TABLE public."restaurant_management" ADD CONSTRAINT "restaurant_management_activation_code_key" UNIQUE (activation_code); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_management'::regclass AND conname='restaurant_management_activation_status_check') THEN ALTER TABLE public."restaurant_management" ADD CONSTRAINT "restaurant_management_activation_status_check" CHECK (activation_status = ANY (ARRAY['pending'::text, 'active'::text, 'suspended'::text, 'sold_out'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_management'::regclass AND conname='restaurant_management_pkey') THEN ALTER TABLE public."restaurant_management" ADD CONSTRAINT "restaurant_management_pkey" PRIMARY KEY (restaurant_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payment_methods'::regclass AND conname='restaurant_payment_methods_account_number_check') THEN ALTER TABLE public."restaurant_payment_methods" ADD CONSTRAINT "restaurant_payment_methods_account_number_check" CHECK (length(account_number) <= 60); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payment_methods'::regclass AND conname='restaurant_payment_methods_account_title_check') THEN ALTER TABLE public."restaurant_payment_methods" ADD CONSTRAINT "restaurant_payment_methods_account_title_check" CHECK (length(account_title) <= 120); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payment_methods'::regclass AND conname='restaurant_payment_methods_display_name_check') THEN ALTER TABLE public."restaurant_payment_methods" ADD CONSTRAINT "restaurant_payment_methods_display_name_check" CHECK (length(TRIM(BOTH FROM display_name)) >= 1 AND length(TRIM(BOTH FROM display_name)) <= 60); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payment_methods'::regclass AND conname='restaurant_payment_methods_instructions_check') THEN ALTER TABLE public."restaurant_payment_methods" ADD CONSTRAINT "restaurant_payment_methods_instructions_check" CHECK (length(instructions) <= 1000); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payment_methods'::regclass AND conname='restaurant_payment_methods_method_code_check') THEN ALTER TABLE public."restaurant_payment_methods" ADD CONSTRAINT "restaurant_payment_methods_method_code_check" CHECK (method_code ~ '^[A-Z][A-Z_]{1,29}$'::text); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payment_methods'::regclass AND conname='restaurant_payment_methods_pkey') THEN ALTER TABLE public."restaurant_payment_methods" ADD CONSTRAINT "restaurant_payment_methods_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payment_methods'::regclass AND conname='restaurant_payment_methods_qr_url_check') THEN ALTER TABLE public."restaurant_payment_methods" ADD CONSTRAINT "restaurant_payment_methods_qr_url_check" CHECK (qr_url = ''::text OR qr_url ~~ '%/storage/v1/object/public/payment-qr/%'::text OR qr_url ~~ '%/storage/v1/object/public/restaurant-logos/%'::text); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_payments'::regclass AND conname='restaurant_payments_pkey') THEN ALTER TABLE public."restaurant_payments" ADD CONSTRAINT "restaurant_payments_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_plans'::regclass AND conname='restaurant_plans_pkey') THEN ALTER TABLE public."restaurant_plans" ADD CONSTRAINT "restaurant_plans_pkey" PRIMARY KEY (restaurant_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_reviews'::regclass AND conname='restaurant_reviews_order_id_key') THEN ALTER TABLE public."restaurant_reviews" ADD CONSTRAINT "restaurant_reviews_order_id_key" UNIQUE (order_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_reviews'::regclass AND conname='restaurant_reviews_pkey') THEN ALTER TABLE public."restaurant_reviews" ADD CONSTRAINT "restaurant_reviews_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_reviews'::regclass AND conname='restaurant_reviews_stars_check') THEN ALTER TABLE public."restaurant_reviews" ADD CONSTRAINT "restaurant_reviews_stars_check" CHECK (stars >= 1 AND stars <= 5); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_reviews'::regclass AND conname='restaurant_reviews_status_check') THEN ALTER TABLE public."restaurant_reviews" ADD CONSTRAINT "restaurant_reviews_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_settings'::regclass AND conname='restaurant_settings_pkey') THEN ALTER TABLE public."restaurant_settings" ADD CONSTRAINT "restaurant_settings_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_settings'::regclass AND conname='restaurant_settings_restaurant_id_key_key') THEN ALTER TABLE public."restaurant_settings" ADD CONSTRAINT "restaurant_settings_restaurant_id_key_key" UNIQUE (restaurant_id, key); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurants'::regclass AND conname='restaurants_pkey') THEN ALTER TABLE public."restaurants" ADD CONSTRAINT "restaurants_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_access'::regclass AND conname='rider_access_pkey') THEN ALTER TABLE public."rider_access" ADD CONSTRAINT "rider_access_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_access'::regclass AND conname='rider_access_session_id_user_id_area_name_key') THEN ALTER TABLE public."rider_access" ADD CONSTRAINT "rider_access_session_id_user_id_area_name_key" UNIQUE (session_id, user_id, area_name); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_area_assignments'::regclass AND conname='rider_area_assignments_pkey') THEN ALTER TABLE public."rider_area_assignments" ADD CONSTRAINT "rider_area_assignments_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_area_assignments'::regclass AND conname='rider_area_assignments_rider_id_area_name_key') THEN ALTER TABLE public."rider_area_assignments" ADD CONSTRAINT "rider_area_assignments_rider_id_area_name_key" UNIQUE (rider_id, area_name); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_assignment_history'::regclass AND conname='rider_assignment_history_pkey') THEN ALTER TABLE public."rider_assignment_history" ADD CONSTRAINT "rider_assignment_history_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_assignment_history'::regclass AND conname='rider_assignment_history_status_check') THEN ALTER TABLE public."rider_assignment_history" ADD CONSTRAINT "rider_assignment_history_status_check" CHECK (status = ANY (ARRAY['ASSIGNED'::text, 'ACCEPTED'::text, 'DECLINED'::text, 'TIMEOUT'::text, 'REASSIGNED'::text, 'PICKING_UP'::text, 'OUT_FOR_DELIVERY'::text, 'DELIVERED'::text, 'CANCELLED'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_availability'::regclass AND conname='rider_availability_pkey') THEN ALTER TABLE public."rider_availability" ADD CONSTRAINT "rider_availability_pkey" PRIMARY KEY (session_id, user_id, area_name); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_invitations'::regclass AND conname='rider_invitations_pkey') THEN ALTER TABLE public."rider_invitations" ADD CONSTRAINT "rider_invitations_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_portal_links'::regclass AND conname='rider_portal_links_link_token_key') THEN ALTER TABLE public."rider_portal_links" ADD CONSTRAINT "rider_portal_links_link_token_key" UNIQUE (link_token); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_portal_links'::regclass AND conname='rider_portal_links_pkey') THEN ALTER TABLE public."rider_portal_links" ADD CONSTRAINT "rider_portal_links_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_portal_sessions'::regclass AND conname='rider_portal_sessions_pkey') THEN ALTER TABLE public."rider_portal_sessions" ADD CONSTRAINT "rider_portal_sessions_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_portal_sessions'::regclass AND conname='rider_portal_sessions_token_hash_key') THEN ALTER TABLE public."rider_portal_sessions" ADD CONSTRAINT "rider_portal_sessions_token_hash_key" UNIQUE (token_hash); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_ratings'::regclass AND conname='rider_ratings_order_id_key') THEN ALTER TABLE public."rider_ratings" ADD CONSTRAINT "rider_ratings_order_id_key" UNIQUE (order_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_ratings'::regclass AND conname='rider_ratings_pkey') THEN ALTER TABLE public."rider_ratings" ADD CONSTRAINT "rider_ratings_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_ratings'::regclass AND conname='rider_ratings_stars_check') THEN ALTER TABLE public."rider_ratings" ADD CONSTRAINT "rider_ratings_stars_check" CHECK (stars >= 1 AND stars <= 5); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.riders'::regclass AND conname='riders_duty_status_check') THEN ALTER TABLE public."riders" ADD CONSTRAINT "riders_duty_status_check" CHECK (duty_status = ANY (ARRAY['OFF_DUTY'::text, 'AVAILABLE'::text, 'ASSIGNED'::text, 'ACCEPTED'::text, 'PICKING_UP'::text, 'OUT_FOR_DELIVERY'::text])); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.riders'::regclass AND conname='riders_pkey') THEN ALTER TABLE public."riders" ADD CONSTRAINT "riders_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.riders'::regclass AND conname='riders_rider_secret_key') THEN ALTER TABLE public."riders" ADD CONSTRAINT "riders_rider_secret_key" UNIQUE (rider_secret); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.sessions'::regclass AND conname='sessions_pkey') THEN ALTER TABLE public."sessions" ADD CONSTRAINT "sessions_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.staff_access'::regclass AND conname='staff_access_pkey') THEN ALTER TABLE public."staff_access" ADD CONSTRAINT "staff_access_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.staff_access'::regclass AND conname='staff_access_session_id_key') THEN ALTER TABLE public."staff_access" ADD CONSTRAINT "staff_access_session_id_key" UNIQUE (session_id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.subscription_payment_requests'::regclass AND conname='subscription_payment_requests_pkey') THEN ALTER TABLE public."subscription_payment_requests" ADD CONSTRAINT "subscription_payment_requests_pkey" PRIMARY KEY (id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.subscription_payment_requests'::regclass AND conname='subscription_payment_requests_status_check') THEN ALTER TABLE public."subscription_payment_requests" ADD CONSTRAINT "subscription_payment_requests_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])); END IF; END $getorder$;

DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.alerts'::regclass AND conname='alerts_order_id_fkey') THEN ALTER TABLE public."alerts" ADD CONSTRAINT "alerts_order_id_fkey" FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_delivery_areas'::regclass AND conname='branch_delivery_areas_branch_id_fkey') THEN ALTER TABLE public."branch_delivery_areas" ADD CONSTRAINT "branch_delivery_areas_branch_id_fkey" FOREIGN KEY (branch_id) REFERENCES restaurant_branches(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_requests'::regclass AND conname='branch_requests_created_branch_id_fkey') THEN ALTER TABLE public."branch_requests" ADD CONSTRAINT "branch_requests_created_branch_id_fkey" FOREIGN KEY (created_branch_id) REFERENCES restaurant_branches(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_requests'::regclass AND conname='branch_requests_requested_by_session_id_fkey') THEN ALTER TABLE public."branch_requests" ADD CONSTRAINT "branch_requests_requested_by_session_id_fkey" FOREIGN KEY (requested_by_session_id) REFERENCES sessions(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.customer_access'::regclass AND conname='customer_access_user_id_fkey') THEN ALTER TABLE public."customer_access" ADD CONSTRAINT "customer_access_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.daily_profit_snapshots'::regclass AND conname='daily_profit_snapshots_session_id_fkey') THEN ALTER TABLE public."daily_profit_snapshots" ADD CONSTRAINT "daily_profit_snapshots_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.inventory_log'::regclass AND conname='inventory_log_raw_material_id_fkey') THEN ALTER TABLE public."inventory_log" ADD CONSTRAINT "inventory_log_raw_material_id_fkey" FOREIGN KEY (raw_material_id) REFERENCES raw_materials(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.inventory_log'::regclass AND conname='inventory_log_session_id_fkey') THEN ALTER TABLE public."inventory_log" ADD CONSTRAINT "inventory_log_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.loyalty_order_credits'::regclass AND conname='loyalty_order_credits_order_id_fkey') THEN ALTER TABLE public."loyalty_order_credits" ADD CONSTRAINT "loyalty_order_credits_order_id_fkey" FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.loyalty_order_credits'::regclass AND conname='loyalty_order_credits_session_id_fkey') THEN ALTER TABLE public."loyalty_order_credits" ADD CONSTRAINT "loyalty_order_credits_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_delivery_pins'::regclass AND conname='order_delivery_pins_order_id_fkey') THEN ALTER TABLE public."order_delivery_pins" ADD CONSTRAINT "order_delivery_pins_order_id_fkey" FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_delivery_pins'::regclass AND conname='order_delivery_pins_rider_id_fkey') THEN ALTER TABLE public."order_delivery_pins" ADD CONSTRAINT "order_delivery_pins_rider_id_fkey" FOREIGN KEY (rider_id) REFERENCES riders(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_order_id_fkey') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_order_id_fkey" FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_payment_method_id_fkey') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_payment_method_id_fkey" FOREIGN KEY (payment_method_id) REFERENCES restaurant_payment_methods(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_session_id_fkey') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.order_payments'::regclass AND conname='order_payments_verified_by_fkey') THEN ALTER TABLE public."order_payments" ADD CONSTRAINT "order_payments_verified_by_fkey" FOREIGN KEY (verified_by) REFERENCES auth.users(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.orders'::regclass AND conname='orders_assigned_rider_id_fkey') THEN ALTER TABLE public."orders" ADD CONSTRAINT "orders_assigned_rider_id_fkey" FOREIGN KEY (assigned_rider_id) REFERENCES riders(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.orders'::regclass AND conname='orders_customer_user_id_fkey') THEN ALTER TABLE public."orders" ADD CONSTRAINT "orders_customer_user_id_fkey" FOREIGN KEY (customer_user_id) REFERENCES auth.users(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.overheads'::regclass AND conname='overheads_session_id_fkey') THEN ALTER TABLE public."overheads" ADD CONSTRAINT "overheads_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payments'::regclass AND conname='payments_restaurant_id_fkey') THEN ALTER TABLE public."payments" ADD CONSTRAINT "payments_restaurant_id_fkey" FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.raw_materials'::regclass AND conname='raw_materials_session_id_fkey') THEN ALTER TABLE public."raw_materials" ADD CONSTRAINT "raw_materials_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.recipes'::regclass AND conname='recipes_menu_item_id_fkey') THEN ALTER TABLE public."recipes" ADD CONSTRAINT "recipes_menu_item_id_fkey" FOREIGN KEY (menu_item_id) REFERENCES menu_items(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.recipes'::regclass AND conname='recipes_raw_material_id_fkey') THEN ALTER TABLE public."recipes" ADD CONSTRAINT "recipes_raw_material_id_fkey" FOREIGN KEY (raw_material_id) REFERENCES raw_materials(id) ON DELETE RESTRICT; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_reviews'::regclass AND conname='restaurant_reviews_order_id_fkey') THEN ALTER TABLE public."restaurant_reviews" ADD CONSTRAINT "restaurant_reviews_order_id_fkey" FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.restaurant_settings'::regclass AND conname='restaurant_settings_restaurant_id_fkey') THEN ALTER TABLE public."restaurant_settings" ADD CONSTRAINT "restaurant_settings_restaurant_id_fkey" FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_access'::regclass AND conname='rider_access_user_id_fkey') THEN ALTER TABLE public."rider_access" ADD CONSTRAINT "rider_access_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_area_assignments'::regclass AND conname='rider_area_assignments_rider_id_fkey') THEN ALTER TABLE public."rider_area_assignments" ADD CONSTRAINT "rider_area_assignments_rider_id_fkey" FOREIGN KEY (rider_id) REFERENCES riders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_assignment_history'::regclass AND conname='rider_assignment_history_order_id_fkey') THEN ALTER TABLE public."rider_assignment_history" ADD CONSTRAINT "rider_assignment_history_order_id_fkey" FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_assignment_history'::regclass AND conname='rider_assignment_history_rider_id_fkey') THEN ALTER TABLE public."rider_assignment_history" ADD CONSTRAINT "rider_assignment_history_rider_id_fkey" FOREIGN KEY (rider_id) REFERENCES riders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_assignment_history'::regclass AND conname='rider_assignment_history_session_id_fkey') THEN ALTER TABLE public."rider_assignment_history" ADD CONSTRAINT "rider_assignment_history_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_availability'::regclass AND conname='rider_availability_session_id_fkey') THEN ALTER TABLE public."rider_availability" ADD CONSTRAINT "rider_availability_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_invitations'::regclass AND conname='rider_invitations_created_by_session_id_fkey') THEN ALTER TABLE public."rider_invitations" ADD CONSTRAINT "rider_invitations_created_by_session_id_fkey" FOREIGN KEY (created_by_session_id) REFERENCES sessions(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_invitations'::regclass AND conname='rider_invitations_rider_id_assigned_fkey') THEN ALTER TABLE public."rider_invitations" ADD CONSTRAINT "rider_invitations_rider_id_assigned_fkey" FOREIGN KEY (rider_id_assigned) REFERENCES riders(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_invitations'::regclass AND conname='rider_invitations_used_by_rider_id_fkey') THEN ALTER TABLE public."rider_invitations" ADD CONSTRAINT "rider_invitations_used_by_rider_id_fkey" FOREIGN KEY (used_by_rider_id) REFERENCES riders(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_portal_links'::regclass AND conname='rider_portal_links_rider_id_fkey') THEN ALTER TABLE public."rider_portal_links" ADD CONSTRAINT "rider_portal_links_rider_id_fkey" FOREIGN KEY (rider_id) REFERENCES riders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_portal_sessions'::regclass AND conname='rider_portal_sessions_auth_user_id_fkey') THEN ALTER TABLE public."rider_portal_sessions" ADD CONSTRAINT "rider_portal_sessions_auth_user_id_fkey" FOREIGN KEY (auth_user_id) REFERENCES auth.users(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_portal_sessions'::regclass AND conname='rider_portal_sessions_rider_id_fkey') THEN ALTER TABLE public."rider_portal_sessions" ADD CONSTRAINT "rider_portal_sessions_rider_id_fkey" FOREIGN KEY (rider_id) REFERENCES riders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_ratings'::regclass AND conname='rider_ratings_customer_user_id_fkey') THEN ALTER TABLE public."rider_ratings" ADD CONSTRAINT "rider_ratings_customer_user_id_fkey" FOREIGN KEY (customer_user_id) REFERENCES auth.users(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_ratings'::regclass AND conname='rider_ratings_order_id_fkey') THEN ALTER TABLE public."rider_ratings" ADD CONSTRAINT "rider_ratings_order_id_fkey" FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.rider_ratings'::regclass AND conname='rider_ratings_rider_id_fkey') THEN ALTER TABLE public."rider_ratings" ADD CONSTRAINT "rider_ratings_rider_id_fkey" FOREIGN KEY (rider_id) REFERENCES riders(id) ON DELETE CASCADE; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.riders'::regclass AND conname='riders_auth_user_id_fkey') THEN ALTER TABLE public."riders" ADD CONSTRAINT "riders_auth_user_id_fkey" FOREIGN KEY (auth_user_id) REFERENCES auth.users(id) ON DELETE SET NULL; END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.sessions'::regclass AND conname='sessions_branch_id_fkey') THEN ALTER TABLE public."sessions" ADD CONSTRAINT "sessions_branch_id_fkey" FOREIGN KEY (branch_id) REFERENCES restaurant_branches(id); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.staff_access'::regclass AND conname='staff_access_user_id_fkey') THEN ALTER TABLE public."staff_access" ADD CONSTRAINT "staff_access_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; END IF; END $getorder$;
-- 4. Non-constraint indexes.
CREATE INDEX IF NOT EXISTS idx_activation_codes_available ON public.activation_codes USING btree (is_used, is_revoked);
CREATE INDEX IF NOT EXISTS idx_activation_codes_restaurant ON public.activation_codes USING btree (restaurant_id);
CREATE INDEX IF NOT EXISTS idx_admin_audit_created ON public.admin_audit_log USING btree (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_login_attempts_recent ON public.admin_login_attempts USING btree (attempt_key, created_at DESC);
CREATE INDEX IF NOT EXISTS alerts_order_id_open_idx ON public.alerts USING btree (order_id, created_at DESC) WHERE ((type = 'bill'::text) AND (resolved = false));
CREATE INDEX IF NOT EXISTS idx_alerts_session ON public.alerts USING btree (session_id);
CREATE INDEX IF NOT EXISTS idx_branch_delivery_areas_restaurant ON public.branch_delivery_areas USING btree (restaurant_id, area_name);
CREATE INDEX IF NOT EXISTS idx_branch_requests_restaurant ON public.branch_requests USING btree (restaurant_id);
CREATE INDEX IF NOT EXISTS idx_branch_requests_status ON public.branch_requests USING btree (status, requested_at DESC);
CREATE INDEX IF NOT EXISTS idx_customer_access_room ON public.customer_access USING btree (session_id, table_id);
CREATE INDEX IF NOT EXISTS idx_customer_access_user ON public.customer_access USING btree (user_id);
CREATE INDEX IF NOT EXISTS idx_daily_profit_session ON public.daily_profit_snapshots USING btree (session_id);
CREATE INDEX IF NOT EXISTS idx_deals_session ON public.deals USING btree (session_id);
CREATE UNIQUE INDEX IF NOT EXISTS delivery_areas_session_name_idx ON public.delivery_areas USING btree (session_id, lower(name));
CREATE INDEX IF NOT EXISTS idx_delivery_areas_session ON public.delivery_areas USING btree (session_id);
CREATE INDEX IF NOT EXISTS idx_inventory_log_created ON public.inventory_log USING btree (created_at);
CREATE INDEX IF NOT EXISTS idx_inventory_log_material ON public.inventory_log USING btree (raw_material_id);
CREATE INDEX IF NOT EXISTS idx_inventory_log_session ON public.inventory_log USING btree (session_id);
CREATE INDEX IF NOT EXISTS idx_inventory_log_type ON public.inventory_log USING btree (type);
CREATE INDEX IF NOT EXISTS idx_loyalty_credits_customer ON public.loyalty_order_credits USING btree (restaurant_id, customer_user_id);
CREATE INDEX IF NOT EXISTS idx_menu_items_session ON public.menu_items USING btree (session_id);
CREATE UNIQUE INDEX IF NOT EXISTS uq_order_delivery_pins_active ON public.order_delivery_pins USING btree (order_id) WHERE ((used_at IS NULL) AND (invalidated_at IS NULL));
CREATE INDEX IF NOT EXISTS idx_order_payments_restaurant_status ON public.order_payments USING btree (restaurant_id, status, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_assigned_rider ON public.orders USING btree (assigned_rider_id) WHERE (assigned_rider_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS idx_orders_customer ON public.orders USING btree (customer_user_id, session_id, table_id);
CREATE INDEX IF NOT EXISTS idx_orders_customer_token ON public.orders USING btree (session_id, table_id, customer_token) WHERE (customer_token IS NOT NULL);
CREATE INDEX IF NOT EXISTS idx_orders_delivery_area ON public.orders USING btree (session_id, fulfillment, area_name, status);
CREATE INDEX IF NOT EXISTS idx_orders_fulfillment ON public.orders USING btree (session_id, fulfillment);
CREATE INDEX IF NOT EXISTS idx_orders_session ON public.orders USING btree (session_id);
CREATE INDEX IF NOT EXISTS idx_orders_status ON public.orders USING btree (status);
CREATE INDEX IF NOT EXISTS idx_overheads_session ON public.overheads USING btree (session_id);
CREATE INDEX IF NOT EXISTS idx_payment_events_order ON public.payment_events USING btree (order_id, created_at);
CREATE INDEX IF NOT EXISTS idx_payment_records_restaurant ON public.payment_records USING btree (restaurant_id, payment_date DESC);
CREATE INDEX IF NOT EXISTS idx_payments_restaurant_id ON public.payments USING btree (restaurant_id);
CREATE INDEX IF NOT EXISTS idx_raw_materials_session ON public.raw_materials USING btree (session_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_raw_materials_session_name ON public.raw_materials USING btree (session_id, lower(name));
CREATE INDEX IF NOT EXISTS idx_recipes_menu_item ON public.recipes USING btree (menu_item_id);
CREATE INDEX IF NOT EXISTS idx_recipes_raw_material ON public.recipes USING btree (raw_material_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_recipes_unique ON public.recipes USING btree (menu_item_id, raw_material_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_restaurant_branches_default ON public.restaurant_branches USING btree (restaurant_id) WHERE ((is_default = true) AND (is_active = true));
CREATE INDEX IF NOT EXISTS idx_restaurant_branches_restaurant ON public.restaurant_branches USING btree (restaurant_id);
CREATE UNIQUE INDEX IF NOT EXISTS restaurant_branches_restaurant_id_branch_name_key ON public.restaurant_branches USING btree (restaurant_id, branch_name);
CREATE INDEX IF NOT EXISTS idx_restaurant_management_activation ON public.restaurant_management USING btree (activation_code);
CREATE INDEX IF NOT EXISTS idx_restaurant_management_status ON public.restaurant_management USING btree (activation_status);
CREATE INDEX IF NOT EXISTS idx_rpm_restaurant ON public.restaurant_payment_methods USING btree (restaurant_id, is_enabled);
CREATE INDEX IF NOT EXISTS idx_restaurant_payments_rid ON public.restaurant_payments USING btree (restaurant_id);
CREATE INDEX IF NOT EXISTS restaurant_reviews_public_idx ON public.restaurant_reviews USING btree (restaurant_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rider_access_user ON public.rider_access USING btree (user_id);
CREATE INDEX IF NOT EXISTS idx_rider_areas_restaurant ON public.rider_area_assignments USING btree (restaurant_id, area_name);
CREATE INDEX IF NOT EXISTS idx_rider_assign_hist_order ON public.rider_assignment_history USING btree (order_id, assigned_at DESC);
CREATE INDEX IF NOT EXISTS idx_rider_assign_hist_restaurant ON public.rider_assignment_history USING btree (restaurant_id, assigned_at DESC);
CREATE INDEX IF NOT EXISTS idx_rider_assign_hist_rider ON public.rider_assignment_history USING btree (rider_id, assigned_at DESC);
CREATE INDEX IF NOT EXISTS idx_rider_invitations_restaurant ON public.rider_invitations USING btree (restaurant_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_rider_invitations_token ON public.rider_invitations USING btree (invite_token);
CREATE UNIQUE INDEX IF NOT EXISTS idx_one_active_rider_link ON public.rider_portal_links USING btree (rider_id) WHERE (is_revoked = false);
CREATE INDEX IF NOT EXISTS idx_rider_portal_links_restaurant ON public.rider_portal_links USING btree (restaurant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rider_portal_sessions_rider ON public.rider_portal_sessions USING btree (rider_id, last_seen_at DESC);
CREATE INDEX IF NOT EXISTS idx_rider_ratings_rider ON public.rider_ratings USING btree (rider_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_riders_auth_user ON public.riders USING btree (auth_user_id) WHERE (auth_user_id IS NOT NULL);
CREATE UNIQUE INDEX IF NOT EXISTS idx_riders_phone_per_restaurant ON public.riders USING btree (restaurant_id, phone) WHERE (is_active = true);
CREATE INDEX IF NOT EXISTS idx_riders_restaurant_active ON public.riders USING btree (restaurant_id) WHERE (is_active = true);
CREATE INDEX IF NOT EXISTS idx_riders_restaurant_duty ON public.riders USING btree (restaurant_id, duty_status) WHERE (is_active = true);
CREATE UNIQUE INDEX IF NOT EXISTS sessions_one_active_branch_idx ON public.sessions USING btree (restaurant_id, COALESCE(branch_id, '00000000-0000-0000-0000-000000000000'::uuid)) WHERE (is_active = true);
CREATE INDEX IF NOT EXISTS idx_staff_access_user ON public.staff_access USING btree (user_id);
CREATE INDEX IF NOT EXISTS idx_sub_pay_req_pending ON public.subscription_payment_requests USING btree (status, created_at DESC) WHERE (status = 'pending'::text);
CREATE INDEX IF NOT EXISTS idx_sub_pay_req_restaurant ON public.subscription_payment_requests USING btree (restaurant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sub_pay_req_status ON public.subscription_payment_requests USING btree (status) WHERE (status = 'pending'::text);

-- 5. Production function definitions. PL/pgSQL bodies are installed before SQL wrappers.
CREATE OR REPLACE FUNCTION public._admin_log(p_action text, p_restaurant_id text, p_result text, p_meta jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  insert into admin_audit_log(action_type, restaurant_id, result, metadata)
  values (p_action, p_restaurant_id, coalesce(p_result,'ok'), coalesce(p_meta, '{}'::jsonb));
end;
$function$;
CREATE OR REPLACE FUNCTION public._consume_registration_rate_limit(p_rate_key text, p_limit integer, p_window interval)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_count integer;
begin
  insert into public.registration_rate_limits(rate_key, attempt_count, window_started_at, updated_at)
  values (p_rate_key, 1, now(), now())
  on conflict (rate_key) do update
    set attempt_count = case
          when public.registration_rate_limits.window_started_at <= now() - p_window then 1
          else public.registration_rate_limits.attempt_count + 1
        end,
        window_started_at = case
          when public.registration_rate_limits.window_started_at <= now() - p_window then now()
          else public.registration_rate_limits.window_started_at
        end,
        updated_at = now()
  returning attempt_count into v_count;

  return v_count <= greatest(coalesce(p_limit, 1), 1);
end;
$function$;
CREATE OR REPLACE FUNCTION public._generate_delivery_pin()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare b bytea; n bigint; lim bigint := 4294967296 - (4294967296 % 100000);
begin
  loop
    b := gen_random_bytes(4);
    n := get_byte(b,0)::bigint*16777216 + get_byte(b,1)::bigint*65536 + get_byte(b,2)::bigint*256 + get_byte(b,3);
    if n < lim then return lpad((n % 100000)::text, 5, '0'); end if;
  end loop;
end $function$;
CREATE OR REPLACE FUNCTION public._issue_delivery_pin(p_order_id uuid, p_restaurant_id text, p_actor uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare v_pin text := _generate_delivery_pin();
begin
  update order_delivery_pins set invalidated_at = now()
   where order_id = p_order_id and used_at is null and invalidated_at is null;
  insert into order_delivery_pins(order_id,restaurant_id,pin_hash,pin_cipher,expires_at,issued_by_user_id)
  values(p_order_id,p_restaurant_id,crypt(v_pin,gen_salt('bf',10)),
         pgp_sym_encrypt(v_pin,_pin_key(),'cipher-algo=aes256'),now()+interval '2 hours',p_actor);
  perform _payment_audit(p_order_id,p_restaurant_id,'DELIVERY_PIN_ISSUED',null,null,'staff',p_actor,null,null,null);
  return v_pin;
end $function$;
CREATE OR REPLACE FUNCTION public._orders_set_delivery_verification()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if new.fulfillment = 'delivery' and coalesce((select a.value from app_settings a where a.key='delivery_pin_enforced'),'false') = 'true' then
    new.delivery_verification_required := true;
  end if;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public._payment_assert_customer(p_session_id uuid, p_table_id text)
 RETURNS sessions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare uid uuid := auth.uid(); s sessions%rowtype;
begin
  if uid is null then raise exception 'Authentication required'; end if;
  select * into s from sessions where id=p_session_id and is_active=true;
  if not found or not exists(select 1 from customer_access where session_id=p_session_id and table_id=trim(p_table_id) and user_id=uid) then
    raise exception 'Customer session expired';
  end if;
  return s;
end $function$;
CREATE OR REPLACE FUNCTION public._payment_load_customer_order(p_session_id uuid, p_order_id uuid)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o orders%rowtype;
begin
  select * into o from orders where id=p_order_id and session_id=p_session_id and customer_user_id=auth.uid();
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  return o;
end $function$;
CREATE OR REPLACE FUNCTION public._pin_view(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare pr order_delivery_pins%rowtype; v_status text; v_pin text := null;
begin
  select * into pr from order_delivery_pins where order_id=p_order_id and used_at is null and invalidated_at is null;
  if not found then
    if exists(select 1 from order_delivery_pins where order_id=p_order_id and used_at is not null) then
      v_status := 'USED';
    else
      v_status := 'NOT_ISSUED';
    end if;
  elsif pr.expires_at <= now() then
    v_status := 'EXPIRED';
  elsif pr.attempts >= pr.max_attempts then
    v_status := 'LOCKED';
  elsif pr.pin_cipher is null then
    v_status := 'NOT_RECOVERABLE';   -- issued before encryption was enabled: staff must reissue
  else
    v_status := 'ACTIVE';
    v_pin := pgp_sym_decrypt(pr.pin_cipher,_pin_key());
  end if;
  return jsonb_build_object('pin_status',v_status,'delivery_pin',v_pin,
    'expires_at',pr.expires_at,'attempts_used',pr.attempts,'max_attempts',pr.max_attempts,
    'used_at',(select max(used_at) from order_delivery_pins where order_id=p_order_id));
end $function$;
CREATE OR REPLACE FUNCTION public._staff_login_unratelimited(p_restaurant_name text, p_pin text, p_activation_code text DEFAULT ''::text, p_tab_secret text DEFAULT ''::text, p_silent boolean DEFAULT false, p_device_token text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_restaurant_id text;
  v_active sessions%rowtype;
  v_old sessions%rowtype;
  v_new sessions%rowtype;
  v_access staff_access%rowtype;
  v_code activation_codes%rowtype;
  v_plan restaurant_plans%rowtype;
  v_plan_json jsonb;
  v_pay jsonb;
  v_now timestamptz := now();
  v_device_hash text := case when length(trim(coalesce(p_device_token, ''))) >= 16
                             then encode(digest(trim(p_device_token), 'sha256'), 'hex') end;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(coalesce(p_pin, ''))) > 32 then raise exception 'INVALID_PIN'; end if;
  if length(v_slug) < 2 or length(v_slug) > 80 then raise exception 'INVALID_RESTAURANT'; end if;
  if length(trim(coalesce(p_tab_secret, ''))) < 16 then raise exception 'Tab session missing'; end if;

  -- 1) Plan lookup: exact id first, then normalised name.
  select * into v_plan from restaurant_plans where restaurant_id = v_slug;
  if not found then
    select * into v_plan from restaurant_plans
    where btrim(lower(regexp_replace(coalesce(restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-') = v_slug
    order by created_at desc
    limit 1;
  end if;
  if not found then raise exception 'RESTAURANT_NOT_PROVISIONED'; end if;
  v_restaurant_id := v_plan.restaurant_id;

  v_plan_json := ensure_restaurant_plan_access(v_restaurant_id, p_restaurant_name);
  select * into v_plan from restaurant_plans where restaurant_id = v_restaurant_id;
  v_pay := list_active_payment_accounts();

  -- 1b) Self-registered restaurant on a NEW device: recovery code is required.
  if v_plan.registered_via = 'self' and v_plan.activation_required = false
     and (v_device_hash is null or v_plan.device_hash is distinct from v_device_hash) then
    if v_plan.recovery_hash is null
       or encode(digest(upper(trim(coalesce(p_activation_code, ''))), 'sha256'), 'hex') <> v_plan.recovery_hash then
      raise exception 'NEW_DEVICE_RECOVERY_CODE_REQUIRED';
    end if;
  end if;

  -- 2) A session is already live for this restaurant: PIN + resume or takeover rule.
  select * into v_active from sessions
  where restaurant_id = v_restaurant_id and is_active = true
  order by created_at desc limit 1 for update;
  if found then
    if v_active.pin_hash is null or crypt(p_pin, v_active.pin_hash) <> v_active.pin_hash then raise exception 'INVALID_PIN'; end if;
    select * into v_access from staff_access where session_id = v_active.id;
    if found and v_access.user_id = v_uid and v_access.tab_secret = p_tab_secret then
      update staff_access set last_seen_at = v_now where session_id = v_active.id;
      update sessions set last_seen_at = v_now where id = v_active.id;
      if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
      return jsonb_build_object('ok', true, 'session', to_jsonb(v_active) - 'pin_hash', 'resumed', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
    end if;
    if p_silent then return jsonb_build_object('ok', false, 'code', 'SILENT_RESUME_FAILED'); end if;
    if found and v_access.last_seen_at > v_now - interval '45 seconds' then raise exception 'RESTAURANT_ALREADY_ACTIVE'; end if;
    update staff_access set user_id = v_uid, tab_secret = p_tab_secret, last_seen_at = v_now where session_id = v_active.id;
    if not found then insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_active.id, v_uid, p_tab_secret, v_now); end if;
    update sessions set last_seen_at = v_now where id = v_active.id;
    select * into v_active from sessions where id = v_active.id;
    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok', true, 'session', to_jsonb(v_active) - 'pin_hash', 'resumed', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
  end if;

  -- 3) Earlier shift existed: new shift with the same PIN (no code needed).
  select * into v_old from sessions where restaurant_id = v_restaurant_id order by created_at desc limit 1;
  if found then
    if v_old.pin_hash is null or crypt(p_pin, v_old.pin_hash) <> v_old.pin_hash then raise exception 'INVALID_PIN'; end if;
    insert into sessions(
      restaurant_id, restaurant_name, pin_hash, qr_secret, rider_secret, is_active,
      shift_started_at, last_seen_at, logo_url, theme, tax_percent, tax_label
    ) values(
      v_restaurant_id, v_plan.restaurant_name, v_old.pin_hash,
      coalesce(nullif(trim(v_old.qr_secret), ''), encode(gen_random_bytes(16), 'hex')),
      coalesce(nullif(trim(v_old.rider_secret), ''), encode(gen_random_bytes(24), 'hex')),
      true, v_now, v_now, v_old.logo_url, coalesce(v_old.theme, '{}'::jsonb),
      coalesce(v_old.tax_percent, 0), coalesce(nullif(v_old.tax_label, ''), 'Tax')
    ) returning * into v_new;

    insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_new.id, v_uid, p_tab_secret, v_now);

    -- Copy menu_items using the real schema columns (photo_url, badge, stock_quantity, translations).
    insert into menu_items(session_id, category, name, price, photo_url, badge, is_available, sort_order, stock_quantity, translations)
      select v_new.id, category, name, price, photo_url, badge, is_available, sort_order, stock_quantity, coalesce(translations, '{}'::jsonb)
      from menu_items where session_id = v_old.id;

    begin
      insert into delivery_areas(session_id, name, charge)
        select v_new.id, name, charge from delivery_areas where session_id = v_old.id;
    exception when others then null;
    end;

    begin
      insert into deals(session_id, name, description, price, original_price, photo_url, is_active, valid_from, valid_until, mood_tags, sort_order)
        select v_new.id, name, description, price, original_price, photo_url, is_active, valid_from, valid_until, mood_tags, sort_order
        from deals where session_id = v_old.id;
    exception when others then null;
    end;

    -- Carry over Costing & Inventory (raw_materials, overheads, recipes) across shifts.
    begin
      insert into raw_materials(session_id, name, unit, current_stock, avg_cost_per_unit, last_purchase_price, min_stock_alert, is_active, notes)
        select v_new.id, name, unit, current_stock, avg_cost_per_unit, last_purchase_price, min_stock_alert, is_active, notes
        from raw_materials where session_id = v_old.id
        on conflict do nothing;

      insert into overheads(session_id, name, monthly_amount, allocation_method, expected_monthly_plates, is_active)
        select v_new.id, name, monthly_amount, allocation_method, expected_monthly_plates, is_active
        from overheads where session_id = v_old.id;

      insert into recipes(menu_item_id, raw_material_id, quantity)
        select m_new.id, rm_new.id, r.quantity
        from recipes r
        join menu_items m_old on m_old.id = r.menu_item_id and m_old.session_id = v_old.id
        join menu_items m_new on m_new.session_id = v_new.id and m_new.category = m_old.category and m_new.name = m_old.name
        join raw_materials rm_old on rm_old.id = r.raw_material_id and rm_old.session_id = v_old.id
        join raw_materials rm_new on rm_new.session_id = v_new.id and lower(rm_new.name) = lower(rm_old.name)
        on conflict do nothing;
    exception when others then null;
    end;

    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok', true, 'session', to_jsonb(v_new) - 'pin_hash', 'new_shift', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
  end if;

  -- 4) First ever login: activation code required.
  if length(trim(coalesce(p_activation_code, ''))) < 4 then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  select * into v_code from activation_codes
  where upper(trim(code)) = upper(trim(p_activation_code))
    and is_used = false
    and coalesce(is_revoked, false) = false
    and (restaurant_id is null or restaurant_id = v_restaurant_id)
  for update;
  if not found then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  if v_plan.initial_pin_hash is null or crypt(p_pin, v_plan.initial_pin_hash) <> v_plan.initial_pin_hash then raise exception 'INVALID_PIN'; end if;

  insert into sessions(
    restaurant_id, restaurant_name, pin_hash, qr_secret, rider_secret, is_active,
    shift_started_at, last_seen_at, tax_percent, tax_label
  ) values(
    v_restaurant_id, v_plan.restaurant_name, v_plan.initial_pin_hash,
    encode(gen_random_bytes(16), 'hex'), encode(gen_random_bytes(24), 'hex'),
    true, v_now, v_now, 0, 'Tax'
  ) returning * into v_new;

  update activation_codes set is_used = true, used_by = v_restaurant_id, used_at = v_now where id = v_code.id;

  update restaurant_plans
  set activation_required = false, initial_pin_hash = null, device_hash = coalesce(v_device_hash, device_hash), updated_at = v_now
  where restaurant_id = v_restaurant_id;

  insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_new.id, v_uid, p_tab_secret, v_now);

  return jsonb_build_object('ok', true, 'session', to_jsonb(v_new) - 'pin_hash', 'new_restaurant', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
exception when unique_violation then
  raise exception 'RESTAURANT_ALREADY_ACTIVE';
end;
$function$;
CREATE OR REPLACE FUNCTION public._sync_plan_statuses()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  update restaurant_plans set
    plan_status = case
      when plan_status in ('complimentary','archived') then plan_status
      when plan_status = 'suspended' then 'suspended'
      when plan_status in ('sold_out','expired') then 'sold_out'
      when coalesce(paid_until, trial_ends_at) is not null
        and coalesce(paid_until, trial_ends_at) < now()
        and coalesce(grace_ends_at, coalesce(paid_until, trial_ends_at) + interval '10 days') < now()
        then 'sold_out'
      when coalesce(paid_until, trial_ends_at) is not null
        and coalesce(paid_until, trial_ends_at) < now()
        then 'overdue'
      else plan_status
    end,
    grace_ends_at = case
      when plan_status in ('complimentary','archived','suspended') then grace_ends_at
      when coalesce(paid_until, trial_ends_at) < now() and grace_ends_at is null
        then coalesce(paid_until, trial_ends_at) + interval '10 days'
      else grace_ends_at
    end,
    sold_out_at = case
      when plan_status not in ('sold_out','expired','complimentary','archived','suspended')
        and coalesce(grace_ends_at, coalesce(paid_until, trial_ends_at) + interval '10 days') < now()
        and coalesce(paid_until, trial_ends_at) < now()
        then coalesce(sold_out_at, now())
      else sold_out_at
    end,
    updated_at = now()
  where plan_status not in ('complimentary','archived');
end;
$function$;
CREATE OR REPLACE FUNCTION public.activate_restaurant(p_activation_code text, p_restaurant_name text, p_initial_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_code public.activation_codes%rowtype;
  v_restaurant_id text;
  v_encrypted text;
  v_session public.sessions%rowtype;
begin

  if length(trim(coalesce(p_restaurant_name,''))) < 2 then
    raise exception 'Restaurant name is required';
  end if;

  if length(trim(coalesce(p_initial_pin,''))) < 4
     or length(trim(coalesce(p_initial_pin,''))) > 32 then
    raise exception 'Invalid initial PIN';
  end if;

  select *
    into v_code
  from public.activation_codes
  where code = upper(trim(p_activation_code))
    and is_used = false
  for update;

  if not found then
    raise exception 'Invalid or already used activation code';
  end if;

  v_restaurant_id :=
    lower(
      trim(
        regexp_replace(
          p_restaurant_name,
          '[^a-zA-Z0-9]+',
          '-',
          'g'
        )
      )
    );

  if length(v_restaurant_id) < 2 then
    raise exception 'Invalid restaurant name';
  end if;

  -- If restaurant ID already exists, stop instead of damaging old data.
  if exists (
    select 1
    from public.sessions
    where restaurant_id = v_restaurant_id
  ) then
    raise exception 'Restaurant name already exists';
  end if;

  v_encrypted :=
    public.private_encrypt_restaurant_pin(
      trim(p_initial_pin)
    );

  insert into public.sessions (
    restaurant_id,
    restaurant_name,
    pin_hash,
    is_active,
    shift_started_at,
    last_seen_at,
    tax_percent,
    tax_label
  )
  values (
    v_restaurant_id,
    trim(p_restaurant_name),
    crypt(trim(p_initial_pin), gen_salt('bf',10)),
    true,
    now(),
    now(),
    0,
    'Tax'
  )
  returning * into v_session;

  insert into public.restaurant_management (
    restaurant_id,
    restaurant_name,
    activation_code,
    activation_status,
    joining_date,
    initial_pin_hash,
    encrypted_pin,
    pin_changed_at
  )
  values (
    v_restaurant_id,
    trim(p_restaurant_name),
    v_code.code,
    'active',
    now(),
    crypt(trim(p_initial_pin), gen_salt('bf',10)),
    v_encrypted,
    null
  );

  update public.activation_codes
  set
    is_used = true,
    used_by = v_session.id::text,
    used_at = now(),
    restaurant_id = v_restaurant_id,
    initial_pin_hash = crypt(
      trim(p_initial_pin),
      gen_salt('bf',10)
    )
  where id = v_code.id;

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_restaurant_id,
    'restaurant_name', v_session.restaurant_name,
    'joining_date', v_session.created_at,
    'activation_code', v_code.code
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_archive_restaurant(p_admin_key text, p_restaurant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_id text := lower(trim(p_restaurant_id));
begin
  perform _admin_assert(p_admin_key);
  if not exists(select 1 from restaurant_plans where restaurant_id=v_id) then raise exception 'RESTAURANT_NOT_FOUND'; end if;
  update restaurant_plans set archived_at=coalesce(archived_at, now()), updated_at=now() where restaurant_id=v_id;
  update sessions set is_active=false where restaurant_id=v_id and is_active=true;
  insert into admin_audit_log(action_type,restaurant_id,result,details) values('archive_restaurant',v_id,'success','{}'::jsonb);
  return jsonb_build_object('ok',true,'restaurant_id',v_id,'archived',true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_change_key(p_admin_key text, p_old_key text, p_new_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  if trim(coalesce(p_old_key,''))<>trim(coalesce(p_admin_key,'')) then raise exception 'ADMIN_UNAUTHORIZED'; end if;
  if length(trim(coalesce(p_new_key,'')))<8 then raise exception 'ADMIN_KEY_TOO_SHORT'; end if;
  update app_settings set value=trim(p_new_key),updated_at=now() where key='admin_key';
  return jsonb_build_object('ok',true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_create_codes(p_admin_key text, p_codes text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare c text; n int:=0; code_clean text;
begin
  perform _admin_assert(p_admin_key);
  if p_codes is null or array_length(p_codes,1) is null then raise exception 'NO_CODES'; end if;
  foreach c in array p_codes loop
    code_clean:=upper(trim(c));
    if code_clean<>'' then
      begin insert into activation_codes(code) values(code_clean); n:=n+1; exception when unique_violation then null; end;
    end if;
  end loop;
  return jsonb_build_object('ok',true,'inserted',n);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_create_restaurant(p_admin_key text, p_restaurant_name text, p_pin text, p_plan_status text DEFAULT 'trial'::text, p_days integer DEFAULT 30, p_billing_cycle text DEFAULT 'month'::text, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_id text := lower(trim(regexp_replace(coalesce(p_restaurant_name,''), '[^a-zA-Z0-9]+', '-', 'g')));
  v_now timestamptz := now();
  v_status text := coalesce(nullif(trim(p_plan_status),''), 'trial');
  v_days int := greatest(coalesce(p_days, 30), 1);
  v_cycle text := coalesce(nullif(trim(p_billing_cycle),''), 'month');
  v_sid uuid;
begin
  perform _admin_assert(p_admin_key);
  if length(v_id) < 2 then raise exception 'INVALID_NAME'; end if;
  if length(trim(coalesce(p_pin,''))) < 4 then raise exception 'INVALID_PIN'; end if;
  if v_cycle = 'year' and v_status = 'active' then v_days := greatest(v_days, 365); end if;

  insert into restaurant_plans (restaurant_id, restaurant_name, plan_status, trial_ends_at, paid_until, billing_cycle, activated_at, notes)
  values (v_id, trim(p_restaurant_name), v_status,
    case when v_status = 'trial' then v_now + make_interval(days => v_days) else null end,
    case when v_status = 'active' then v_now + make_interval(days => v_days) else null end,
    v_cycle, v_now, p_notes)
  on conflict (restaurant_id) do update set
    restaurant_name = excluded.restaurant_name,
    plan_status = excluded.plan_status,
    trial_ends_at = coalesce(excluded.trial_ends_at, restaurant_plans.trial_ends_at),
    paid_until = coalesce(excluded.paid_until, restaurant_plans.paid_until),
    billing_cycle = excluded.billing_cycle,
    notes = coalesce(excluded.notes, restaurant_plans.notes),
    grace_ends_at = null, sold_out_at = null, suspended_at = null, updated_at = v_now;

  -- seed inactive session template only if none exists (PIN hashed)
  if not exists (select 1 from sessions where restaurant_id = v_id and is_active = true) then
    insert into sessions(restaurant_id, restaurant_name, pin_hash, is_active, shift_started_at, last_seen_at, tax_percent, tax_label, closed_at)
    values (v_id, trim(p_restaurant_name), crypt(trim(p_pin), gen_salt('bf', 10)), false, v_now, v_now, 0, 'Tax', v_now)
    returning id into v_sid;
  end if;

  perform _admin_log('RESTAURANT_CREATED', v_id, 'ok', jsonb_build_object('plan', v_status, 'has_session', v_sid is not null));
  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_id,
    'plan', (select to_jsonb(p) from restaurant_plans p where restaurant_id = v_id)
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_create_restaurant(p_admin_key text, p_restaurant_name text, p_pin text, p_plan_status text DEFAULT 'trial'::text, p_days integer DEFAULT 30, p_billing_cycle text DEFAULT 'month'::text, p_notes text DEFAULT NULL::text, p_activation_code text DEFAULT ''::text, p_contact_name text DEFAULT NULL::text, p_contact_phone text DEFAULT NULL::text, p_contact_email text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_city text DEFAULT NULL::text, p_plan_tier text DEFAULT 'growth'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_name text := trim(coalesce(p_restaurant_name, ''));
  v_id text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_status text := coalesce(nullif(trim(p_plan_status), ''), 'trial');
  v_cycle text := coalesce(nullif(trim(p_billing_cycle), ''), 'month');
  v_tier text := lower(coalesce(nullif(trim(p_plan_tier), ''), 'growth'));
  v_days int := greatest(coalesce(p_days, 30), 1);
  v_now timestamptz := now();
  v_code text := upper(trim(coalesce(p_activation_code, '')));
  v_code_row activation_codes%rowtype;
  v_plan restaurant_plans%rowtype;
begin
  perform _admin_assert(p_admin_key);

  if length(v_name) < 2 or length(v_id) < 2 then raise exception 'INVALID_NAME'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(p_pin)) > 32 then raise exception 'INVALID_PIN'; end if;
  if v_status not in ('trial', 'active', 'complimentary') then raise exception 'INVALID_PLAN_STATUS'; end if;
  if v_cycle not in ('month', 'six_months', 'year') then raise exception 'INVALID_BILLING_CYCLE'; end if;
  if v_tier not in ('starter', 'growth', 'pro') then raise exception 'INVALID_PLAN_TIER'; end if;
  if length(coalesce(p_contact_name, '')) > 120 or length(coalesce(p_contact_phone, '')) > 30
     or length(coalesce(p_contact_email, '')) > 160 or length(coalesce(p_address, '')) > 300
     or length(coalesce(p_city, '')) > 80 then
    raise exception 'FIELD_TOO_LONG';
  end if;
  if v_cycle = 'six_months' and v_status = 'active' then v_days := greatest(v_days, 180); end if;
  if v_cycle = 'year' and v_status = 'active' then v_days := greatest(v_days, 365); end if;

  if exists(select 1 from restaurant_plans where restaurant_id = v_id) then
    raise exception 'RESTAURANT_EXISTS';
  end if;

  if v_code = '' then
    loop
      v_code := 'TO-' || upper(substr(encode(gen_random_bytes(5), 'hex'), 1, 8));
      exit when not exists(select 1 from activation_codes where code = v_code);
    end loop;
    insert into activation_codes(code, is_used, is_revoked, restaurant_id, assigned_at)
    values(v_code, false, false, v_id, v_now);
  else
    select * into v_code_row from activation_codes where upper(trim(code)) = v_code for update;
    if not found then raise exception 'ACTIVATION_CODE_NOT_FOUND'; end if;
    if v_code_row.is_used or v_code_row.is_revoked then raise exception 'ACTIVATION_CODE_UNAVAILABLE'; end if;
    if v_code_row.restaurant_id is not null and v_code_row.restaurant_id <> v_id then
      raise exception 'ACTIVATION_CODE_ASSIGNED';
    end if;
    update activation_codes set restaurant_id = v_id, assigned_at = v_now where id = v_code_row.id;
  end if;

  insert into restaurant_plans(
    restaurant_id, restaurant_name, plan_status, plan_tier, trial_ends_at, paid_until,
    billing_cycle, activated_at, notes, activation_required, initial_pin_hash,
    contact_name, contact_phone, contact_email, address, city
  ) values(
    v_id, v_name, v_status, v_tier,
    case when v_status = 'trial' then v_now + make_interval(days => v_days) else null end,
    case when v_status = 'active' then v_now + make_interval(days => v_days) else null end,
    v_cycle, v_now, nullif(trim(coalesce(p_notes, '')), ''), true,
    crypt(trim(p_pin), gen_salt('bf', 10)),
    nullif(trim(coalesce(p_contact_name, '')), ''),
    nullif(trim(coalesce(p_contact_phone, '')), ''),
    nullif(trim(coalesce(p_contact_email, '')), ''),
    nullif(trim(coalesce(p_address, '')), ''),
    nullif(trim(coalesce(p_city, '')), '')
  ) returning * into v_plan;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('create_restaurant', v_id, 'success', jsonb_build_object(
    'name', v_name, 'plan', v_status, 'plan_tier', v_tier, 'billing_cycle', v_cycle, 'activation_code', v_code
  ));

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_id,
    'restaurant_name', v_name,
    'activation_code', v_code,
    'activation_required', true,
    'plan', to_jsonb(v_plan) - 'initial_pin_hash'
  );
exception when unique_violation then
  raise exception 'RESTAURANT_EXISTS';
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_dashboard_stats(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare r jsonb;
begin
  perform _admin_assert(p_admin_key);
  select jsonb_build_object(
    'total',(select count(*) from restaurant_plans),
    'active',(select count(*) from restaurant_plans where plan_status='active'),
    'trial',(select count(*) from restaurant_plans where plan_status='trial'),
    'monthly',(select count(*) from restaurant_plans where billing_cycle='month' and plan_status not in ('sold_out','suspended')),
    'six_months',(select count(*) from restaurant_plans where billing_cycle='six_months' and plan_status not in ('sold_out','suspended')),
    'yearly',(select count(*) from restaurant_plans where billing_cycle='year' and plan_status not in ('sold_out','suspended')),
    'complimentary',(select count(*) from restaurant_plans where plan_status='complimentary'),
    'due_soon',(select count(*) from restaurant_plans where plan_status in ('trial','active') and coalesce(paid_until,trial_ends_at) between now() and now()+interval '7 days'),
    'overdue',(select count(*) from restaurant_plans where plan_status='overdue'),
    'suspended',(select count(*) from restaurant_plans where plan_status='suspended'),
    'sold_out',(select count(*) from restaurant_plans where plan_status='sold_out'),
    'recent_7d',(select count(*) from restaurant_plans where activated_at>=now()-interval '7 days'),
    'revenue',(select coalesce(sum(amount),0) from payment_records)
  ) into r;
  return r;
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_delete_audit(p_admin_key text, p_ids uuid[] DEFAULT NULL::uuid[], p_before timestamp with time zone DEFAULT NULL::timestamp with time zone, p_all boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_count int := 0;
  v_mode text;
begin
  perform _admin_assert(p_admin_key);

  if coalesce(p_all, false) then
    v_mode := 'all';
    delete from admin_audit_log where true;
  elsif p_ids is not null and array_length(p_ids, 1) > 0 then
    v_mode := 'selected';
    delete from admin_audit_log where id = any(p_ids);
  elsif p_before is not null then
    v_mode := 'before';
    delete from admin_audit_log where created_at < p_before;
  else
    raise exception 'NOTHING_SELECTED';
  end if;

  get diagnostics v_count = row_count;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values ('audit_delete', null, 'success',
          jsonb_build_object('mode', v_mode, 'deleted', v_count));

  return jsonb_build_object('ok', true, 'deleted', v_count);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_delete_code(p_admin_key text, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  delete from activation_codes where upper(trim(code))=upper(trim(p_code)) and is_used=false and restaurant_id is null;
  return jsonb_build_object('ok',true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_delete_payment_account(p_admin_key text, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  delete from payment_accounts where id = p_id;
  return jsonb_build_object('ok', true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_delete_restaurant(p_admin_key text, p_restaurant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_id text:=lower(trim(p_restaurant_id));
begin
  perform _admin_assert(p_admin_key);
  if not exists(select 1 from restaurant_plans where restaurant_id=v_id)
     and not exists(select 1 from sessions where restaurant_id=v_id) then
    raise exception 'RESTAURANT_NOT_FOUND';
  end if;
  -- hard delete related rows (order history may cascade depending on FKs)
  begin delete from staff_access where session_id in (select id from sessions where restaurant_id=v_id); exception when others then null; end;
  begin delete from customer_access where session_id in (select id from sessions where restaurant_id=v_id); exception when others then null; end;
  begin delete from rider_access where session_id in (select id from sessions where restaurant_id=v_id); exception when others then null; end;
  begin delete from activation_codes where restaurant_id=v_id; exception when others then null; end;
  begin delete from payment_records where restaurant_id=v_id; exception when others then null; end;
  begin delete from sessions where restaurant_id=v_id; exception when others then null; end;
  begin delete from restaurant_plans where restaurant_id=v_id; exception when others then null; end;
  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('delete_restaurant', v_id, 'success', '{}'::jsonb);
  return jsonb_build_object('ok', true, 'restaurant_id', v_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_find_restaurant(p_admin_key text, p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_id text := btrim(lower(regexp_replace(coalesce(p_name,''),'[^a-zA-Z0-9]+','-','g')),'-');
  v_plan restaurant_plans%rowtype;
  v_code text;
begin
  perform _admin_assert(p_admin_key);
  if v_id = '' then
    return jsonb_build_object('ok', true, 'found', false, 'restaurant_id', v_id);
  end if;

  select * into v_plan from restaurant_plans where restaurant_id = v_id;
  if not found then
    return jsonb_build_object('ok', true, 'found', false, 'restaurant_id', v_id);
  end if;

  select code into v_code
  from activation_codes
  where restaurant_id = v_id
  order by (is_used = false) desc, created_at desc
  limit 1;

  return jsonb_build_object(
    'ok', true,
    'found', true,
    'restaurant_id', v_id,
    'restaurant_name', v_plan.restaurant_name,
    'plan_status', v_plan.plan_status,
    'activation_required', coalesce(v_plan.activation_required, false),
    'activation_code', v_code
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_generate_activation_code(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_code text;
  v_row activation_codes%rowtype;
begin
  perform _admin_assert(p_admin_key);
  loop
    v_code := 'TO-' || upper(substr(encode(gen_random_bytes(5),'hex'),1,8));
    begin
      insert into activation_codes(code,is_used,is_revoked)
      values(v_code,false,false)
      returning * into v_row;
      exit;
    exception when unique_violation then
      null;
    end;
  end loop;
  return jsonb_build_object('ok',true,'code',v_row.code,'id',v_row.id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_generate_activation_code(p_admin_key text, p_initial_pin text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE
  v_code text;
  v_hash text;
BEGIN
  IF NOT public.verify_admin_key(p_admin_key) THEN
    RAISE EXCEPTION 'INVALID_ADMIN_KEY';
  END IF;

  IF length(trim(coalesce(p_initial_pin, ''))) < 4
     OR length(trim(coalesce(p_initial_pin, ''))) > 32 THEN
    RAISE EXCEPTION 'PIN must be 4 to 32 characters';
  END IF;

  v_hash := crypt(trim(p_initial_pin), gen_salt('bf', 10));

  LOOP
    v_code := lpad(
      (floor(random() * 10000))::int::text,
      4,
      '0'
    );

    EXIT WHEN NOT EXISTS (
      SELECT 1
      FROM public.activation_codes
      WHERE code = v_code
    );
  END LOOP;

  INSERT INTO public.activation_codes (
    code,
    is_used,
    initial_pin_hash,
    created_at
  )
  VALUES (
    v_code,
    false,
    v_hash,
    now()
  );

  RETURN v_code;
END;
$function$;
CREATE OR REPLACE FUNCTION public.admin_get_restaurants(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_ok boolean;
begin

  select public.verify_admin_key(p_admin_key)
    into v_ok;

  if not coalesce(v_ok,false) then
    raise exception 'Invalid Admin Key';
  end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'restaurant_id', rm.restaurant_id,
          'restaurant_name', rm.restaurant_name,
          'activation_code', rm.activation_code,
          'activation_status', rm.activation_status,
          'joining_date', rm.joining_date,
          'pin_changed_at', rm.pin_changed_at,
          'created_at', rm.created_at,
          'updated_at', rm.updated_at
        )
        order by rm.joining_date desc
      )
      from public.restaurant_management rm
    ),
    '[]'::jsonb
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_get_settings(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare r jsonb;
begin
  perform _admin_assert(p_admin_key);
  select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into r from app_settings where key<>'admin_key';
  return r;
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_issue_activation_code(p_admin_key text, p_restaurant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_id text := btrim(lower(coalesce(p_restaurant_id,'')));
  v_plan restaurant_plans%rowtype;
  v_code text;
begin
  perform _admin_assert(p_admin_key);

  select * into v_plan from restaurant_plans where restaurant_id = v_id;
  if not found then raise exception 'RESTAURANT_NOT_FOUND'; end if;
  if coalesce(v_plan.activation_required, false) = false then
    raise exception 'ALREADY_ACTIVATED';
  end if;

  -- Revoke older unused codes for this restaurant so only one is valid.
  update activation_codes
  set is_revoked = true
  where restaurant_id = v_id and is_used = false;

  loop
    v_code := 'TO-' || upper(substr(encode(gen_random_bytes(5),'hex'),1,8));
    exit when not exists(select 1 from activation_codes where code = v_code);
  end loop;

  insert into activation_codes(code, is_used, is_revoked, restaurant_id, assigned_at)
  values(v_code, false, false, v_id, now());

  return jsonb_build_object('ok', true, 'restaurant_id', v_id, 'code', v_code);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_audit(p_admin_key text, p_limit integer DEFAULT 150)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  return (
    select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc), '[]'::jsonb)
    from (
      select id, action_type, restaurant_id, result, details, created_at
      from admin_audit_log
      order by created_at desc
      limit greatest(least(coalesce(p_limit,150),500),1)
    ) a
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_branch_requests(p_admin_key text, p_status text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', q.id,
      'restaurant_id', q.restaurant_id,
      'restaurant_name', coalesce(r.restaurant_name, q.restaurant_id),
      'branch_name', q.branch_name,
      'area', q.area,
      'address', q.address,
      'phone', q.phone,
      'notes', q.notes,
      'status', q.status,
      'admin_note', q.admin_note,
      'requested_at', q.requested_at,
      'reviewed_at', q.reviewed_at
    ) order by q.requested_at desc), '[]'::jsonb)
    from branch_requests q
    left join restaurant_plans r on r.restaurant_id = q.restaurant_id
    where nullif(trim(coalesce(p_status, '')), '') is null
       or q.status = trim(p_status)
  );
end $function$;
CREATE OR REPLACE FUNCTION public.admin_list_branches(p_admin_key text, p_restaurant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_id text := lower(trim(p_restaurant_id));
begin
  perform _admin_assert(p_admin_key);
  return (
    select coalesce(jsonb_agg(to_jsonb(b) order by b.is_default desc, b.branch_name), '[]'::jsonb)
    from restaurant_branches b
    where b.restaurant_id = v_id
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_codes(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id',c.id,'code',c.code,'restaurant_id',c.restaurant_id,
      'is_used',c.is_used,'is_revoked',c.is_revoked,'used_by',c.used_by,
      'assigned_at',c.assigned_at,'used_at',c.used_at,'created_at',c.created_at,
      'status',case when c.is_revoked then 'revoked' when c.is_used then 'used' when c.restaurant_id is not null then 'assigned' else 'unused' end
    ) order by c.created_at desc),'[]'::jsonb)
    from activation_codes c
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_payment_accounts(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  return (select coalesce(jsonb_agg(to_jsonb(p) order by sort_order, created_at), '[]'::jsonb) from payment_accounts p);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_payment_requests(p_admin_key text, p_status text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', r.id, 'restaurant_id', r.restaurant_id, 'restaurant_name', coalesce(s.restaurant_name, r.restaurant_id),
      'amount', r.amount, 'currency', r.currency, 'method', r.method, 'transaction_id', r.transaction_id,
      'payment_date', r.payment_date, 'proof_url', r.proof_url, 'status', r.status, 'admin_note', r.admin_note,
      'billing_cycle', r.billing_cycle, 'plan_tier', coalesce(r.plan_tier, 'growth'),
      'created_at', r.created_at, 'reviewed_at', r.reviewed_at,
      'payment_account_id', r.payment_account_id, 'customer_confirmed', r.customer_confirmed,
      'price_locked', r.price_locked, 'currency_locked', r.currency_locked,
      'bank_name', pa.bank_name, 'account_title', pa.account_title
    ) order by r.created_at desc), '[]'::jsonb)
    from subscription_payment_requests r
    left join lateral(
      select restaurant_name
      from sessions
      where restaurant_id = r.restaurant_id
      order by shift_started_at desc nulls last
      limit 1
    ) s on true
    left join payment_accounts pa on pa.id = r.payment_account_id
    where p_status is null or r.status = p_status
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_payments(p_admin_key text, p_restaurant_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  return (select coalesce(jsonb_agg(to_jsonb(p) order by p.payment_date desc),'[]'::jsonb)
          from payment_records p
          where p_restaurant_id is null or p.restaurant_id=lower(trim(p_restaurant_id)));
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_restaurant_reviews(p_admin_key text, p_status text DEFAULT 'pending'::text)
 RETURNS TABLE(id uuid, restaurant_id text, restaurant_name text, order_id uuid, display_name text, stars integer, review_text text, status text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
 perform _admin_assert(p_admin_key);
 return query
 select r.id,r.restaurant_id,coalesce(s.restaurant_name,r.restaurant_id),r.order_id,r.display_name,r.stars,r.review_text,r.status,r.created_at
 from public.restaurant_reviews r
 left join lateral (select ss.restaurant_name from public.sessions ss where ss.restaurant_id=r.restaurant_id order by ss.created_at desc limit 1) s on true
 where p_status is null or p_status='' or r.status=p_status
 order by r.created_at desc limit 250;
end $function$;
CREATE OR REPLACE FUNCTION public.admin_list_restaurants(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_grace_days int := 10;
begin
  perform _admin_assert(p_admin_key);
  select greatest(coalesce(nullif(value, '')::int, 10), 0)
  into v_grace_days from app_settings where key = 'default_grace_days';

  update restaurant_plans p set
    plan_status = case
      when plan_status = 'complimentary' then plan_status
      when plan_status in ('sold_out', 'expired') then 'sold_out'
      when coalesce(paid_until, trial_ends_at) is not null
       and coalesce(grace_ends_at, coalesce(paid_until, trial_ends_at) + make_interval(days => v_grace_days)) < now() then 'sold_out'
      when coalesce(paid_until, trial_ends_at) is not null
       and coalesce(paid_until, trial_ends_at) < now() then 'overdue'
      else plan_status end,
    grace_ends_at = case
      when plan_status = 'complimentary' then grace_ends_at
      when coalesce(paid_until, trial_ends_at) < now() and grace_ends_at is null
        then coalesce(paid_until, trial_ends_at) + make_interval(days => v_grace_days)
      else grace_ends_at end,
    sold_out_at = case
      when plan_status not in ('sold_out', 'expired', 'complimentary')
       and coalesce(grace_ends_at, coalesce(paid_until, trial_ends_at) + make_interval(days => v_grace_days)) < now()
       and coalesce(paid_until, trial_ends_at) < now() then coalesce(sold_out_at, now())
      else sold_out_at end,
    updated_at = now()
  where plan_status <> 'complimentary';

  return (
    select coalesce(jsonb_agg(row_to_json(t)::jsonb order by t.activated_at desc), '[]'::jsonb)
    from (
      select
        p.restaurant_id,
        p.restaurant_name,
        p.plan_status,
        coalesce(p.plan_tier, 'growth') as plan_tier,
        p.trial_ends_at,
        p.paid_until,
        p.activated_at,
        p.notes,
        p.updated_at,
        p.billing_cycle,
        p.grace_ends_at,
        p.sold_out_at,
        p.activation_required,
        p.archived_at,
        p.contact_name,
        p.contact_phone,
        p.contact_email,
        p.address,
        p.city,
        (select count(*)::int from sessions s where s.restaurant_id = p.restaurant_id) as session_count,
        (select count(*)::int from orders o join sessions s on s.id = o.session_id where s.restaurant_id = p.restaurant_id) as order_count,
        (select coalesce(sum(o.total), 0)::numeric from orders o join sessions s on s.id = o.session_id where s.restaurant_id = p.restaurant_id) as lifetime_revenue,
        (select max(o.created_at) from orders o join sessions s on s.id = o.session_id where s.restaurant_id = p.restaurant_id) as last_activity,
        (select coalesce(sum(pr.amount), 0)::numeric from payment_records pr where pr.restaurant_id = p.restaurant_id) as payments_total
      from restaurant_plans p
    ) t
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_moderate_restaurant_review(p_admin_key text, p_review_id uuid, p_action text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
 perform _admin_assert(p_admin_key);
 if p_action not in ('approve','reject') then raise exception 'Invalid action'; end if;
 update public.restaurant_reviews set status=case when p_action='approve' then 'approved' else 'rejected' end,reviewed_at=now(),reviewed_by='admin' where id=p_review_id;
 return found;
end $function$;
CREATE OR REPLACE FUNCTION public.admin_permanent_delete_restaurant(p_admin_key text, p_restaurant_id text, p_confirm_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_id text := lower(trim(p_restaurant_id));
begin
  perform _admin_assert(p_admin_key);
  if lower(trim(coalesce(p_confirm_id,''))) <> v_id then raise exception 'CONFIRM_MISMATCH'; end if;
  if not exists(select 1 from restaurant_plans where restaurant_id=v_id) and not exists(select 1 from sessions where restaurant_id=v_id) then
    raise exception 'RESTAURANT_NOT_FOUND';
  end if;
  delete from staff_access where session_id in (select id from sessions where restaurant_id=v_id);
  delete from customer_access where session_id in (select id from sessions where restaurant_id=v_id);
  delete from rider_access where session_id in (select id from sessions where restaurant_id=v_id);
  delete from activation_codes where restaurant_id=v_id;
  delete from payment_records where restaurant_id=v_id;
  delete from sessions where restaurant_id=v_id;
  delete from restaurant_branches where restaurant_id=v_id;
  delete from restaurant_plans where restaurant_id=v_id;
  insert into admin_audit_log(action_type,restaurant_id,result,details) values('permanent_delete_restaurant',v_id,'success','{}'::jsonb);
  return jsonb_build_object('ok',true,'restaurant_id',v_id,'deleted',true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_record_payment(p_admin_key text, p_restaurant_id text, p_amount numeric, p_method text DEFAULT NULL::text, p_reference text DEFAULT NULL::text, p_admin_note text DEFAULT NULL::text, p_days integer DEFAULT 30, p_billing_cycle text DEFAULT 'month'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_id text:=lower(trim(p_restaurant_id)); v_now timestamptz:=now(); v_payment payment_records%rowtype; v_days int:=greatest(coalesce(p_days,30),1); v_cycle text:=coalesce(nullif(trim(p_billing_cycle),''),'month');
begin
  perform _admin_assert(p_admin_key);
  if not exists(select 1 from restaurant_plans where restaurant_id=v_id) then raise exception 'RESTAURANT_NOT_FOUND'; end if;
  if coalesce(p_amount,0)<=0 then raise exception 'INVALID_AMOUNT'; end if;
  if v_cycle='year' then v_days:=greatest(v_days,365); end if;
  insert into payment_records(restaurant_id,amount,currency,method,reference_note,admin_note) values(v_id,p_amount,'PKR',p_method,p_reference,p_admin_note) returning * into v_payment;
  update restaurant_plans set plan_status='active',billing_cycle=v_cycle,
    paid_until=greatest(coalesce(paid_until,v_now),v_now)+make_interval(days=>v_days),
    grace_ends_at=null,sold_out_at=null,updated_at=v_now where restaurant_id=v_id;
  insert into admin_audit_log(action_type,restaurant_id,result,details) values('record_payment',v_id,'success',jsonb_build_object('amount',p_amount,'days',v_days,'cycle',v_cycle));
  return to_jsonb(v_payment);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_reset_pin(p_admin_key text, p_restaurant_id text, p_new_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_id text := lower(trim(p_restaurant_id));
  v_hash text;
  v_count int;
begin
  perform _admin_assert(p_admin_key);

  if length(trim(coalesce(p_new_pin,''))) < 4 or length(trim(p_new_pin)) > 32 then
    raise exception 'INVALID_PIN';
  end if;

  if not exists (select 1 from restaurant_plans where restaurant_id = v_id) then
    raise exception 'RESTAURANT_NOT_FOUND';
  end if;

  v_hash := crypt(trim(p_new_pin), gen_salt('bf',10));

  -- Allow this verified admin-only function to update the protected PIN hash.
  perform set_config('table_order.allow_security_update', 'on', true);
  update sessions set pin_hash = v_hash where restaurant_id = v_id;
  perform set_config('table_order.allow_security_update', 'off', true);

  get diagnostics v_count = row_count;

  if v_count = 0 then
    update restaurant_plans
      set initial_pin_hash = v_hash, activation_required = true, updated_at = now()
      where restaurant_id = v_id;
  else
    update restaurant_plans
      set initial_pin_hash = null, activation_required = false, updated_at = now()
      where restaurant_id = v_id;
  end if;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values ('reset_pin', v_id, 'success', '{}'::jsonb);

  return jsonb_build_object('ok', true, 'restaurant_id', v_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_reset_restaurant_pin(p_admin_key text, p_restaurant_id text, p_new_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_ok boolean;
  v_now timestamptz := now();
begin

  select public.verify_admin_key(trim(coalesce(p_admin_key,'')))
  into v_ok;

  if not coalesce(v_ok,false) then
    raise exception 'Invalid Admin Key';
  end if;

  if length(trim(coalesce(p_new_pin,''))) < 4
     or length(trim(coalesce(p_new_pin,''))) > 32 then
    raise exception 'Invalid PIN';
  end if;

  if not exists (
    select 1
    from public.restaurant_management
    where restaurant_id = trim(p_restaurant_id)
  ) then
    raise exception 'RESTAURANT_NOT_FOUND';
  end if;


  -- Update management copy
  update public.restaurant_management
  set
    encrypted_pin =
      public.private_encrypt_restaurant_pin(trim(p_new_pin)),
    initial_pin_hash =
      crypt(trim(p_new_pin), gen_salt('bf',10)),
    pin_changed_at = v_now,
    updated_at = v_now
  where restaurant_id = trim(p_restaurant_id);


  -- IMPORTANT:
  -- Update the actual active staff login PIN too.
  update public.sessions
  set
    pin_hash = crypt(trim(p_new_pin), gen_salt('bf',10))
  where restaurant_id = trim(p_restaurant_id)
    and is_active = true;


  return jsonb_build_object(
    'ok', true,
    'restaurant_id', trim(p_restaurant_id),
    'pin_changed_at', v_now
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_restore_restaurant(p_admin_key text, p_restaurant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_id text := lower(trim(p_restaurant_id));
begin
  perform _admin_assert(p_admin_key);
  if not exists(select 1 from restaurant_plans where restaurant_id=v_id) then raise exception 'RESTAURANT_NOT_FOUND'; end if;
  update restaurant_plans set archived_at=null, updated_at=now() where restaurant_id=v_id;
  -- Reactivate only the newest inactive session per branch (one active session per branch is enforced by a unique index)
  with cand as (
    select distinct on (coalesce(i.branch_id::text,'')) i.id
    from sessions i
    where i.restaurant_id = v_id
      and i.is_active = false
      and not exists (
        select 1 from sessions a
        where a.restaurant_id = v_id and a.is_active = true
          and coalesce(a.branch_id::text,'') = coalesce(i.branch_id::text,'')
      )
    order by coalesce(i.branch_id::text,''), i.created_at desc
  )
  update sessions set is_active = true where id in (select id from cand);
  insert into admin_audit_log(action_type,restaurant_id,result,details) values('restore_restaurant',v_id,'success','{}'::jsonb);
  return jsonb_build_object('ok',true,'restaurant_id',v_id,'archived',false);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_reveal_restaurant_pin(p_admin_key text, p_restaurant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_ok boolean;
  v_encrypted text;
  v_pin text;
begin

  select public.verify_admin_key(p_admin_key)
    into v_ok;

  if not coalesce(v_ok,false) then
    raise exception 'Invalid Admin Key';
  end if;

  select encrypted_pin
    into v_encrypted
  from public.restaurant_management
  where restaurant_id = p_restaurant_id;

  if v_encrypted is null then
    raise exception 'PIN recovery data not available';
  end if;

  v_pin := public.private_decrypt_restaurant_pin(v_encrypted);

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', p_restaurant_id,
    'pin', v_pin
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_review_branch_request(p_admin_key text, p_request_id uuid, p_action text, p_admin_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  q branch_requests%rowtype;
  b restaurant_branches%rowtype;
begin
  perform _admin_assert(p_admin_key);

  select * into q from branch_requests where id = p_request_id for update;
  if not found then raise exception 'BRANCH_REQUEST_NOT_FOUND'; end if;
  if q.status <> 'pending' then raise exception 'BRANCH_REQUEST_ALREADY_REVIEWED'; end if;

  if lower(trim(p_action)) = 'approve' then
    insert into restaurant_branches (restaurant_id, branch_name, area, address, phone, is_default, is_active)
    values (q.restaurant_id, q.branch_name, q.area, q.address, q.phone, false, true)
    on conflict (restaurant_id, branch_name) do update
      set is_active = true, area = excluded.area, address = excluded.address, phone = excluded.phone
    returning * into b;

    update branch_requests
      set status = 'approved', admin_note = nullif(trim(p_admin_note), ''),
          reviewed_at = now(), created_branch_id = b.id
      where id = q.id;

    return jsonb_build_object('ok', true, 'status', 'approved', 'branch_id', b.id);

  elsif lower(trim(p_action)) = 'reject' then
    update branch_requests
      set status = 'rejected', admin_note = nullif(trim(p_admin_note), ''), reviewed_at = now()
      where id = q.id;

    return jsonb_build_object('ok', true, 'status', 'rejected');
  end if;

  raise exception 'INVALID_BRANCH_ACTION';
end $function$;
CREATE OR REPLACE FUNCTION public.admin_review_payment_request(p_admin_key text, p_request_id uuid, p_action text, p_admin_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_req subscription_payment_requests%rowtype;
  v_now timestamptz := now();
  v_days int;
  v_cycle text;
  v_tier text;
  v_payment payment_records%rowtype;
  v_txn text;
begin
  perform _admin_assert(p_admin_key);
  if p_action not in ('approve', 'reject') then raise exception 'INVALID_ACTION'; end if;

  select * into v_req from subscription_payment_requests where id = p_request_id for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if v_req.status <> 'pending' then raise exception 'REQUEST_ALREADY_REVIEWED'; end if;

  if p_action = 'reject' then
    update subscription_payment_requests
    set status = 'rejected', admin_note = nullif(trim(p_admin_note), ''), reviewed_at = v_now
    where id = p_request_id returning * into v_req;
    insert into admin_audit_log(action_type, restaurant_id, result, details)
    values('subscription_payment_rejected', v_req.restaurant_id, 'success', jsonb_build_object('request_id', p_request_id, 'note', p_admin_note));
    return jsonb_build_object('ok', true, 'status', 'rejected', 'request', to_jsonb(v_req));
  end if;

  if length(trim(coalesce(v_req.transaction_id, ''))) < 4 then raise exception 'INVALID_TRANSACTION_REFERENCE'; end if;
  if v_req.customer_confirmed is not true then raise exception 'PAYMENT_CONFIRMATION_REQUIRED'; end if;

  v_txn := lower(trim(v_req.transaction_id));
  perform pg_advisory_xact_lock(hashtext(v_txn));

  if exists(
    select 1 from payment_records
    where lower(trim(coalesce(reference_note, ''))) = v_txn
  ) or exists(
    select 1 from subscription_payment_requests
    where id <> v_req.id
      and lower(trim(coalesce(transaction_id, ''))) = v_txn
      and status in ('pending', 'approved')
  ) then
    raise exception 'DUPLICATE_TRANSACTION_REFERENCE';
  end if;

  if coalesce(v_req.price_locked, v_req.amount) <= 0 then raise exception 'INVALID_REQUEST_AMOUNT'; end if;
  v_cycle := coalesce(nullif(trim(v_req.billing_cycle), ''), 'month');
  if v_cycle not in ('month', 'six_months', 'year') then raise exception 'INVALID_BILLING_CYCLE'; end if;
  v_days := case when v_cycle = 'year' then 365 when v_cycle = 'six_months' then 180 else 30 end;
  v_tier := case when lower(coalesce(v_req.plan_tier, 'growth')) in ('starter', 'growth', 'pro') then lower(v_req.plan_tier) else 'growth' end;

  insert into payment_records(restaurant_id, amount, currency, method, reference_note, admin_note, payment_date, payment_source, plan_tier)
  values(
    v_req.restaurant_id,
    coalesce(v_req.price_locked, v_req.amount),
    coalesce(v_req.currency_locked, v_req.currency, 'PKR'),
    v_req.method,
    v_req.transaction_id,
    coalesce(nullif(trim(p_admin_note), ''), 'Payment verified by Admin'),
    coalesce(v_req.payment_date, v_now),
    'manual_transfer_verified',
    v_tier
  ) returning * into v_payment;

  update restaurant_plans set
    plan_status = 'active',
    plan_tier = v_tier,
    billing_cycle = v_cycle,
    paid_until = greatest(coalesce(paid_until, v_now), v_now) + make_interval(days => v_days),
    trial_ends_at = null,
    grace_ends_at = null,
    sold_out_at = null,
    updated_at = v_now
  where restaurant_id = v_req.restaurant_id;

  update subscription_payment_requests
  set status = 'approved', admin_note = nullif(trim(p_admin_note), ''), reviewed_at = v_now
  where id = p_request_id returning * into v_req;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('subscription_payment_approved', v_req.restaurant_id, 'success', jsonb_build_object(
    'request_id', p_request_id, 'payment_id', v_payment.id, 'amount', v_payment.amount,
    'days', v_days, 'cycle', v_cycle, 'plan_tier', v_tier, 'transaction_id', v_req.transaction_id
  ));

  return jsonb_build_object('ok', true, 'status', 'approved', 'request', to_jsonb(v_req), 'payment', to_jsonb(v_payment));
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_revoke_code(p_admin_key text, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform _admin_assert(p_admin_key);
  update activation_codes set is_revoked=true where upper(trim(code))=upper(trim(p_code)) and is_used=false;
  return jsonb_build_object('ok',true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_sales_report(p_admin_key text, p_restaurant_ids text[] DEFAULT NULL::text[], p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_from timestamptz := coalesce(p_from, now() - interval '30 days'); v_to timestamptz := coalesce(p_to, now());
begin
  perform _admin_assert(p_admin_key);
  return (
    select coalesce(jsonb_agg(row_to_json(t)::jsonb order by t.revenue desc), '[]'::jsonb) from (
      select s.restaurant_id, max(s.restaurant_name) as restaurant_name,
        count(o.id)::int as order_count, coalesce(sum(o.total),0)::numeric as revenue
      from sessions s
      left join orders o on o.session_id = s.id and o.created_at >= v_from and o.created_at <= v_to
      where (p_restaurant_ids is null or s.restaurant_id = any(p_restaurant_ids))
      group by s.restaurant_id
    ) t
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_update_plan(p_admin_key text, p_restaurant_id text, p_action text, p_days integer DEFAULT 30, p_notes text DEFAULT NULL::text, p_billing_cycle text DEFAULT NULL::text, p_plan_tier text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_id text := lower(trim(p_restaurant_id));
  v_now timestamptz := now();
  v_days int := greatest(coalesce(p_days, 30), 1);
  v_cycle text := coalesce(nullif(trim(p_billing_cycle), ''), 'month');
  v_tier text := lower(nullif(trim(coalesce(p_plan_tier, '')), ''));
  v_row restaurant_plans%rowtype;
begin
  perform _admin_assert(p_admin_key);
  select * into v_row from restaurant_plans where restaurant_id = v_id for update;
  if not found then raise exception 'RESTAURANT_NOT_FOUND'; end if;

  if v_tier is not null and v_tier not in ('starter', 'growth', 'pro') then
    raise exception 'INVALID_PLAN_TIER';
  end if;

  if p_action = 'mark_paid' then
    if v_cycle = 'year' then v_days := greatest(v_days, 365); end if;
    if v_cycle = 'six_months' then v_days := greatest(v_days, 180); end if;
    update restaurant_plans set
      plan_status = 'active',
      plan_tier = coalesce(v_tier, plan_tier, 'growth'),
      billing_cycle = v_cycle,
      paid_until = greatest(coalesce(paid_until, v_now), v_now) + make_interval(days => v_days),
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action = 'extend_trial' then
    update restaurant_plans set
      plan_status = 'trial',
      trial_ends_at = greatest(coalesce(trial_ends_at, v_now), v_now) + make_interval(days => v_days),
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action = 'complimentary' then
    update restaurant_plans set
      plan_status = 'complimentary',
      plan_tier = 'pro',
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action = 'set_tier' then
    if v_tier is null then raise exception 'INVALID_PLAN_TIER'; end if;
    update restaurant_plans set plan_tier = v_tier, updated_at = v_now where restaurant_id = v_id;
  elsif p_action = 'suspend' then
    update restaurant_plans set plan_status = 'suspended', updated_at = v_now where restaurant_id = v_id;
  elsif p_action = 'reactivate' then
    update restaurant_plans set
      plan_status = 'active',
      plan_tier = coalesce(v_tier, plan_tier, 'growth'),
      billing_cycle = coalesce(nullif(v_cycle, ''), 'month'),
      paid_until = v_now + make_interval(days => v_days),
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action in ('expire', 'sold_out') then
    update restaurant_plans set plan_status = 'sold_out', sold_out_at = coalesce(sold_out_at, v_now), updated_at = v_now where restaurant_id = v_id;
  elsif p_action = 'set_notes' then
    update restaurant_plans set notes = p_notes, updated_at = v_now where restaurant_id = v_id;
  else
    raise exception 'INVALID_ACTION';
  end if;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('plan_' || p_action, v_id, 'success', jsonb_build_object('days', v_days, 'cycle', v_cycle, 'tier', v_tier));
  return (select to_jsonb(p) - 'initial_pin_hash' from restaurant_plans p where restaurant_id = v_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_update_settings(p_admin_key text, p_settings jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare k text; v text;
begin
  perform _admin_assert(p_admin_key);
  if p_settings is null or jsonb_typeof(p_settings)<>'object' then raise exception 'INVALID_SETTINGS'; end if;
  for k,v in select key,value from jsonb_each_text(p_settings) loop
    if k='admin_key' then continue; end if;
    insert into app_settings(key,value,updated_at) values(k,v,now()) on conflict(key) do update set value=excluded.value,updated_at=now();
  end loop;
  return (select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) from app_settings where key<>'admin_key');
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_upsert_branch(p_admin_key text, p_restaurant_id text, p_branch_id uuid DEFAULT NULL::uuid, p_branch_name text DEFAULT NULL::text, p_area text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_is_default boolean DEFAULT false, p_is_active boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_id text := lower(trim(p_restaurant_id));
  v_name text := trim(coalesce(p_branch_name,''));
  v_row restaurant_branches%rowtype;
begin
  perform _admin_assert(p_admin_key);
  if not exists(select 1 from restaurant_plans where restaurant_id=v_id) then raise exception 'RESTAURANT_NOT_FOUND'; end if;
  if length(v_name) < 2 or length(v_name) > 80 then raise exception 'INVALID_BRANCH_NAME'; end if;
  if length(coalesce(p_address,'')) > 300 or length(coalesce(p_phone,'')) > 30 or length(coalesce(p_area,'')) > 120 then
    raise exception 'FIELD_TOO_LONG';
  end if;

  if p_is_default then
    update restaurant_branches set is_default=false, updated_at=now()
    where restaurant_id=v_id and (p_branch_id is null or id<>p_branch_id);
  end if;

  begin
    if p_branch_id is null then
      insert into restaurant_branches(restaurant_id, branch_name, area, address, phone, is_default, is_active)
      values (v_id, v_name, nullif(trim(coalesce(p_area,'')),''), nullif(trim(coalesce(p_address,'')),''),
              nullif(trim(coalesce(p_phone,'')),''), coalesce(p_is_default,false), coalesce(p_is_active,true))
      returning * into v_row;
    else
      update restaurant_branches
         set branch_name = v_name,
             area = nullif(trim(coalesce(p_area,'')),''),
             address = nullif(trim(coalesce(p_address,'')),''),
             phone = nullif(trim(coalesce(p_phone,'')),''),
             is_default = coalesce(p_is_default,false),
             is_active = coalesce(p_is_active,true),
             updated_at = now()
       where id = p_branch_id and restaurant_id = v_id
      returning * into v_row;
      if not found then raise exception 'BRANCH_NOT_FOUND'; end if;
    end if;
  exception when unique_violation then
    raise exception 'BRANCH_NAME_EXISTS';
  end;

  insert into admin_audit_log(action_type,restaurant_id,result,details)
  values('upsert_branch', v_id, 'success', jsonb_build_object('branch_id', v_row.id, 'branch_name', v_name));

  return to_jsonb(v_row);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_upsert_payment_account(p_admin_key text, p_id uuid, p_label text, p_bank_name text, p_account_title text, p_account_number text, p_iban text, p_country text, p_is_active boolean, p_sort_order integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  return admin_upsert_payment_account(
    p_admin_key, p_id, p_label, p_bank_name, p_account_title, p_account_number,
    p_iban, p_country, p_is_active, p_sort_order, 'bank', null, null
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_upsert_payment_account(p_admin_key text, p_id uuid DEFAULT NULL::uuid, p_label text DEFAULT NULL::text, p_bank_name text DEFAULT NULL::text, p_account_title text DEFAULT NULL::text, p_account_number text DEFAULT NULL::text, p_iban text DEFAULT NULL::text, p_country text DEFAULT 'PK'::text, p_is_active boolean DEFAULT true, p_sort_order integer DEFAULT 0, p_method_type text DEFAULT 'bank'::text, p_qr_url text DEFAULT NULL::text, p_instructions text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_id uuid;
begin
  perform _admin_assert(p_admin_key);
  if p_id is null then
    insert into payment_accounts(
      label, bank_name, account_title, account_number, iban, country,
      is_active, sort_order, method_type, qr_url, instructions
    ) values (
      coalesce(nullif(trim(p_label), ''), 'Bank Transfer'),
      coalesce(nullif(trim(p_bank_name), ''), ''),
      coalesce(nullif(trim(p_account_title), ''), ''),
      coalesce(nullif(trim(p_account_number), ''), ''),
      nullif(trim(p_iban), ''),
      coalesce(nullif(trim(p_country), ''), 'PK'),
      coalesce(p_is_active, true),
      coalesce(p_sort_order, 0),
      coalesce(nullif(trim(p_method_type), ''), 'bank'),
      nullif(trim(p_qr_url), ''),
      nullif(trim(p_instructions), '')
    ) returning id into v_id;
  else
    update payment_accounts set
      label = coalesce(nullif(trim(p_label), ''), label),
      bank_name = coalesce(nullif(trim(p_bank_name), ''), bank_name),
      account_title = coalesce(nullif(trim(p_account_title), ''), account_title),
      account_number = coalesce(nullif(trim(p_account_number), ''), account_number),
      iban = case when p_iban is null then iban else nullif(trim(p_iban), '') end,
      country = coalesce(nullif(trim(p_country), ''), country),
      is_active = coalesce(p_is_active, is_active),
      sort_order = coalesce(p_sort_order, sort_order),
      method_type = coalesce(nullif(trim(p_method_type), ''), method_type),
      qr_url = case when p_qr_url is null then qr_url else nullif(trim(p_qr_url), '') end,
      instructions = case when p_instructions is null then instructions else nullif(trim(p_instructions), '') end
    where id = p_id
    returning id into v_id;
    if v_id is null then raise exception 'PAYMENT_ACCOUNT_NOT_FOUND'; end if;
  end if;
  return (select to_jsonb(p) from payment_accounts p where id = v_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_upsert_restaurant(p_admin_key text, p_restaurant_name text, p_plan_status text DEFAULT 'trial'::text, p_days integer DEFAULT 30, p_notes text DEFAULT NULL::text, p_billing_cycle text DEFAULT 'month'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_id text := lower(trim(regexp_replace(coalesce(p_restaurant_name,''), '[^a-zA-Z0-9]+', '-', 'g')));
  v_now timestamptz := now(); v_status text := coalesce(nullif(trim(p_plan_status),''), 'trial');
  v_days int := greatest(coalesce(p_days, 30), 1); v_cycle text := coalesce(nullif(trim(p_billing_cycle),''), 'month');
begin
  perform _admin_assert(p_admin_key);
  if length(v_id) < 2 then raise exception 'INVALID_NAME'; end if;
  if v_cycle = 'year' and v_status = 'active' then v_days := greatest(v_days, 365); end if;
  insert into restaurant_plans (restaurant_id, restaurant_name, plan_status, trial_ends_at, paid_until, billing_cycle, activated_at, notes)
  values (v_id, trim(p_restaurant_name), v_status,
    case when v_status = 'trial' then v_now + make_interval(days => v_days) else null end,
    case when v_status = 'active' then v_now + make_interval(days => v_days) else null end,
    v_cycle, v_now, p_notes)
  on conflict (restaurant_id) do update set
    restaurant_name = excluded.restaurant_name, plan_status = excluded.plan_status,
    trial_ends_at = coalesce(excluded.trial_ends_at, restaurant_plans.trial_ends_at),
    paid_until = coalesce(excluded.paid_until, restaurant_plans.paid_until),
    billing_cycle = excluded.billing_cycle, notes = coalesce(excluded.notes, restaurant_plans.notes),
    grace_ends_at = null, sold_out_at = null, suspended_at = null, updated_at = v_now;
  perform _admin_log('RESTAURANT_UPSERT', v_id, 'ok', jsonb_build_object('status', v_status));
  return (select to_jsonb(p) from restaurant_plans p where restaurant_id = v_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_verify_key(p_admin_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v text;
  v_uid uuid := auth.uid();
  v_ip text := public.rate_limit_client_ip();
  v_uid_key text;
  v_ip_key text;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'code', 'AUTHENTICATION_REQUIRED');
  end if;

  v_uid_key := 'admin-login:uid:' || v_uid::text;
  v_ip_key := case when v_ip is null or v_ip = 'unknown'
                   then null
                   else 'admin-login:ip:' || v_ip end;

  if public.rate_limit_blocked(v_uid_key)
     or (v_ip_key is not null and public.rate_limit_blocked(v_ip_key)) then
    return jsonb_build_object('ok', false, 'code', 'ADMIN_RATE_LIMIT');
  end if;

  select value into v from public.app_settings where key = 'admin_key';
  if v is null or length(trim(v)) < 8 then
    return jsonb_build_object('ok', false, 'code', 'ADMIN_NOT_CONFIGURED');
  end if;

  if trim(coalesce(p_admin_key, '')) <> trim(v) then
    perform public.rate_limit_record_failure(v_uid_key, 10, 600, 600);
    if v_ip_key is not null then
      perform public.rate_limit_record_failure(v_ip_key, 10, 600, 600);
    end if;
    return jsonb_build_object('ok', false, 'code', 'ADMIN_UNAUTHORIZED');
  end if;

  delete from public.rate_limit_counters
   where bucket_key = v_uid_key
      or (v_ip_key is not null and bucket_key = v_ip_key);

  return jsonb_build_object('ok', true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.assert_staff_for_session(p_session_id uuid, p_tab_secret text DEFAULT NULL::text)
 RETURNS sessions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session sessions%rowtype;
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  select * into v_session
  from sessions
  where id = p_session_id and is_active = true;

  if not found then
    raise exception 'Session closed';
  end if;

  if not exists (
    select 1
    from staff_access
    where session_id = p_session_id
      and user_id = v_uid
      and (
        p_tab_secret is null
        or btrim(p_tab_secret) = ''
        or tab_secret = btrim(p_tab_secret)
      )
  ) then
    raise exception 'Unauthorized';
  end if;

  return v_session;
end;
$function$;
CREATE OR REPLACE FUNCTION public.assign_order_to_rider(p_order_id uuid, p_rider_id uuid, p_offer_timeout_seconds integer DEFAULT 15)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not is_actor_for_order(p_order_id) then
    raise exception 'NOT_AUTHORIZED';
  end if;
  return assign_order_to_rider_impl(p_order_id, p_rider_id, p_offer_timeout_seconds);
end;
$function$;
CREATE OR REPLACE FUNCTION public.assign_order_to_rider_impl(p_order_id uuid, p_rider_id uuid, p_offer_timeout_seconds integer DEFAULT 15)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare o orders%rowtype; r riders%rowtype; ex timestamptz;
begin
  select * into o from orders where id=p_order_id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  if o.fulfillment is distinct from 'delivery' then raise exception 'NOT_DELIVERY_ORDER'; end if;
  if o.status not in ('pending','cooking') then raise exception 'ORDER_NOT_OPEN'; end if;
  if o.assigned_rider_id is not null and o.assignment_status in ('ASSIGNED','ACCEPTED','PICKING_UP','OUT_FOR_DELIVERY') then return jsonb_build_object('ok',false,'reason','already_assigned','rider_id',o.assigned_rider_id); end if;
  select * into r from riders where id=p_rider_id for update;
  if not found or not r.is_active or r.duty_status<>'AVAILABLE' then raise exception 'RIDER_NOT_AVAILABLE'; end if;
  if not exists(select 1 from sessions s where s.id=o.session_id and s.restaurant_id=r.restaurant_id) then raise exception 'RESTAURANT_MISMATCH'; end if;
  ex:=now()+make_interval(secs=>greatest(5,least(coalesce(p_offer_timeout_seconds,15),120)));
  update orders set assigned_rider_id=r.id,assigned_at=now(),assignment_status='ASSIGNED',offer_expires_at=ex,updated_at=now() where id=o.id;
  update riders set duty_status='ASSIGNED',last_assigned_at=now(),last_seen_at=now(),updated_at=now() where id=r.id;
  insert into rider_assignment_history(order_id,rider_id,restaurant_id,session_id,area_name,status,assigned_at,offer_expires_at) values(o.id,r.id,r.restaurant_id,o.session_id,o.area_name,'ASSIGNED',now(),ex);
  return jsonb_build_object('ok',true,'order_id',o.id,'rider_id',r.id,'offer_expires_at',ex);
end $function$;
CREATE OR REPLACE FUNCTION public.award_loyalty_on_served()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_restaurant_id text;
  v_customer uuid;
begin
  if new.status = 'served' and (old.status is distinct from 'served') then
    select restaurant_id into v_restaurant_id from sessions where id = new.session_id;
    v_customer := new.customer_user_id;
    if v_restaurant_id is not null and v_customer is not null then
      insert into loyalty_order_credits (restaurant_id, customer_user_id, order_id, session_id)
      values (v_restaurant_id, v_customer, new.id, new.session_id)
      on conflict (restaurant_id, order_id) do nothing;
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.brand_delivery_areas(p_restaurant_id text, p_brand_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not exists(select 1 from sessions where restaurant_id=trim(p_restaurant_id) and qr_secret=trim(p_brand_secret)) then raise exception 'INVALID_DELIVERY_QR'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('area_name',x.area_name,'charge',x.charge) order by x.area_name),'[]'::jsonb) from (
    select da.name area_name,min(da.charge) charge from delivery_areas da join sessions s on s.id=da.session_id where s.restaurant_id=trim(p_restaurant_id) and s.is_active=true group by da.name
  ) x);
end $function$;
CREATE OR REPLACE FUNCTION public.brand_delivery_brand(p_restaurant_id text, p_brand_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  s record;
begin
  select restaurant_name, logo_url, theme
    into s
    from sessions
   where restaurant_id = trim(p_restaurant_id)
     and qr_secret = trim(p_brand_secret)
     and is_active = true
   order by created_at desc
   limit 1;

  if not found then
    raise exception 'INVALID_DELIVERY_QR';
  end if;

  return jsonb_build_object(
    'restaurant_name', s.restaurant_name,
    'logo_url', s.logo_url,
    'theme', coalesce(s.theme, '{}'::jsonb)
  );
end $function$;
CREATE OR REPLACE FUNCTION public.brand_delivery_resolve(p_restaurant_id text, p_brand_secret text, p_area_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype; a delivery_areas%rowtype; active_orders int;
begin
  if not exists(select 1 from sessions where restaurant_id=trim(p_restaurant_id) and qr_secret=trim(p_brand_secret)) then raise exception 'INVALID_DELIVERY_QR'; end if;
  select s1.* into s from sessions s1 join delivery_areas da on da.session_id=s1.id where s1.restaurant_id=trim(p_restaurant_id) and s1.is_active=true and lower(trim(da.name))=lower(trim(p_area_name)) order by (select count(*) from orders o where o.session_id=s1.id and o.fulfillment='delivery' and o.status in('pending','cooking')) asc,s1.created_at desc limit 1;
  if not found then return jsonb_build_object('ok',false,'code','AREA_NOT_COVERED'); end if;
  select * into a from delivery_areas where session_id=s.id and lower(trim(name))=lower(trim(p_area_name)) order by charge asc limit 1;
  return jsonb_build_object('ok',true,'restaurant_id',s.restaurant_id,'restaurant_name',s.restaurant_name,'qr_secret',s.qr_secret,'theme',s.theme,'logo_url',s.logo_url,'delivery_charge',a.charge,'area_name',a.name,'branch_id',s.branch_id,'branch_name',coalesce((select branch_name from restaurant_branches where id=s.branch_id),'Main Branch'));
end $function$;
CREATE OR REPLACE FUNCTION public.calculate_net_profit(p_menu_item_id uuid, p_selling_price numeric DEFAULT NULL::numeric)
 RETURNS TABLE(cogs numeric, overhead_share numeric, selling_price numeric, net_profit numeric, margin_percent numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_session uuid;
begin
  select session_id into v_session from menu_items where id = p_menu_item_id;
  if v_session is null or not is_staff_user_for_session(v_session) then
    raise exception 'NOT_AUTHORIZED';
  end if;
  return query select * from calculate_net_profit_impl(p_menu_item_id, p_selling_price);
end;
$function$;
CREATE OR REPLACE FUNCTION public.calculate_net_profit_impl(p_menu_item_id uuid, p_selling_price numeric DEFAULT NULL::numeric)
 RETURNS TABLE(cogs numeric, overhead_share numeric, selling_price numeric, net_profit numeric, margin_percent numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_price numeric;
  v_cogs numeric;
  v_oh numeric;
  v_session uuid;
begin
  select mi.price, mi.session_id
  into v_price, v_session
  from menu_items mi
  where mi.id = p_menu_item_id;

  if v_price is null then
    return;
  end if;

  if p_selling_price is not null then
    v_price := p_selling_price;
  end if;

  v_cogs := calculate_recipe_cogs(p_menu_item_id);
  v_oh := calculate_overhead_per_plate(v_session);

  return query
  select
    v_cogs,
    v_oh,
    v_price,
    round(v_price - v_cogs - v_oh, 2),
    case when v_price > 0
      then round(((v_price - v_cogs - v_oh) / v_price) * 100, 1)
      else 0
    end;
end;
$function$;
CREATE OR REPLACE FUNCTION public.calculate_overhead_per_plate(p_session_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not is_staff_user_for_session(p_session_id) then
    raise exception 'NOT_AUTHORIZED';
  end if;
  return calculate_overhead_per_plate_impl(p_session_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.calculate_overhead_per_plate_impl(p_session_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_total numeric := 0;
  v_row record;
begin
  for v_row in
    select monthly_amount, allocation_method, expected_monthly_plates
    from overheads
    where session_id = p_session_id and is_active = true
  loop
    if v_row.allocation_method = 'per_plate' and v_row.expected_monthly_plates > 0 then
      v_total := v_total + (v_row.monthly_amount / v_row.expected_monthly_plates);
    end if;
    -- percentage_of_sales is handled at report time, not per-plate fixed
  end loop;

  return round(v_total, 2);
end;
$function$;
CREATE OR REPLACE FUNCTION public.calculate_recipe_cogs(p_menu_item_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_session uuid;
begin
  select session_id into v_session from menu_items where id = p_menu_item_id;
  if v_session is null or not is_staff_user_for_session(v_session) then
    raise exception 'NOT_AUTHORIZED';
  end if;
  return calculate_recipe_cogs_impl(p_menu_item_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.calculate_recipe_cogs_impl(p_menu_item_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_cogs numeric := 0;
begin
  select coalesce(sum(r.quantity * rm.avg_cost_per_unit), 0)
  into v_cogs
  from recipes r
  join raw_materials rm on rm.id = r.raw_material_id
  where r.menu_item_id = p_menu_item_id
    and rm.is_active = true;

  return round(v_cogs, 2);
end;
$function$;
CREATE OR REPLACE FUNCTION public.check_alert_rate_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform private.enforce_table_rate_limit(new.session_id, new.table_id, 'alert', 5, 60);
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.check_order_rate_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  perform private.enforce_table_rate_limit(new.session_id, new.table_id, 'order', 3, 60);
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.consume_activation_code(p_code text, p_restaurant_id text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
                                                                                                                                    declare
                                                                                                                                      v_found boolean;
                                                                                                                                      begin
                                                                                                                                        select true into v_found
                                                                                                                                          from public.activation_codes
                                                                                                                                            where code = p_code and is_used = false
                                                                                                                                              limit 1;

                                                                                                                                                if v_found is null then
                                                                                                                                                    return false;
                                                                                                                                                      end if;

                                                                                                                                                        update public.activation_codes
                                                                                                                                                          set is_used = true, used_by = p_restaurant_id, used_at = now()
                                                                                                                                                            where code = p_code and is_used = false;

                                                                                                                                                              return true;
                                                                                                                                                              end;
                                                                                                                                                              $function$;
CREATE OR REPLACE FUNCTION public.customer_begin_online_payment(p_session_id uuid, p_table_id text, p_order_id uuid, p_method_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  m restaurant_payment_methods%rowtype;
  op order_payments%rowtype;
begin
  s := _payment_assert_customer(p_session_id,p_table_id);
  o := _payment_load_customer_order(p_session_id,p_order_id);
  -- Serialize payment actions with staff order-state changes.
  select ord.* into o from public.orders as ord where ord.id=o.id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;

  if o.status='cancelled' or (o.fulfillment='delivery' and o.status='served') then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into m from restaurant_payment_methods
  where id=p_method_id and restaurant_id=s.restaurant_id and is_enabled;
  if not found then raise exception 'PAYMENT_METHOD_UNAVAILABLE'; end if;

  select * into op from order_payments where order_id=o.id for update;
  if found then
    if op.status='VERIFIED' then raise exception 'PAYMENT_ALREADY_VERIFIED'; end if;
    if op.status='PAYMENT_CLAIMED' then
      return jsonb_build_object('ok',true,'status',op.status);
    end if;
    update order_payments set
      payment_method_id=m.id,method_code=m.method_code,method_name=m.display_name,
      amount=o.total,status='PAYMENT_PENDING',rejected_at=null,rejection_reason=null,updated_at=now()
    where id=op.id;
  else
    insert into order_payments(
      order_id,session_id,restaurant_id,payment_method_id,method_code,method_name,amount,status
    ) values (
      o.id,s.id,s.restaurant_id,m.id,m.method_code,m.display_name,o.total,'PAYMENT_PENDING'
    );
  end if;

  perform _payment_audit(
    o.id,s.restaurant_id,'PAYMENT_METHOD_SELECTED',op.status,'PAYMENT_PENDING',
    'customer',auth.uid(),o.total,m.method_code,null
  );
  return jsonb_build_object('ok',true,'status','PAYMENT_PENDING');
end
$function$;
CREATE OR REPLACE FUNCTION public.customer_bind_order_token(p_session_id uuid, p_table_id text, p_order_id uuid, p_customer_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_tok text := trim(coalesce(p_customer_token, ''));
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(v_tok) < 16 or length(v_tok) > 128 then raise exception 'INVALID_TOKEN'; end if;

  update orders
  set customer_token = v_tok
  where id = p_order_id
    and session_id = p_session_id
    and table_id = trim(p_table_id)
    and customer_user_id = v_uid
    and (customer_token is null or customer_token = v_tok);

  return jsonb_build_object('ok', found);
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_bootstrap(p_restaurant_id text, p_qr_secret text, p_table_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_session sessions%rowtype;
  v_table text := trim(p_table_id);
  v_plan jsonb;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(v_table)<1 or length(v_table)>80 then raise exception 'Invalid table'; end if;
  select * into v_session
  from sessions
  where restaurant_id=trim(p_restaurant_id)
    and qr_secret=trim(p_qr_secret)
    and is_active=true
  limit 1;
  if not found then raise exception 'INVALID_QR'; end if;

  v_plan := ensure_restaurant_plan_access(v_session.restaurant_id,v_session.restaurant_name);

  insert into customer_access(session_id,user_id,table_id,last_seen_at)
  values(v_session.id,v_uid,v_table,now())
  on conflict(session_id,user_id,table_id) do update set last_seen_at=now();

  return jsonb_build_object(
    'id',v_session.id,
    'restaurant_name',v_session.restaurant_name,
    'logo_url',v_session.logo_url,
    'theme',v_session.theme,
    'tax_percent',v_session.tax_percent,
    'tax_label',v_session.tax_label,
    'is_active',v_session.is_active,
    'plan',v_plan
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_create_alert(p_restaurant_id text, p_qr_secret text, p_table_id text, p_type text)
 RETURNS alerts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session_id uuid;
  v_alert public.alerts%rowtype;
begin
  select s.id into v_session_id
    from public.sessions s
   where s.restaurant_id = p_restaurant_id
     and s.qr_secret = p_qr_secret
     and s.is_active = true
   limit 1;

  if v_session_id is null then
    raise exception 'This QR session is no longer active.' using errcode = 'P0001';
  end if;

  if p_type not in ('water', 'waiter', 'bill') then
    raise exception 'Invalid alert type.' using errcode = '22023';
  end if;

  perform private.enforce_table_rate_limit(v_session_id, p_table_id, 'alert', 5, 60);

  insert into public.alerts(session_id, table_id, type)
  values (v_session_id, p_table_id, p_type)
  returning * into v_alert;

  return v_alert;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_get_delivery_areas(p_restaurant_id text, p_qr_secret text)
 RETURNS TABLE(id uuid, name text, charge numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session_id uuid;
begin
  select s.id into v_session_id
    from public.sessions s
   where s.restaurant_id = p_restaurant_id
     and s.qr_secret = p_qr_secret
     and s.is_active = true
   limit 1;

  if v_session_id is null then
    return;
  end if;

  return query
  select d.id, d.name, d.charge
    from public.delivery_areas d
   where d.session_id = v_session_id
   order by d.name;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_get_delivery_pin(p_session_id uuid, p_table_id text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o orders%rowtype;
begin
  perform _payment_assert_customer(p_session_id,p_table_id);
  o := _payment_load_customer_order(p_session_id,p_order_id);
  if o.fulfillment is distinct from 'delivery' then raise exception 'NOT_DELIVERY_ORDER'; end if;
  return jsonb_build_object('ok',true,'order_id',o.id) || _pin_view(o.id);
end $function$;
CREATE OR REPLACE FUNCTION public.customer_get_menu(p_restaurant_id text, p_qr_secret text)
 RETURNS TABLE(id uuid, category text, name text, price numeric, photo_url text, badge text, is_available boolean, sort_order integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session_id uuid;
begin
  select s.id into v_session_id
    from public.sessions s
   where s.restaurant_id = p_restaurant_id
     and s.qr_secret = p_qr_secret
     and s.is_active = true
   limit 1;

  if v_session_id is null then
    return;
  end if;

  return query
  select m.id, m.category, m.name, m.price, m.photo_url, m.badge,
         m.is_available, m.sort_order
    from public.menu_items m
   where m.session_id = v_session_id
   order by m.sort_order, m.name;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_get_order_bill_status(p_session_id uuid, p_table_id text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  a alerts%rowtype;
  v_requested boolean := false;
begin
  s := _payment_assert_customer(p_session_id, p_table_id);
  o := _payment_load_customer_order(p_session_id, p_order_id);
  if o.session_id <> s.id or o.table_id <> trim(p_table_id) then raise exception 'ORDER_NOT_FOUND'; end if;

  select * into a from alerts
  where order_id = o.id and type = 'bill' and resolved = false
  order by created_at desc limit 1;
  v_requested := found;
  return jsonb_build_object('ok', true, 'requested', v_requested,
    'created_at', case when v_requested then a.created_at else null end);
end
$function$;
CREATE OR REPLACE FUNCTION public.customer_get_orders(p_restaurant_id text, p_qr_secret text, p_table_id text)
 RETURNS SETOF orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session_id uuid;
begin
  select s.id into v_session_id
    from public.sessions s
   where s.restaurant_id = p_restaurant_id
     and s.qr_secret = p_qr_secret
     and s.is_active = true
   limit 1;

  if v_session_id is null then
    return;
  end if;

  return query
  select o.*
    from public.orders o
   where o.session_id = v_session_id
     and o.table_id = p_table_id
   order by o.created_at desc
   limit 20;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_get_payment_status(p_session_id uuid, p_table_id text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o orders%rowtype; op order_payments%rowtype;
begin
  perform _payment_assert_customer(p_session_id,p_table_id);
  o := _payment_load_customer_order(p_session_id,p_order_id);
  select * into op from order_payments where order_id=o.id;
  if not found then return jsonb_build_object('ok',true,'status','NONE'); end if;
  return jsonb_build_object('ok',true,'status',op.status,'payment_method_id',op.payment_method_id,'method_name',op.method_name,'amount',op.amount,
    'rejection_reason',op.rejection_reason,'verified_at',op.verified_at,'claim_count',op.claim_count,
    'has_delivery_pin',exists(select 1 from order_delivery_pins p where p.order_id=o.id and p.used_at is null and p.invalidated_at is null and p.expires_at>now()));
end $function$;
CREATE OR REPLACE FUNCTION public.customer_list_payment_methods(p_session_id uuid, p_table_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s sessions%rowtype; result jsonb;
begin
  s := _payment_assert_customer(p_session_id,p_table_id);
  select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'method_code',m.method_code,'display_name',m.display_name,
    'account_title',m.account_title,'account_number',m.account_number,'qr_url',m.qr_url,'instructions',m.instructions)
    order by m.sort_order,m.created_at),'[]'::jsonb)
    into result from restaurant_payment_methods m where m.restaurant_id=s.restaurant_id and m.is_enabled;
  return result;
end $function$;
CREATE OR REPLACE FUNCTION public.customer_lookup_orders(p_session_id uuid, p_table_id text, p_order_ids uuid[], p_customer_token text)
 RETURNS SETOF orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_tok text := trim(coalesce(p_customer_token, ''));
begin
  if v_uid is null then return; end if;
  if length(v_tok) < 16 then return; end if;
  if not exists (
    select 1 from customer_access
    where session_id = p_session_id
      and table_id = trim(p_table_id)
      and user_id = v_uid
  ) then
    return;
  end if;

  return query
  select *
  from orders o
  where o.session_id = p_session_id
    and o.table_id = trim(p_table_id)
    and o.id = any(coalesce(p_order_ids, array[]::uuid[]))
    and (o.customer_user_id = v_uid or o.customer_token = v_tok)
    and o.status not in ('served', 'cancelled')
  order by o.created_at desc
  limit 10;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_loyalty_status(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_session sessions%rowtype;
  v_loyalty jsonb;
  v_enabled boolean := false;
  v_threshold int := 10;
  v_type text := 'free_item';
  v_value numeric := 0;
  v_item text := '1 free item';
  v_completed int := 0;
  v_stamps int := 0;
  v_rewards int := 0;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  select * into v_session from sessions where id = p_session_id and is_active = true;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;
  if not exists (
    select 1 from customer_access
    where session_id = p_session_id and user_id = v_uid
  ) then raise exception 'NOT_AUTHORIZED'; end if;

  v_loyalty := coalesce(v_session.theme->'loyalty', '{}'::jsonb);
  v_enabled := coalesce((v_loyalty->>'enabled')::boolean, false);
  v_threshold := greatest(1, least(coalesce((v_loyalty->>'ordersPerReward')::int, 10), 50));
  v_type := case when v_loyalty->>'rewardType' in ('free_item','percentage_discount','fixed_discount')
    then v_loyalty->>'rewardType' else 'free_item' end;
  v_value := greatest(0, coalesce((v_loyalty->>'rewardValue')::numeric, 0));
  v_item := coalesce(nullif(trim(v_loyalty->>'rewardItemName'), ''), '1 free item');

  -- Parent-restaurant loyalty (all branches of same restaurant_id)
  select count(*)::int into v_completed
  from loyalty_order_credits
  where restaurant_id = v_session.restaurant_id
    and customer_user_id = v_uid;

  -- Fallback for rows awarded before credits table existed
  if v_completed = 0 then
    select count(*)::int into v_completed
    from orders o
    join sessions s on s.id = o.session_id
    where s.restaurant_id = v_session.restaurant_id
      and o.customer_user_id = v_uid
      and o.status = 'served';
  end if;

  v_stamps := case when v_threshold > 0 then mod(v_completed, v_threshold) else 0 end;
  v_rewards := case when v_threshold > 0 then floor(v_completed::numeric / v_threshold)::int else 0 end;

  return jsonb_build_object(
    'enabled', v_enabled,
    'ordersPerReward', v_threshold,
    'rewardType', v_type,
    'rewardValue', v_value,
    'rewardItemName', v_item,
    'completedOrders', v_completed,
    'stamps', v_stamps,
    'rewardsEarned', v_rewards,
    'ordersUntilReward', case
      when v_threshold <= 0 then 0
      when v_completed > 0 and v_stamps = 0 then 0
      else v_threshold - v_stamps
    end,
    'rewardReady', v_completed > 0 and v_threshold > 0 and v_stamps = 0,
    'restaurantName', v_session.restaurant_name,
    'logoUrl', v_session.logo_url,
    'theme', v_session.theme
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_mark_served(p_order_id uuid)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_row public.orders%rowtype;
begin
  update public.orders
     set status = 'served'
   where id = p_order_id
     and customer_user_id = auth.uid()
     and status in ('pending', 'cooking')
     and coalesce(fulfillment, '') <> 'delivery'
  returning * into v_row;

  if not found then
    raise exception 'Order cannot be completed through customer flow';
  end if;

  return v_row;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_order_rider_public(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare o orders%rowtype; r riders%rowtype; uid uuid:=auth.uid();
begin
  select * into o from orders where id=p_order_id and customer_user_id=uid;
  if not found or o.assigned_rider_id is null then return null; end if;
  select * into r from riders where id=o.assigned_rider_id and is_active=true;
  if not found then return null; end if;
  return jsonb_build_object('name',r.full_name,'phone',r.phone,'whatsapp',r.whatsapp,'photo_url',r.photo_url,'bike_number',r.bike_number,'avg_rating',rider_avg_rating(r.rating_sum,r.rating_count),'rating_count',r.rating_count,'lat',o.rider_lat,'lng',o.rider_lng);
end $function$;
CREATE OR REPLACE FUNCTION public.customer_place_order(p_restaurant_id text, p_qr_secret text, p_table_id text, p_items jsonb, p_note text DEFAULT ''::text, p_fulfillment text DEFAULT NULL::text, p_customer_name text DEFAULT NULL::text, p_customer_phone text DEFAULT NULL::text, p_customer_address text DEFAULT NULL::text, p_area_name text DEFAULT NULL::text)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session public.sessions%rowtype;
  v_order public.orders%rowtype;
  v_item jsonb;
  v_item_id uuid;
  v_menu public.menu_items%rowtype;
  v_items jsonb := '[]'::jsonb;
  v_qty integer;
  v_subtotal numeric(10,2) := 0;
  v_tax numeric(10,2) := 0;
  v_delivery numeric(10,2) := 0;
  v_total numeric(10,2) := 0;
  v_area_charge numeric(10,2);
  v_count integer := 0;
begin
  select * into v_session
    from public.sessions s
   where s.restaurant_id = p_restaurant_id
     and s.qr_secret = p_qr_secret
     and s.is_active = true
   limit 1;

  if v_session.id is null then
    raise exception 'This QR session is no longer active.' using errcode = 'P0001';
  end if;

  if nullif(trim(p_table_id), '') is null then
    raise exception 'Invalid table.' using errcode = '22023';
  end if;

  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 then
    raise exception 'Your cart is empty.' using errcode = '22023';
  end if;

  if jsonb_array_length(p_items) > 30 then
    raise exception 'Too many different items in one order.' using errcode = '22023';
  end if;

  -- The trigger also enforces this. This early check gives the customer a
  -- clean error before any pricing work is performed.
  perform private.enforce_table_rate_limit(v_session.id, p_table_id, 'order', 3, 60);

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_count := v_count + 1;

    if not (v_item ? 'id') or (v_item->>'id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
      raise exception 'Invalid menu item.' using errcode = '22023';
    end if;

    v_item_id := (v_item->>'id')::uuid;
    if coalesce(v_item->>'qty', '') !~ '^[0-9]+$' then
      raise exception 'Invalid item quantity.' using errcode = '22023';
    end if;
    v_qty := greatest(0, least((v_item->>'qty')::integer, 50));

    if v_qty < 1 then
      raise exception 'Invalid item quantity.' using errcode = '22023';
    end if;

    select * into v_menu
      from public.menu_items m
     where m.id = v_item_id
       and m.session_id = v_session.id
       and m.is_available = true;

    if v_menu.id is null then
      raise exception 'One of the selected items is no longer available.' using errcode = 'P0001';
    end if;

    v_subtotal := v_subtotal + (v_menu.price * v_qty);
    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'id', v_menu.id,
      'name', v_menu.name,
      'price', v_menu.price,
      'qty', v_qty
    ));
  end loop;

  if v_count = 0 then
    raise exception 'Your cart is empty.' using errcode = '22023';
  end if;

  if p_fulfillment not in ('delivery', 'takeaway') and p_fulfillment is not null then
    raise exception 'Invalid fulfillment type.' using errcode = '22023';
  end if;

  if p_fulfillment = 'delivery' then
    if nullif(trim(p_area_name), '') is null
       or nullif(trim(p_customer_name), '') is null
       or nullif(trim(p_customer_phone), '') is null
       or nullif(trim(p_customer_address), '') is null then
      raise exception 'Delivery name, phone, area and address are required.' using errcode = '22023';
    end if;

    select d.charge into v_area_charge
      from public.delivery_areas d
     where d.session_id = v_session.id
       and lower(trim(d.name)) = lower(trim(p_area_name))
     limit 1;

    if v_area_charge is null then
      raise exception 'Selected delivery area is not available.' using errcode = 'P0001';
    end if;
    v_delivery := v_area_charge;
  elsif p_fulfillment = 'takeaway' then
    v_delivery := 0;
  end if;

  v_tax := round((v_subtotal * coalesce(v_session.tax_percent, 0)) / 100, 2);
  v_total := v_subtotal + v_tax + v_delivery;

  insert into public.orders (
    session_id, table_id, items, note, total, delivery_charge, status,
    fulfillment, customer_name, customer_phone, customer_address, area_name
  ) values (
    v_session.id,
    p_table_id,
    v_items,
    left(coalesce(p_note, ''), 2000),
    v_total,
    v_delivery,
    'pending',
    p_fulfillment,
    nullif(left(trim(coalesce(p_customer_name, '')), 120), ''),
    nullif(left(trim(coalesce(p_customer_phone, '')), 40), ''),
    nullif(left(trim(coalesce(p_customer_address, '')), 500), ''),
    nullif(left(trim(coalesce(p_area_name, '')), 120), '')
  ) returning * into v_order;

  return v_order;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_raise_alert(p_session_id uuid, p_table_id text, p_type text)
 RETURNS alerts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_uid uuid:=auth.uid(); v_row alerts%rowtype; v_count int;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;
  if p_type not in ('water','waiter','bill') then raise exception 'Invalid alert'; end if;
  if not is_customer_for_table(p_session_id, p_table_id) then raise exception 'Not authorized'; end if;
  select count(*) into v_count from alerts where session_id=p_session_id and table_id=trim(p_table_id) and created_at>now()-interval '60 seconds';
  if v_count >= 5 then raise exception 'RATE_LIMIT'; end if;
  insert into alerts(session_id,table_id,type) values(p_session_id,trim(p_table_id),p_type) returning * into v_row;
  return v_row;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_rate_order(p_order_id uuid, p_rating integer)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_row orders%rowtype;
begin
  if p_rating < 1 or p_rating > 5 then raise exception 'Invalid rating'; end if;
  update orders set rating=p_rating where id=p_order_id and customer_user_id=auth.uid() and status='served' returning * into v_row;
  if not found then raise exception 'Order not found'; end if;
  return v_row;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_rate_order(p_restaurant_id text, p_qr_secret text, p_table_id text, p_order_id uuid, p_rating integer)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session_id uuid;
begin
  select s.id into v_session_id
    from public.sessions s
   where s.restaurant_id = p_restaurant_id
     and s.qr_secret = p_qr_secret
     and s.is_active = true
   limit 1;

  if v_session_id is null or p_rating not between 1 and 5 then
    return false;
  end if;

  update public.orders
     set rating = p_rating,
         updated_at = now()
   where id = p_order_id
     and session_id = v_session_id
     and table_id = p_table_id
     and status = 'served';

  return found;
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_rate_rider(p_order_id uuid, p_stars integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_order orders%rowtype;
  v_uid uuid := auth.uid();
  v_stars int := greatest(1, least(5, coalesce(p_stars, 0)));
  v_inserted int := 0;
  v_restaurant_id text;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if v_stars < 1 then raise exception 'Invalid rating'; end if;

  select * into v_order from orders where id = p_order_id;
  if not found then raise exception 'Order not found'; end if;
  if v_order.customer_user_id is distinct from v_uid then raise exception 'Not your order'; end if;
  if v_order.assigned_rider_id is null then raise exception 'No rider assigned'; end if;
  if v_order.status is distinct from 'served' then raise exception 'Rate after delivery'; end if;

  select restaurant_id into v_restaurant_id from sessions where id = v_order.session_id;

  insert into rider_ratings (order_id, rider_id, restaurant_id, customer_user_id, stars)
  values (p_order_id, v_order.assigned_rider_id, v_restaurant_id, v_uid, v_stars)
  on conflict (order_id) do nothing;

  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    return jsonb_build_object('ok', false, 'reason', 'already_rated');
  end if;

  update riders set
    rating_sum = rating_sum + v_stars,
    rating_count = rating_count + 1,
    updated_at = now()
  where id = v_order.assigned_rider_id;

  update orders set rating = v_stars, updated_at = now() where id = p_order_id;

  return jsonb_build_object('ok', true, 'stars', v_stars);
end;
$function$;
CREATE OR REPLACE FUNCTION public.customer_request_order_bill(p_session_id uuid, p_table_id text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  a alerts%rowtype;
  v_count integer;
begin
  s := _payment_assert_customer(p_session_id, p_table_id);
  o := _payment_load_customer_order(p_session_id, p_order_id);
  if o.session_id <> s.id or o.table_id <> trim(p_table_id) then raise exception 'ORDER_NOT_FOUND'; end if;
  if coalesce(o.fulfillment, 'dine_in') <> 'dine_in'
     or lower(o.table_id) like 'takeaway%' or lower(o.table_id) like 'delivery%' then
    raise exception 'BILL_REQUEST_DINE_IN_ONLY';
  end if;
  if o.status <> 'served' then raise exception 'ORDER_NOT_SERVED'; end if;
  if o.paid_at is not null then raise exception 'ORDER_ALREADY_PAID'; end if;

  select * into a from alerts
  where order_id = o.id and type = 'bill' and resolved = false
  order by created_at desc limit 1 for update;
  if found then return jsonb_build_object('ok', true, 'requested', true, 'created_at', a.created_at); end if;

  select count(*) into v_count from alerts
  where session_id = s.id and table_id = trim(p_table_id)
    and created_at > now() - interval '60 seconds';
  if v_count >= 5 then raise exception 'RATE_LIMIT'; end if;

  insert into alerts(session_id, table_id, type, order_id)
  values (s.id, trim(p_table_id), 'bill', o.id) returning * into a;
  return jsonb_build_object('ok', true, 'requested', true, 'created_at', a.created_at);
end
$function$;
CREATE OR REPLACE FUNCTION public.customer_submit_payment_claim(p_session_id uuid, p_table_id text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
begin
  s := _payment_assert_customer(p_session_id,p_table_id);
  o := _payment_load_customer_order(p_session_id,p_order_id);
  -- Serialize payment actions with staff order-state changes.
  select ord.* into o from public.orders as ord where ord.id=o.id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;

  if o.status='cancelled' or (o.fulfillment='delivery' and o.status='served') then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into op from order_payments where order_id=o.id for update;
  if not found then raise exception 'PAYMENT_NOT_STARTED'; end if;
  if op.status='VERIFIED' then raise exception 'PAYMENT_ALREADY_VERIFIED'; end if;
  if op.status='PAYMENT_CLAIMED' then
    return jsonb_build_object('ok',true,'status',op.status);
  end if;
  if op.claimed_at is not null and op.claimed_at > now()-interval '20 seconds' then
    raise exception 'CLAIM_TOO_FREQUENT';
  end if;
  if op.claim_count >= 10 then raise exception 'CLAIM_LIMIT_REACHED'; end if;

  update order_payments set
    status='PAYMENT_CLAIMED',claimed_at=now(),claim_count=claim_count+1,
    rejection_reason=null,updated_at=now()
  where id=op.id;

  perform _payment_audit(
    o.id,s.restaurant_id,'PAYMENT_CLAIMED',op.status,'PAYMENT_CLAIMED',
    'customer',auth.uid(),op.amount,op.method_code,null
  );
  return jsonb_build_object('ok',true,'status','PAYMENT_CLAIMED');
end
$function$;
CREATE OR REPLACE FUNCTION public.customer_submit_restaurant_review(p_restaurant_id text, p_qr_secret text, p_table_id text, p_order_id uuid, p_stars integer, p_review_text text DEFAULT ''::text, p_display_name text DEFAULT 'Customer'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_session_id uuid;
  v_review_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_stars IS NULL OR p_stars NOT BETWEEN 1 AND 5 THEN
    RAISE EXCEPTION 'Invalid rating';
  END IF;

  IF length(coalesce(p_review_text, '')) > 500 THEN
    RAISE EXCEPTION 'Review is too long';
  END IF;

  SELECT s.id
    INTO v_session_id
  FROM public.sessions s
  WHERE s.restaurant_id = trim(p_restaurant_id)
    AND s.qr_secret = trim(p_qr_secret)
    AND s.is_active = true
  LIMIT 1;

  IF v_session_id IS NULL THEN
    RAISE EXCEPTION 'Invalid customer session';
  END IF;

  -- Require proof that this authenticated customer owns the exact served order.
  IF NOT EXISTS (
    SELECT 1
    FROM public.customer_access ca
    JOIN public.orders o
      ON o.session_id = ca.session_id
     AND o.table_id = ca.table_id
    WHERE ca.session_id = v_session_id
      AND ca.table_id = trim(p_table_id)
      AND ca.user_id = v_uid
      AND o.id = p_order_id
      AND o.customer_user_id = v_uid
      AND o.status = 'served'
  ) THEN
    RAISE EXCEPTION 'Only your own completed order can be reviewed';
  END IF;

  INSERT INTO public.restaurant_reviews(
    restaurant_id, order_id, customer_user_id,
    display_name, stars, review_text
  )
  VALUES (
    trim(p_restaurant_id),
    p_order_id,
    v_uid,
    left(coalesce(nullif(trim(p_display_name), ''), 'Customer'), 60),
    p_stars,
    trim(coalesce(p_review_text, ''))
  )
  RETURNING id INTO v_review_id;

  RETURN v_review_id;
EXCEPTION
  WHEN unique_violation THEN
    RAISE EXCEPTION 'This order has already been reviewed';
END;
$function$;
CREATE OR REPLACE FUNCTION public.deduct_stock_for_order(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if pg_trigger_depth() = 0 then
    raise exception 'NOT_AUTHORIZED';
  end if;
  return deduct_stock_for_order_impl(p_order_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.deduct_stock_for_order_impl(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_order orders%rowtype;
  v_item jsonb;
  v_menu_item_id uuid;
  v_qty int;
  v_recipe record;
  v_deduct numeric;
  v_results jsonb := '[]'::jsonb;
  v_already boolean;
begin
  select * into v_order from orders where id = p_order_id;
  if not found then
    raise exception 'Order not found';
  end if;

  -- Prevent double deduction
  select exists (
    select 1 from inventory_log
    where reference_id = p_order_id and type = 'usage'
  ) into v_already;

  if v_already then
    return jsonb_build_object('ok', true, 'message', 'Already deducted', 'items', '[]'::jsonb);
  end if;

  for v_item in select * from jsonb_array_elements(v_order.items)
  loop
    -- items jsonb shape: { id, name, qty, price, ... }
    begin
      v_menu_item_id := (v_item->>'id')::uuid;
    exception when others then
      continue;  -- skip non-uuid or missing id
    end;

    v_qty := coalesce((v_item->>'qty')::int, 1);
    if v_qty <= 0 then continue; end if;

    for v_recipe in
      select r.quantity, r.raw_material_id, rm.name, rm.current_stock, rm.avg_cost_per_unit
      from recipes r
      join raw_materials rm on rm.id = r.raw_material_id
      where r.menu_item_id = v_menu_item_id
        and rm.session_id = v_order.session_id
        and rm.is_active = true
    loop
      v_deduct := v_recipe.quantity * v_qty;

      update raw_materials
      set current_stock = current_stock - v_deduct,
          updated_at = now()
      where id = v_recipe.raw_material_id;

      insert into inventory_log (
        session_id, raw_material_id, type, quantity, unit_cost, reference_id, notes
      ) values (
        v_order.session_id,
        v_recipe.raw_material_id,
        'usage',
        -v_deduct,
        v_recipe.avg_cost_per_unit,
        p_order_id,
        format('Order usage: %s x %s', v_qty, coalesce(v_item->>'name', 'item'))
      );

      v_results := v_results || jsonb_build_object(
        'material', v_recipe.name,
        'deducted', v_deduct,
        'remaining', v_recipe.current_stock - v_deduct
      );
    end loop;
  end loop;

  return jsonb_build_object('ok', true, 'items', v_results);
end;
$function$;
CREATE OR REPLACE FUNCTION public.detect_waste(p_session_id uuid, p_from timestamp with time zone DEFAULT (CURRENT_DATE - '1 day'::interval), p_to timestamp with time zone DEFAULT now())
 RETURNS TABLE(raw_material_id uuid, material_name text, unit text, theoretical_usage numeric, actual_usage numeric, difference numeric, difference_value numeric, status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not is_staff_for_session(p_session_id) then
    raise exception 'Not authorized';
  end if;

  return query
  with sales_items as (
    -- Expand all sold items in date range
    select
      (elem->>'id')::uuid as menu_item_id,
      coalesce((elem->>'qty')::int, 1) as qty
    from orders o,
         lateral jsonb_array_elements(o.items) elem
    where o.session_id = p_session_id
      and o.status in ('served', 'completed')
      and o.created_at >= p_from
      and o.created_at < p_to
      and (elem->>'id') is not null
  ),
  theoretical as (
    select
      r.raw_material_id,
      sum(r.quantity * si.qty) as theo_qty
    from sales_items si
    join recipes r on r.menu_item_id = si.menu_item_id
    group by r.raw_material_id
  ),
  actual as (
    select
      il.raw_material_id,
      sum(abs(il.quantity)) as act_qty
    from inventory_log il
    where il.session_id = p_session_id
      and il.type = 'usage'
      and il.created_at >= p_from
      and il.created_at < p_to
    group by il.raw_material_id
  )
  select
    rm.id,
    rm.name,
    rm.unit,
    round(coalesce(t.theo_qty, 0), 3),
    round(coalesce(a.act_qty, 0), 3),
    round(coalesce(a.act_qty, 0) - coalesce(t.theo_qty, 0), 3),
    round((coalesce(a.act_qty, 0) - coalesce(t.theo_qty, 0)) * rm.avg_cost_per_unit, 2),
    case
      when coalesce(a.act_qty, 0) - coalesce(t.theo_qty, 0) > (coalesce(t.theo_qty, 0) * 0.08)
        then 'RED'      -- > 8% extra usage
      when coalesce(a.act_qty, 0) - coalesce(t.theo_qty, 0) > (coalesce(t.theo_qty, 0) * 0.03)
        then 'YELLOW'   -- 3-8%
      else 'OK'
    end
  from raw_materials rm
  left join theoretical t on t.raw_material_id = rm.id
  left join actual a on a.raw_material_id = rm.id
  where rm.session_id = p_session_id
    and rm.is_active = true
    and (coalesce(t.theo_qty, 0) > 0 or coalesce(a.act_qty, 0) > 0)
  order by (coalesce(a.act_qty, 0) - coalesce(t.theo_qty, 0)) * rm.avg_cost_per_unit desc;
end;
$function$;
CREATE OR REPLACE FUNCTION public.dispatch_delivery_order(p_order_id uuid, p_offer_timeout_seconds integer DEFAULT 15)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not is_actor_for_order(p_order_id) then
    raise exception 'NOT_AUTHORIZED';
  end if;
  return dispatch_delivery_order_impl(p_order_id, p_offer_timeout_seconds);
end;
$function$;
CREATE OR REPLACE FUNCTION public.dispatch_delivery_order_impl(p_order_id uuid, p_offer_timeout_seconds integer DEFAULT 15)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare o orders%rowtype; restaurant text; rider uuid;
begin
  select * into o from orders where id=p_order_id;
  if not found then return jsonb_build_object('ok',false,'reason','order_not_found'); end if;
  if o.fulfillment is distinct from 'delivery' then return jsonb_build_object('ok',false,'reason','not_delivery'); end if;
  if o.assigned_rider_id is not null then return jsonb_build_object('ok',true,'reason','already_assigned','rider_id',o.assigned_rider_id); end if;
  select restaurant_id into restaurant from sessions where id=o.session_id;
  rider:=pick_fair_rider(restaurant,o.area_name,true);
  if rider is null then return jsonb_build_object('ok',false,'reason','no_available_rider'); end if;
  return assign_order_to_rider(o.id,rider,p_offer_timeout_seconds);
end $function$;
CREATE OR REPLACE FUNCTION public.dispatch_waiting_deliveries(p_restaurant_id text, p_limit integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not exists (
    select 1 from sessions s
    where s.restaurant_id = trim(p_restaurant_id)
      and s.is_active = true
      and is_actor_for_session(s.id)
  ) then
    raise exception 'NOT_AUTHORIZED';
  end if;
  return dispatch_waiting_deliveries_impl(p_restaurant_id, p_limit);
end;
$function$;
CREATE OR REPLACE FUNCTION public.dispatch_waiting_deliveries_impl(p_restaurant_id text, p_limit integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare rec record; n int:=0; result jsonb:='[]'::jsonb; x jsonb;
begin
  for rec in select o.id from orders o join sessions s on s.id=o.session_id where s.restaurant_id=trim(p_restaurant_id) and s.is_active=true and o.fulfillment='delivery' and o.status in('pending','cooking') and o.assigned_rider_id is null order by o.created_at asc limit greatest(1,least(coalesce(p_limit,25),100)) loop
    x:=dispatch_delivery_order(rec.id,15); result:=result||jsonb_build_array(x); n:=n+1;
  end loop;
  return jsonb_build_object('ok',true,'processed',n,'results',result);
end $function$;
CREATE OR REPLACE FUNCTION public.ensure_restaurant_plan_access(p_restaurant_id text, p_restaurant_name text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  p restaurant_plans%rowtype;
  v_now timestamptz := now();
  v_due timestamptz;
  v_grace_days int := 10;
  v_tier text;
begin
  select * into p
  from restaurant_plans
  where restaurant_id = lower(trim(p_restaurant_id))
  for update;

  if not found then raise exception 'RESTAURANT_NOT_PROVISIONED'; end if;

  select greatest(coalesce(nullif(value, '')::int, 10), 0)
  into v_grace_days
  from app_settings where key = 'default_grace_days';

  -- Trial & Complimentary unlock full Pro features ("reverse trial").
  v_tier := case
    when p.plan_status in ('trial', 'complimentary') then 'pro'
    when lower(coalesce(p.plan_tier, 'growth')) in ('starter', 'growth', 'pro') then lower(p.plan_tier)
    else 'growth'
  end;

  if p.plan_status = 'complimentary' then
    return jsonb_build_object(
      'access', 'ok',
      'status', 'complimentary',
      'plan_tier', 'pro',
      'stored_tier', coalesce(p.plan_tier, 'pro'),
      'payment_due', false,
      'activation_required', p.activation_required
    );
  end if;

  if p.plan_status in ('suspended', 'sold_out', 'expired') then
    raise exception 'PLAN_SOLD_OUT';
  end if;

  if p.plan_status = 'trial' then v_due := p.trial_ends_at; else v_due := p.paid_until; end if;

  if v_due is not null and v_due > v_now then
    return jsonb_build_object(
      'access', 'ok',
      'status', p.plan_status,
      'plan_tier', v_tier,
      'stored_tier', coalesce(p.plan_tier, 'growth'),
      'payment_due', false,
      'due_at', v_due,
      'billing_cycle', coalesce(p.billing_cycle, 'month'),
      'activation_required', p.activation_required
    );
  end if;

  if p.grace_ends_at is null then
    update restaurant_plans
    set plan_status = 'overdue',
        grace_ends_at = coalesce(v_due, v_now) + make_interval(days => v_grace_days),
        updated_at = v_now
    where restaurant_id = p.restaurant_id
    returning * into p;
  else
    update restaurant_plans
    set plan_status = 'overdue', updated_at = v_now
    where restaurant_id = p.restaurant_id and plan_status <> 'overdue'
    returning * into p;
  end if;

  if p.grace_ends_at is not null and p.grace_ends_at > v_now then
    return jsonb_build_object(
      'access', 'grace',
      'status', 'overdue',
      'plan_tier', v_tier,
      'stored_tier', coalesce(p.plan_tier, 'growth'),
      'payment_due', true,
      'due_at', v_due,
      'grace_ends_at', p.grace_ends_at,
      'billing_cycle', coalesce(p.billing_cycle, 'month'),
      'activation_required', p.activation_required
    );
  end if;

  update restaurant_plans
  set plan_status = 'sold_out', sold_out_at = coalesce(sold_out_at, v_now), updated_at = v_now
  where restaurant_id = p.restaurant_id;
  raise exception 'PLAN_SOLD_OUT';
end;
$function$;
CREATE OR REPLACE FUNCTION public.get_all_restaurant_plans(p_admin_key text)
 RETURNS TABLE(id uuid, restaurant_id text, plan_type text, status text, due_date timestamp with time zone, grace_until timestamp with time zone, created_at timestamp with time zone, updated_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$

BEGIN

  IF NOT public.verify_admin_key(p_admin_key)
  THEN

    RAISE EXCEPTION
      'Unauthorized: Invalid Admin Security Key';

  END IF;


  RETURN QUERY

  SELECT
    rp.id,
    rp.restaurant_id,
    rp.plan_type,
    rp.status,
    rp.due_date,
    rp.grace_until,
    rp.created_at,
    rp.updated_at

  FROM public.restaurant_plans rp

  ORDER BY rp.created_at DESC;

END;

$function$;
CREATE OR REPLACE FUNCTION public.get_low_stock_alerts(p_session_id uuid)
 RETURNS TABLE(raw_material_id uuid, name text, unit text, current_stock numeric, min_stock_alert numeric, avg_cost_per_unit numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not is_staff_for_session(p_session_id) then
    raise exception 'Not authorized';
  end if;

  return query
  select
    rm.id,
    rm.name,
    rm.unit,
    rm.current_stock,
    rm.min_stock_alert,
    rm.avg_cost_per_unit
  from raw_materials rm
  where rm.session_id = p_session_id
    and rm.is_active = true
    and rm.min_stock_alert > 0
    and rm.current_stock <= rm.min_stock_alert
  order by (rm.current_stock / nullif(rm.min_stock_alert, 0));
end;
$function$;
CREATE OR REPLACE FUNCTION public.get_menu_profit_overview(p_session_id uuid)
 RETURNS TABLE(menu_item_id uuid, name text, category text, selling_price numeric, cogs numeric, overhead_share numeric, net_profit numeric, margin_percent numeric, has_recipe boolean, profit_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_oh numeric;
begin
  if not is_staff_for_session(p_session_id) then
    raise exception 'Not authorized';
  end if;

  v_oh := calculate_overhead_per_plate(p_session_id);

  return query
  select
    mi.id,
    mi.name,
    mi.category,
    mi.price,
    coalesce(c.cogs, 0),
    v_oh,
    round(mi.price - coalesce(c.cogs, 0) - v_oh, 2),
    case when mi.price > 0
      then round(((mi.price - coalesce(c.cogs, 0) - v_oh) / mi.price) * 100, 1)
      else 0
    end,
    hr.has_recipe,
    case
      when not hr.has_recipe then 'NO_RECIPE'
      when (mi.price - coalesce(c.cogs, 0) - v_oh) < 0 then 'LOSS'
      when ((mi.price - coalesce(c.cogs, 0) - v_oh) / nullif(mi.price, 0)) < 0.15 then 'LOW'
      else 'HEALTHY'
    end
  from menu_items mi
  cross join lateral (
    select exists (select 1 from recipes r where r.menu_item_id = mi.id) as has_recipe
  ) hr
  left join lateral (
    select calculate_recipe_cogs(mi.id) as cogs
  ) c on true
  where mi.session_id = p_session_id
  order by mi.category, mi.name;
end $function$;
CREATE OR REPLACE FUNCTION public.get_subscription_price_info()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_currency text;
  v_s_m numeric; v_s_6 numeric; v_s_y numeric;
  v_g_m numeric; v_g_6 numeric; v_g_y numeric;
  v_p_m numeric; v_p_6 numeric; v_p_y numeric;
begin
  select coalesce(nullif(value, ''), 'PKR') into v_currency from app_settings where key = 'currency';

  select coalesce(nullif(value, '')::numeric, 3500) into v_s_m from app_settings where key = 'tier_starter_monthly';
  select coalesce(nullif(value, '')::numeric, 19000) into v_s_6 from app_settings where key = 'tier_starter_six_months';
  select coalesce(nullif(value, '')::numeric, 35000) into v_s_y from app_settings where key = 'tier_starter_yearly';

  select coalesce(nullif(value, '')::numeric, 6500) into v_g_m from app_settings where key = 'tier_growth_monthly';
  select coalesce(nullif(value, '')::numeric, 35000) into v_g_6 from app_settings where key = 'tier_growth_six_months';
  select coalesce(nullif(value, '')::numeric, 65000) into v_g_y from app_settings where key = 'tier_growth_yearly';

  select coalesce(nullif(value, '')::numeric, 12000) into v_p_m from app_settings where key = 'tier_pro_monthly';
  select coalesce(nullif(value, '')::numeric, 65000) into v_p_6 from app_settings where key = 'tier_pro_six_months';
  select coalesce(nullif(value, '')::numeric, 120000) into v_p_y from app_settings where key = 'tier_pro_yearly';

  return jsonb_build_object(
    'currency', coalesce(v_currency, 'PKR'),
    'monthly', coalesce(v_g_m, 6500),
    'six_months', coalesce(v_g_6, 35000),
    'yearly', coalesce(v_g_y, 65000),
    'tiers', jsonb_build_object(
      'starter', jsonb_build_object('monthly', coalesce(v_s_m, 3500), 'six_months', coalesce(v_s_6, 19000), 'yearly', coalesce(v_s_y, 35000)),
      'growth',  jsonb_build_object('monthly', coalesce(v_g_m, 6500), 'six_months', coalesce(v_g_6, 35000), 'yearly', coalesce(v_g_y, 65000)),
      'pro',     jsonb_build_object('monthly', coalesce(v_p_m, 12000), 'six_months', coalesce(v_p_6, 65000), 'yearly', coalesce(v_p_y, 120000))
    )
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.list_active_payment_accounts()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  return (
    select coalesce(
      jsonb_agg(to_jsonb(p) order by sort_order, created_at),
      '[]'::jsonb
    )
    from payment_accounts p
    where is_active = true
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.list_my_subscription_payments(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_uid uuid:=auth.uid(); v_session sessions%rowtype;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  select * into v_session from sessions where id=p_session_id and is_active=true;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;
  if not exists(select 1 from staff_access where session_id=p_session_id and user_id=v_uid and tab_secret=p_tab_secret) then raise exception 'NOT_AUTHORIZED'; end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]'::jsonb)
    from subscription_payment_requests r
    where r.restaurant_id=v_session.restaurant_id
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.next_fifo_rider_for_order(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_order orders%rowtype;
  v_row record;
begin
  select * into v_order from orders where id = p_order_id;
  if not found then return jsonb_build_object('ok', false); end if;

  select ra.user_id, ra.available_since into v_row
  from rider_availability ra
  join rider_access rx on rx.session_id = ra.session_id and rx.user_id = ra.user_id
  where ra.session_id = v_order.session_id
    and ra.is_available = true
    and (
      ra.area_name = '__all__'
      or ra.area_name = coalesce(v_order.area_name, ra.area_name)
      or coalesce(v_order.area_name,'') = ''
    )
  order by ra.available_since asc
  limit 1;

  if not found then return jsonb_build_object('ok', true, 'rider_user_id', null); end if;
  return jsonb_build_object('ok', true, 'rider_user_id', v_row.user_id, 'available_since', v_row.available_since);
end;
$function$;
CREATE OR REPLACE FUNCTION public.orders_apply_stock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_item jsonb;
  v_id uuid;
  v_qty int;
  v_stock int;
  v_name text;
begin
  if tg_op = 'INSERT' then
    for v_item in select * from jsonb_array_elements(coalesce(new.items,'[]'::jsonb)) loop
      if coalesce(v_item->>'type','item') = 'deal' then continue; end if;
      begin
        v_id := (v_item->>'id')::uuid;
      exception when others then
        continue;
      end;
      v_qty := greatest(coalesce((v_item->>'qty')::int, 0), 0);
      select stock_quantity, name into v_stock, v_name from menu_items where id = v_id for update;
      if not found or v_stock is null then continue; end if;
      if v_stock < v_qty then
        raise exception 'OUT_OF_STOCK: % (available: %)', coalesce(v_name, 'item'), v_stock;
      end if;
      update menu_items set stock_quantity = stock_quantity - v_qty where id = v_id;
    end loop;
  elsif tg_op = 'UPDATE' and new.status = 'cancelled' and old.status <> 'cancelled' then
    for v_item in select * from jsonb_array_elements(coalesce(new.items,'[]'::jsonb)) loop
      if coalesce(v_item->>'type','item') = 'deal' then continue; end if;
      begin
        v_id := (v_item->>'id')::uuid;
      exception when others then
        continue;
      end;
      v_qty := greatest(coalesce((v_item->>'qty')::int, 0), 0);
      update menu_items set stock_quantity = stock_quantity + v_qty
      where id = v_id and stock_quantity is not null;
    end loop;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.pick_fair_rider(p_restaurant_id text, p_area_name text DEFAULT NULL::text, p_allow_fallback_any_area boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare id uuid; area text:=nullif(trim(coalesce(p_area_name,'')),'');
begin
  select r.id into id
  from riders r
  where r.restaurant_id=trim(p_restaurant_id)
    and r.is_active=true
    and r.duty_status='AVAILABLE'
    and (
      area is null
      or not exists(select 1 from rider_area_assignments ra where ra.rider_id=r.id)
      or exists(select 1 from rider_area_assignments ra where ra.rider_id=r.id and lower(trim(ra.area_name))=lower(area))
    )
  order by
    case when area is not null and exists(select 1 from rider_area_assignments ra where ra.rider_id=r.id and lower(trim(ra.area_name))=lower(area)) then 0 else 1 end,
    r.last_assigned_at nulls first,
    r.last_delivered_at nulls first,
    r.deliveries_completed_count asc,
    r.created_at asc
  for update skip locked
  limit 1;
  return id;
end $function$;
CREATE OR REPLACE FUNCTION public.place_customer_order(p_session_id uuid, p_table_id text, p_items jsonb, p_note text DEFAULT ''::text, p_fulfillment text DEFAULT NULL::text, p_customer_name text DEFAULT NULL::text, p_customer_phone text DEFAULT NULL::text, p_customer_address text DEFAULT NULL::text, p_area_name text DEFAULT NULL::text)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  uid uuid := auth.uid();
  s sessions%rowtype;
  item jsonb;
  v_item_id uuid;
  qty int;
  v_name text;
  v_price numeric(10,2);
  typ text;
  v_rows jsonb := '[]'::jsonb;
  subtotal numeric(10,2) := 0;
  tax numeric(10,2) := 0;
  delivery numeric(10,2) := 0;
  total numeric(10,2) := 0;
  area_charge numeric(10,2);
  o orders%rowtype;
  c int;
begin
  if uid is null then raise exception 'Authentication required'; end if;
  select * into s from sessions where id = p_session_id and is_active = true;
  if not found or not exists(select 1 from customer_access ca where ca.session_id = p_session_id and ca.table_id = trim(p_table_id) and ca.user_id = uid) then
    raise exception 'Customer session expired';
  end if;
  perform ensure_restaurant_plan_access(s.restaurant_id, s.restaurant_name);
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 30 then
    raise exception 'Invalid order items';
  end if;
  if length(coalesce(p_note, '')) > 1000 then raise exception 'Note too long'; end if;
  if p_fulfillment not in ('delivery', 'takeaway') and p_fulfillment is not null then raise exception 'Invalid fulfillment'; end if;
  if p_fulfillment = 'delivery' and lower(trim(p_table_id)) <> 'takeaway' then raise exception 'Delivery is only available from delivery/takeaway QR'; end if;
  if p_fulfillment = 'takeaway' and lower(trim(p_table_id)) <> 'takeaway' then raise exception 'Invalid takeaway order'; end if;
  select count(*) into c from orders where customer_user_id = uid and created_at > now() - interval '60 seconds';
  if c >= 5 then raise exception 'RATE_LIMIT'; end if;
  if p_fulfillment = 'delivery' then
    if coalesce(trim(p_customer_name), '') = '' or coalesce(trim(p_customer_phone), '') = '' or coalesce(trim(p_customer_address), '') = '' or coalesce(trim(p_area_name), '') = '' then
      raise exception 'Delivery details required';
    end if;
    select da.charge into area_charge from delivery_areas da
      where da.session_id = p_session_id and lower(trim(da.name)) = lower(trim(p_area_name));
    if not found then raise exception 'Invalid delivery area'; end if;
    delivery := coalesce(area_charge, 0);
  end if;

  for item in select * from jsonb_array_elements(p_items) loop
    qty := greatest(0, least(coalesce((item->>'qty')::int, 0), 20));
    if qty < 1 then raise exception 'Invalid quantity'; end if;
    typ := coalesce(item->>'type', 'item');
    if typ = 'deal' then
      begin v_item_id := (item->>'id')::uuid; exception when others then raise exception 'Invalid deal'; end;
      select d.name, d.price into v_name, v_price from deals d
        where d.id = v_item_id and d.session_id = p_session_id and d.is_active = true
          and (d.valid_from is null or d.valid_from <= current_date)
          and (d.valid_until is null or d.valid_until >= current_date);
      if not found then raise exception 'Deal unavailable'; end if;
      v_rows := v_rows || jsonb_build_array(jsonb_build_object('id', v_item_id, 'name', v_name, 'price', v_price, 'qty', qty, 'type', 'deal'));
    else
      begin v_item_id := (item->>'id')::uuid; exception when others then raise exception 'Invalid menu item'; end;
      select m.name, m.price into v_name, v_price from menu_items m
        where m.id = v_item_id and m.session_id = p_session_id and m.is_available = true;
      if not found then raise exception 'Menu item unavailable'; end if;
      v_rows := v_rows || jsonb_build_array(jsonb_build_object('id', v_item_id, 'name', v_name, 'price', v_price, 'qty', qty, 'type', 'item'));
    end if;
    subtotal := subtotal + (v_price * qty);
  end loop;

  tax := round(subtotal * coalesce(s.tax_percent, 0) / 100, 2);
  total := subtotal + tax + delivery;

  insert into orders(session_id, table_id, items, note, total, delivery_charge, status, fulfillment, customer_name, customer_phone, customer_address, area_name, customer_user_id)
  values(p_session_id, trim(p_table_id), v_rows, coalesce(p_note, ''), total, delivery, 'pending', p_fulfillment,
         nullif(trim(p_customer_name), ''), nullif(trim(p_customer_phone), ''), nullif(trim(p_customer_address), ''), nullif(trim(p_area_name), ''), uid)
  returning * into o;

  if p_fulfillment = 'delivery' then
    perform dispatch_delivery_order(o.id, 15);
    select * into o from orders where id = o.id;
  end if;
  return o;
end $function$;
CREATE OR REPLACE FUNCTION public.place_customer_order_with_location(p_session_id uuid, p_table_id text, p_items jsonb, p_note text DEFAULT ''::text, p_fulfillment text DEFAULT NULL::text, p_customer_name text DEFAULT NULL::text, p_customer_phone text DEFAULT NULL::text, p_customer_address text DEFAULT NULL::text, p_area_name text DEFAULT NULL::text, p_customer_lat double precision DEFAULT NULL::double precision, p_customer_lng double precision DEFAULT NULL::double precision)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_order public.orders%rowtype;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if (p_customer_lat is null) <> (p_customer_lng is null) then
    raise exception 'Both customer location coordinates are required';
  end if;

  if p_customer_lat is not null
     and (p_customer_lat < -90 or p_customer_lat > 90
       or p_customer_lng < -180 or p_customer_lng > 180) then
    raise exception 'Invalid customer location coordinates';
  end if;

  select * into v_order
  from public.place_customer_order(
    p_session_id,
    p_table_id,
    p_items,
    p_note,
    p_fulfillment,
    p_customer_name,
    p_customer_phone,
    p_customer_address,
    p_area_name
  );

  if p_fulfillment = 'delivery' and p_customer_lat is not null then
    update public.orders
       set customer_lat = p_customer_lat,
           customer_lng = p_customer_lng
     where id = v_order.id
       and customer_user_id = v_uid
    returning * into v_order;

    if not found then
      raise exception 'Could not save delivery location';
    end if;
  end if;

  return v_order;
end;
$function$;
CREATE OR REPLACE FUNCTION public.private_decrypt_restaurant_pin(p_encrypted_pin text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_key text;
begin
  select secret_value
    into v_key
  from public.private_system_secrets
  where secret_name = 'restaurant_pin_encryption_key';

  if v_key is null then
    raise exception 'PIN encryption system is not configured';
  end if;

  return pgp_sym_decrypt(
    decode(p_encrypted_pin, 'base64'),
    v_key
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.private_encrypt_restaurant_pin(p_pin text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_key text;
begin
  select secret_value
    into v_key
  from public.private_system_secrets
  where secret_name = 'restaurant_pin_encryption_key';

  if v_key is null then
    raise exception 'PIN encryption system is not configured';
  end if;

  return encode(
    pgp_sym_encrypt(
      p_pin,
      v_key,
      'cipher-algo=aes256'
    ),
    'base64'
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.protect_order_system_fields()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if tg_op = 'UPDATE' and not exists (select 1 from staff_access sa where sa.session_id = old.session_id and sa.user_id = auth.uid() and sa.last_seen_at > now() - interval '60 seconds') then
    if new.session_id <> old.session_id or new.customer_user_id is distinct from old.customer_user_id or new.total <> old.total or new.items <> old.items or new.delivery_charge <> old.delivery_charge or new.created_at <> old.created_at then
      raise exception 'Protected order fields cannot be changed by this role';
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.protect_session_security_fields()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if tg_op='UPDATE'
     and (new.restaurant_id is distinct from old.restaurant_id
       or new.qr_secret is distinct from old.qr_secret
       or new.rider_secret is distinct from old.rider_secret
       or new.pin_hash is distinct from old.pin_hash) then
    if coalesce(current_setting('table_order.allow_security_update', true),'off') <> 'on' then
      raise exception 'Protected session identity fields cannot be changed';
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rate_limit_client_ip()
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare h text; ip text;
begin
  h := current_setting('request.headers', true);
  if h is null or h = '' then return 'unknown'; end if;
  ip := split_part(coalesce((h::json) ->> 'x-forwarded-for', ''), ',', 1);
  return coalesce(nullif(trim(ip), ''), 'unknown');
exception when others then
  return 'unknown';
end;
$function$;
CREATE OR REPLACE FUNCTION public.rate_limit_record_failure(p_key text, p_max integer, p_window_seconds integer, p_block_seconds integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare r rate_limit_counters%rowtype;
begin
  insert into rate_limit_counters(bucket_key) values (p_key) on conflict (bucket_key) do nothing;
  select * into r from rate_limit_counters where bucket_key = p_key for update;
  if r.window_start < now() - make_interval(secs => p_window_seconds) then
    r.window_start := now();
    r.failures := 0;
  end if;
  r.failures := r.failures + 1;
  update rate_limit_counters
  set window_start = r.window_start,
      failures = r.failures,
      blocked_until = case when r.failures >= p_max then now() + make_interval(secs => p_block_seconds) else blocked_until end
  where bucket_key = p_key;
end;
$function$;
CREATE OR REPLACE FUNCTION public.record_purchase(p_session_id uuid, p_raw_material_id uuid, p_quantity numeric, p_unit_cost numeric, p_notes text DEFAULT NULL::text)
 RETURNS raw_materials
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_rm raw_materials%rowtype;
  v_old_stock numeric;
  v_old_avg numeric;
  v_new_avg numeric;
begin
  if not is_staff_for_session(p_session_id) then
    raise exception 'Not authorized';
  end if;

  if p_quantity <= 0 or p_unit_cost < 0 then
    raise exception 'Quantity must be > 0 and unit_cost >= 0';
  end if;

  select * into v_rm
  from raw_materials
  where id = p_raw_material_id and session_id = p_session_id
  for update;

  if not found then
    raise exception 'Raw material not found';
  end if;

  v_old_stock := v_rm.current_stock;
  v_old_avg := v_rm.avg_cost_per_unit;

  -- Weighted average cost
  if (v_old_stock + p_quantity) > 0 then
    v_new_avg := ((v_old_stock * v_old_avg) + (p_quantity * p_unit_cost))
                 / (v_old_stock + p_quantity);
  else
    v_new_avg := p_unit_cost;
  end if;

  update raw_materials
  set
    current_stock = current_stock + p_quantity,
    avg_cost_per_unit = round(v_new_avg, 4),
    last_purchase_price = p_unit_cost,
    updated_at = now()
  where id = p_raw_material_id
  returning * into v_rm;

  insert into inventory_log (
    session_id, raw_material_id, type, quantity, unit_cost, notes
  ) values (
    p_session_id, p_raw_material_id, 'purchase', p_quantity, p_unit_cost, p_notes
  );

  return v_rm;
end;
$function$;
CREATE OR REPLACE FUNCTION public.record_stock_adjustment(p_session_id uuid, p_raw_material_id uuid, p_quantity numeric, p_type text DEFAULT 'adjustment'::text, p_notes text DEFAULT NULL::text)
 RETURNS raw_materials
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_rm raw_materials%rowtype;
begin
  if not is_staff_for_session(p_session_id) then
    raise exception 'Not authorized';
  end if;

  if p_type not in ('adjustment', 'waste', 'opening') then
    raise exception 'Invalid type';
  end if;

  select * into v_rm
  from raw_materials
  where id = p_raw_material_id and session_id = p_session_id
  for update;

  if not found then
    raise exception 'Raw material not found';
  end if;

  update raw_materials
  set current_stock = current_stock + p_quantity,
      updated_at = now()
  where id = p_raw_material_id
  returning * into v_rm;

  insert into inventory_log (
    session_id, raw_material_id, type, quantity, unit_cost, notes
  ) values (
    p_session_id, p_raw_material_id, p_type, p_quantity,
    v_rm.avg_cost_per_unit, p_notes
  );

  return v_rm;
end;
$function$;
CREATE OR REPLACE FUNCTION public.restaurant_change_pin(p_restaurant_id text, p_old_pin text, p_new_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_session public.sessions%rowtype;
  v_encrypted text;
begin

  select *
    into v_session
  from public.sessions
  where restaurant_id = lower(trim(p_restaurant_id))
    and is_active = true
  order by created_at desc
  limit 1
  for update;

  if not found then
    raise exception 'Restaurant not found';
  end if;

  if v_session.pin_hash is null
     or crypt(trim(p_old_pin), v_session.pin_hash) <> v_session.pin_hash then
    raise exception 'Current PIN is incorrect';
  end if;

  if length(trim(coalesce(p_new_pin,''))) < 4
     or length(trim(coalesce(p_new_pin,''))) > 32 then
    raise exception 'New PIN must be 4 to 32 characters';
  end if;

  v_encrypted :=
    public.private_encrypt_restaurant_pin(trim(p_new_pin));

  update public.sessions
  set pin_hash = crypt(
    trim(p_new_pin),
    gen_salt('bf',10)
  )
  where id = v_session.id;

  update public.restaurant_management
  set
    encrypted_pin = v_encrypted,
    pin_changed_at = now(),
    updated_at = now()
  where restaurant_id = v_session.restaurant_id;

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_session.restaurant_id
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.restaurant_management_touch_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_accept_order(p_portal_token text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare ps rider_portal_sessions%rowtype; o orders%rowtype; thash text:=encode(digest(trim(p_portal_token),'sha256'),'hex');
begin
  select * into ps from rider_portal_sessions where token_hash=thash and auth_user_id=auth.uid() and revoked_at is null and last_seen_at>now()-interval '30 days';
  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;
  select * into o from orders where id=p_order_id and assigned_rider_id=ps.rider_id for update;
  if not found then raise exception 'ORDER_NOT_ASSIGNED_TO_YOU'; end if;
  update orders set assignment_status='ACCEPTED',updated_at=now() where id=o.id;
  update riders set duty_status='ACCEPTED',last_accepted_at=now(),last_seen_at=now(),updated_at=now() where id=ps.rider_id;
  update rider_assignment_history set status='ACCEPTED',accepted_at=now() where order_id=o.id and rider_id=ps.rider_id and status='ASSIGNED';
  return jsonb_build_object('ok',true,'order_id',o.id,'assignment_status','ACCEPTED');
end $function$;
CREATE OR REPLACE FUNCTION public.rider_bootstrap(p_restaurant_id text, p_rider_secret text, p_area_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_uid uuid:=auth.uid(); v_session sessions%rowtype; v_area text:=trim(p_area_name);
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  select * into v_session from sessions where restaurant_id=trim(p_restaurant_id) and rider_secret=trim(p_rider_secret) and is_active=true limit 1;
  if not found then raise exception 'INVALID_QR'; end if;
  if length(v_area)<1 or length(v_area)>80 then raise exception 'Invalid area'; end if;
  insert into rider_access(session_id,user_id,area_name) values(v_session.id,v_uid,v_area) on conflict(session_id,user_id,area_name) do nothing;
  return jsonb_build_object('id',v_session.id,'restaurant_name',v_session.restaurant_name,'logo_url',v_session.logo_url,'theme',v_session.theme,'area_name',v_area);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_claim_order(p_order_id uuid, p_session_id uuid, p_area_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_order orders%rowtype;
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if not is_rider_for_session(p_session_id, p_area_name) then
    raise exception 'Not authorized as rider';
  end if;

  select * into v_order from orders where id = p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.session_id is distinct from p_session_id then raise exception 'Wrong session'; end if;
  if v_order.fulfillment is distinct from 'delivery' then raise exception 'Not delivery'; end if;
  if v_order.assigned_rider_user_id is not null
     and v_order.assigned_rider_user_id is distinct from v_uid then
    raise exception 'Already claimed';
  end if;

  update orders set
    assigned_rider_user_id = v_uid,
    assigned_at = coalesce(assigned_at, now()),
    assignment_status = coalesce(assignment_status, 'ACCEPTED'),
    updated_at = now()
  where id = p_order_id
  returning * into v_order;

  return jsonb_build_object('ok', true, 'order_id', v_order.id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_complete_registration(p_invite_token text, p_restaurant_id text, p_pin text)
 RETURNS TABLE(rider_id uuid, rider_secret text, full_name text, phone text, primary_area text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_invitation_id uuid;
  v_rider_id uuid;
  v_rider_secret text;
  v_pin_hash text;
begin
  select id, rider_id_assigned, used_by_rider_id 
  into v_invitation_id, v_rider_id, v_rider_id
  from rider_invitations
  where invite_token = p_invite_token
    and restaurant_id = p_restaurant_id
    and is_revoked = false
    and (expires_at is null or expires_at > now())
  limit 1;

  if v_invitation_id is null then
    raise exception 'Invite invalid ya expired';
  end if;

  if v_rider_id is null then
    raise exception 'Rider not found';
  end if;

  v_pin_hash := md5(p_pin || 'rider_salt_' || v_rider_id::text);
  v_rider_secret := encode(gen_random_bytes(24), 'hex');

  update riders
  set 
    pin_hash = v_pin_hash,
    rider_secret = v_rider_secret,
    duty_status = 'OFF_DUTY',
    updated_at = now()
  where id = v_rider_id
    and restaurant_id = p_restaurant_id;

  update rider_invitations
  set 
    used_at = now(),
    used_by_rider_id = v_rider_id
  where id = v_invitation_id;

  return query
  select 
    v_rider_id,
    v_rider_secret,
    r.full_name,
    r.phone,
    r.primary_area
  from riders r
  where r.id = v_rider_id
  limit 1;

exception when others then
  raise exception 'Registration failed: %', sqlerrm;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_login_pin(p_restaurant_id text, p_phone text, p_pin text, p_device_label text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_rider riders%rowtype;
  v_session sessions%rowtype;
  v_uid uuid := auth.uid();
  v_pin text := btrim(coalesce(p_pin, ''));
  v_phone text := btrim(coalesce(p_phone, ''));
  v_token text;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if v_phone = '' or length(v_pin) < 4 then raise exception 'Phone and PIN required'; end if;

  select * into v_rider
  from riders
  where restaurant_id = btrim(p_restaurant_id)
    and phone = v_phone
    and is_active = true
  limit 1
  for update;

  if not found then raise exception 'Invalid phone or PIN'; end if;

  if v_rider.pin_hash is null
     or v_rider.pin_hash <> extensions.crypt(v_pin, v_rider.pin_hash) then
    raise exception 'Invalid phone or PIN';
  end if;

  select * into v_session
  from sessions
  where restaurant_id = v_rider.restaurant_id
    and is_active = true
  order by shift_started_at desc nulls last
  limit 1;

  if not found then
    raise exception 'No active shift. Counter must open shift first.';
  end if;

  v_token := encode(extensions.gen_random_bytes(24), 'hex');

  update riders set
    active_device_token = v_token,
    active_device_label = nullif(btrim(coalesce(p_device_label, '')), ''),
    active_device_at = now(),
    last_seen_at = now(),
    updated_at = now()
  where id = v_rider.id;

  insert into rider_access (session_id, user_id, area_name)
  values (v_session.id, v_uid, '__all__')
  on conflict (session_id, user_id, area_name) do nothing;

  return jsonb_build_object(
    'ok', true,
    'rider_id', v_rider.id,
    'full_name', v_rider.full_name,
    'phone', v_rider.phone,
    'photo_url', v_rider.photo_url,
    'duty_status', v_rider.duty_status,
    'primary_area', v_rider.primary_area,
    'session_id', v_session.id,
    'restaurant_id', v_session.restaurant_id,
    'restaurant_name', v_session.restaurant_name,
    'logo_url', v_session.logo_url,
    'theme', v_session.theme,
    'device_token', v_token
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_mark_delivered(p_order_id uuid, p_rider_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session uuid;
begin
  select session_id into v_session from orders where id = p_order_id;
  if v_session is null then
    raise exception 'Order not found';
  end if;

  if not (
       exists (select 1 from riders r where r.id = p_rider_id and r.auth_user_id = auth.uid())
    or exists (select 1 from rider_portal_sessions ps where ps.rider_id = p_rider_id and ps.auth_user_id = auth.uid())
    or is_staff_user_for_session(v_session)
  ) then
    raise exception 'NOT_AUTHORIZED';
  end if;

  return rider_mark_delivered_impl(p_order_id, p_rider_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_mark_delivered_impl(p_order_id uuid, p_rider_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_order orders%rowtype;
begin
  select * into v_order from orders where id = p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.assigned_rider_id is distinct from p_rider_id then
    raise exception 'Not your order';
  end if;

  update orders set
    status = 'served',
    assignment_status = 'DELIVERED',
    updated_at = now()
  where id = p_order_id;

  update riders set
    duty_status = 'AVAILABLE',
    last_delivered_at = now(),
    last_available_at = now(),
    deliveries_completed_count = deliveries_completed_count + 1,
    updated_at = now()
  where id = p_rider_id;

  update rider_assignment_history set
    status = 'DELIVERED',
    completed_at = now()
  where order_id = p_order_id
    and rider_id = p_rider_id
    and status not in ('DELIVERED', 'CANCELLED', 'REASSIGNED');

  return jsonb_build_object('ok', true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_portal_list_orders(p_portal_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  ps public.rider_portal_sessions%rowtype;
  thash text := encode(digest(trim(p_portal_token), 'sha256'), 'hex');
  rows jsonb;
begin
  select * into ps
  from public.rider_portal_sessions
  where token_hash = thash
    and auth_user_id = auth.uid()
    and revoked_at is null
    and last_seen_at > now() - interval '30 days';

  if not found then
    raise exception 'RIDER_SESSION_EXPIRED';
  end if;

  update public.rider_portal_sessions
     set last_seen_at = now()
   where id = ps.id;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', o.id,
        'session_id', o.session_id,
        'status', o.status,
        'fulfillment', o.fulfillment,
        'items', o.items,
        'total', o.total,
        'customer_name', o.customer_name,
        'customer_phone', o.customer_phone,
        'customer_address', o.customer_address,
        'customer_lat', o.customer_lat,
        'customer_lng', o.customer_lng,
        'area_name', o.area_name,
        'assignment_status', o.assignment_status,
        'assigned_at', o.assigned_at,
        'created_at', o.created_at,
        'branch_name', coalesce(b.branch_name, 'Main Branch')
      )
      order by o.created_at desc
    ),
    '[]'::jsonb
  ) into rows
  from public.orders o
  join public.sessions s on s.id = o.session_id
  left join public.restaurant_branches b on b.id = s.branch_id
  where o.assigned_rider_id = ps.rider_id
    and o.fulfillment = 'delivery'
    and o.status in ('pending', 'cooking');

  return rows;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_portal_login(p_restaurant_id text, p_link_token text, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_key text := 'rider:' || lower(trim(coalesce(p_restaurant_id, '')));
  v_ip text := rate_limit_client_ip();
  v_ip_key text := case when v_ip = 'unknown' then null else 'ip:' || v_ip end;
begin
  if rate_limit_blocked(v_key) or coalesce(rate_limit_blocked(v_ip_key), false) then
    return jsonb_build_object('ok', false, 'code', 'RATE_LIMIT');
  end if;
  return rider_portal_login_impl(p_restaurant_id, p_link_token, p_pin);
exception when others then
  if sqlerrm = 'INVALID_PIN' then
    perform rate_limit_record_failure(v_key, 5, 600, 600);
    if v_ip_key is not null then perform rate_limit_record_failure(v_ip_key, 20, 600, 600); end if;
    return jsonb_build_object('ok', false, 'code', 'INVALID_PIN');
  end if;
  raise;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_portal_login_impl(p_restaurant_id text, p_link_token text, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare l rider_portal_links%rowtype; r riders%rowtype; s sessions%rowtype; tok text; thash text; uid uuid:=auth.uid();
begin
  if uid is null then raise exception 'AUTHENTICATION_REQUIRED'; end if;
  select * into l from rider_portal_links where restaurant_id=trim(p_restaurant_id) and link_token=trim(p_link_token) and is_revoked=false;
  if not found then raise exception 'LINK_REVOKED'; end if;
  select * into r from riders where id=l.rider_id and restaurant_id=l.restaurant_id and is_active=true;
  if not found then raise exception 'RIDER_NOT_FOUND'; end if;
  if r.pin_hash is null or crypt(trim(p_pin),r.pin_hash)<>r.pin_hash then raise exception 'INVALID_PIN'; end if;
  tok:=encode(gen_random_bytes(32),'hex'); thash:=encode(digest(tok,'sha256'),'hex');
  update rider_portal_sessions set revoked_at=now() where rider_id=r.id and auth_user_id=uid and revoked_at is null;
  insert into rider_portal_sessions(rider_id,restaurant_id,auth_user_id,token_hash) values(r.id,r.restaurant_id,uid,thash);
  select * into s from sessions where restaurant_id=r.restaurant_id and is_active=true order by created_at desc limit 1;
  return jsonb_build_object('ok',true,'portal_token',tok,'rider_id',r.id,'full_name',r.full_name,'phone',r.phone,'email',r.email,'whatsapp',r.whatsapp,'photo_url',r.photo_url,'bike_number',r.bike_number,'primary_area',r.primary_area,'duty_status',r.duty_status,'avg_rating',rider_avg_rating(r.rating_sum,r.rating_count),'rating_count',r.rating_count,'deliveries_completed_count',r.deliveries_completed_count,'restaurant_id',r.restaurant_id,'restaurant_name',coalesce(s.restaurant_name,r.restaurant_id),'logo_url',s.logo_url,'theme',coalesce(s.theme,'{}'::jsonb));
end $function$;
CREATE OR REPLACE FUNCTION public.rider_portal_logout(p_portal_token text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare thash text:=encode(digest(trim(p_portal_token),'sha256'),'hex');
begin update rider_portal_sessions set revoked_at=now() where token_hash=thash and auth_user_id=auth.uid() and revoked_at is null; return found; end $function$;
CREATE OR REPLACE FUNCTION public.rider_portal_mark_delivered(p_portal_token text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare ps rider_portal_sessions%rowtype; o orders%rowtype; thash text:=encode(digest(trim(p_portal_token),'sha256'),'hex');
begin
  select * into ps from rider_portal_sessions where token_hash=thash and auth_user_id=auth.uid() and revoked_at is null and last_seen_at>now()-interval '30 days';
  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;
  select * into o from orders where id=p_order_id and assigned_rider_id=ps.rider_id for update;
  if not found then raise exception 'ORDER_NOT_ASSIGNED_TO_YOU'; end if;
  if o.delivery_verification_required and not exists(select 1 from order_delivery_pins where order_id=o.id and used_at is not null) then
    raise exception 'DELIVERY_PIN_REQUIRED';
  end if;
  update orders set status='served',assignment_status='DELIVERED',updated_at=now() where id=o.id;
  update riders set duty_status='AVAILABLE',last_delivered_at=now(),last_available_at=now(),last_seen_at=now(),deliveries_completed_count=deliveries_completed_count+1,updated_at=now() where id=ps.rider_id;
  update rider_assignment_history set status='DELIVERED',completed_at=now() where order_id=o.id and rider_id=ps.rider_id and status not in('DELIVERED','CANCELLED');
  update rider_portal_sessions set last_seen_at=now() where id=ps.id;
  perform dispatch_waiting_deliveries(ps.restaurant_id,50);
  return jsonb_build_object('ok',true,'order_id',o.id);
end $function$;
CREATE OR REPLACE FUNCTION public.rider_portal_resume(p_restaurant_id text, p_link_token text, p_portal_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare ps rider_portal_sessions%rowtype; l rider_portal_links%rowtype; r riders%rowtype; s sessions%rowtype; uid uuid:=auth.uid(); thash text:=encode(digest(trim(p_portal_token),'sha256'),'hex');
begin
  if uid is null then raise exception 'AUTHENTICATION_REQUIRED'; end if;
  select * into ps from rider_portal_sessions where token_hash=thash and auth_user_id=uid and restaurant_id=trim(p_restaurant_id) and revoked_at is null and last_seen_at>now()-interval '30 days';
  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;
  select * into l from rider_portal_links where rider_id=ps.rider_id and restaurant_id=ps.restaurant_id and link_token=trim(p_link_token) and is_revoked=false;
  if not found then raise exception 'LINK_REVOKED'; end if;
  select * into r from riders where id=ps.rider_id and is_active=true;
  if not found then raise exception 'RIDER_NOT_FOUND'; end if;
  update rider_portal_sessions set last_seen_at=now() where id=ps.id;
  select * into s from rider_brand_session(r.restaurant_id);
  return jsonb_build_object('ok',true,'rider_id',r.id,'full_name',r.full_name,'phone',r.phone,'email',r.email,'whatsapp',r.whatsapp,'photo_url',r.photo_url,'bike_number',r.bike_number,'primary_area',r.primary_area,'duty_status',r.duty_status,'avg_rating',rider_avg_rating(r.rating_sum,r.rating_count),'rating_count',r.rating_count,'deliveries_completed_count',r.deliveries_completed_count,'restaurant_id',r.restaurant_id,'restaurant_name',coalesce(s.restaurant_name,r.restaurant_id),'logo_url',s.logo_url,'theme',coalesce(s.theme,'{}'::jsonb));
end $function$;
CREATE OR REPLACE FUNCTION public.rider_portal_set_duty(p_portal_token text, p_duty_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  ps public.rider_portal_sessions%rowtype;
  r public.riders%rowtype;
  v_active_status text;
  v_waiting record;
  v_rider_id uuid;
  thash text := encode(digest(trim(p_portal_token), 'sha256'), 'hex');
begin
  select * into ps
  from public.rider_portal_sessions
  where token_hash = thash
    and auth_user_id = auth.uid()
    and revoked_at is null
    and last_seen_at > now() - interval '30 days';

  if not found then
    raise exception 'RIDER_SESSION_EXPIRED';
  end if;

  if p_duty_status is null or p_duty_status not in ('OFF_DUTY', 'AVAILABLE') then
    raise exception 'INVALID_DUTY_STATUS';
  end if;

  select * into r
  from public.riders
  where id = ps.rider_id and is_active = true
  for update;

  if not found then
    raise exception 'RIDER_NOT_FOUND';
  end if;

  select o.assignment_status
    into v_active_status
  from public.orders o
  where o.assigned_rider_id = ps.rider_id
    and o.fulfillment = 'delivery'
    and lower(coalesce(o.status, '')) in ('pending', 'cooking')
    and o.assignment_status in ('ASSIGNED', 'ACCEPTED', 'PICKING_UP', 'OUT_FOR_DELIVERY')
  order by case o.assignment_status
    when 'OUT_FOR_DELIVERY' then 4
    when 'PICKING_UP' then 3
    when 'ACCEPTED' then 2
    when 'ASSIGNED' then 1
    else 0
  end desc, o.created_at desc
  limit 1;

  if v_active_status is not null then
    if p_duty_status = 'OFF_DUTY' then
      raise exception 'DUTY_BLOCKED_ASSIGNED_ORDER';
    end if;

    update public.riders
       set duty_status = v_active_status,
           last_seen_at = now(),
           updated_at = now()
     where id = r.id;

    update public.rider_portal_sessions
       set last_seen_at = now()
     where id = ps.id;

    return jsonb_build_object('ok', true, 'duty_status', v_active_status);
  end if;

  update public.riders
     set duty_status = p_duty_status,
         last_available_at = case
           when p_duty_status = 'AVAILABLE' then now()
           else last_available_at
         end,
         last_seen_at = now(),
         updated_at = now()
   where id = r.id;

  update public.rider_portal_sessions
     set last_seen_at = now()
   where id = ps.id;

  if p_duty_status = 'AVAILABLE' then
    for v_waiting in
      select o.id
      from public.orders o
      join public.sessions s on s.id = o.session_id
      where s.restaurant_id = trim(ps.restaurant_id)
        and s.is_active = true
        and o.fulfillment = 'delivery'
        and o.status in ('pending', 'cooking')
        and o.assigned_rider_id is null
      order by o.created_at asc
      limit 50
    loop
      v_rider_id := public.pick_fair_rider(ps.restaurant_id, (
        select o.area_name from public.orders o where o.id = v_waiting.id
      ), true);
      if v_rider_id is null then
        exit;
      end if;
      perform public.assign_order_to_rider_impl(v_waiting.id, v_rider_id, 15);
    end loop;
  end if;

  select duty_status into r.duty_status
  from public.riders
  where id = r.id;

  return jsonb_build_object('ok', true, 'duty_status', r.duty_status);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_portal_set_order_status(p_portal_token text, p_order_id uuid, p_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  ps rider_portal_sessions%rowtype;
  o orders%rowtype;
  v_status text := upper(trim(coalesce(p_status, '')));
  thash text := encode(digest(trim(p_portal_token), 'sha256'), 'hex');
begin
  select * into ps
  from rider_portal_sessions
  where token_hash = thash
    and auth_user_id = auth.uid()
    and revoked_at is null
    and last_seen_at > now() - interval '30 days';
  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;

  if v_status not in ('PICKING_UP', 'OUT_FOR_DELIVERY') then
    raise exception 'INVALID_STATUS';
  end if;

  select * into o
  from orders
  where id = p_order_id and assigned_rider_id = ps.rider_id
  for update;
  if not found then raise exception 'ORDER_NOT_ASSIGNED_TO_YOU'; end if;

  -- Same status again: success, nothing to change (safe on double tap / retry)
  if o.assignment_status = v_status then
    return jsonb_build_object('ok', true, 'order_id', o.id, 'assignment_status', v_status, 'unchanged', true);
  end if;

  -- Allowed moves only
  if not (
       (v_status = 'PICKING_UP' and o.assignment_status = 'ACCEPTED')
    or (v_status = 'OUT_FOR_DELIVERY' and o.assignment_status in ('ACCEPTED', 'PICKING_UP'))
  ) then
    raise exception 'INVALID_STATUS_TRANSITION';
  end if;

  update orders
     set assignment_status = v_status,
         updated_at = now()
   where id = o.id;

  update riders
     set duty_status = v_status,
         last_seen_at = now(),
         updated_at = now()
   where id = ps.rider_id;

  update rider_assignment_history
     set status = v_status
   where order_id = o.id
     and rider_id = ps.rider_id
     and status not in ('DELIVERED', 'CANCELLED');

  update rider_portal_sessions set last_seen_at = now() where id = ps.id;

  return jsonb_build_object('ok', true, 'order_id', o.id, 'assignment_status', v_status);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_portal_update_profile(p_portal_token text, p_full_name text, p_phone text, p_whatsapp text, p_photo_url text, p_bike_number text, p_primary_area text, p_email text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare ps rider_portal_sessions%rowtype; r riders%rowtype; s sessions%rowtype; thash text:=encode(digest(trim(p_portal_token),'sha256'),'hex');
begin
  select * into ps from rider_portal_sessions where token_hash=thash and auth_user_id=auth.uid() and revoked_at is null and last_seen_at>now()-interval '30 days';
  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;
  if length(trim(coalesce(p_full_name,'')))<2 or length(trim(coalesce(p_phone,'')))<5 then raise exception 'NAME_AND_PHONE_REQUIRED'; end if;
  update riders set full_name=trim(p_full_name),phone=trim(p_phone),whatsapp=nullif(trim(coalesce(p_whatsapp,'')),''),photo_url=nullif(trim(coalesce(p_photo_url,'')),''),bike_number=nullif(trim(coalesce(p_bike_number,'')),''),primary_area=nullif(trim(coalesce(p_primary_area,'')),''),email=nullif(trim(coalesce(p_email,'')),''),updated_at=now() where id=ps.rider_id returning * into r;
  delete from rider_area_assignments where rider_id=r.id;
  if r.primary_area is not null then insert into rider_area_assignments(rider_id,restaurant_id,area_name) values(r.id,r.restaurant_id,r.primary_area) on conflict do nothing; end if;
  update rider_portal_sessions set last_seen_at=now() where id=ps.id;
  select * into s from sessions where restaurant_id=r.restaurant_id and is_active=true order by created_at desc limit 1;
  return jsonb_build_object('ok',true,'rider_id',r.id,'full_name',r.full_name,'phone',r.phone,'email',r.email,'whatsapp',r.whatsapp,'photo_url',r.photo_url,'bike_number',r.bike_number,'primary_area',r.primary_area,'duty_status',r.duty_status,'avg_rating',rider_avg_rating(r.rating_sum,r.rating_count),'rating_count',r.rating_count,'deliveries_completed_count',r.deliveries_completed_count,'restaurant_id',r.restaurant_id,'restaurant_name',coalesce(s.restaurant_name,r.restaurant_id),'logo_url',s.logo_url,'theme',coalesce(s.theme,'{}'::jsonb));
end $function$;
CREATE OR REPLACE FUNCTION public.rider_portal_verify_delivery_pin(p_portal_token text, p_order_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  ps rider_portal_sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
  pin_row order_delivery_pins%rowtype;
  thash text := encode(digest(trim(p_portal_token),'sha256'),'hex');
  v_pin text := trim(coalesce(p_pin,''));
  v_left int;
begin
  select * into ps
  from rider_portal_sessions
  where token_hash=thash
    and auth_user_id=auth.uid()
    and revoked_at is null
    and last_seen_at>now()-interval '30 days';

  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;
  if v_pin !~ '^[0-9]{5}$' then
    return jsonb_build_object('ok',false,'error','INVALID_VERIFICATION_CODE');
  end if;

  select * into o
  from orders
  where id=p_order_id and assigned_rider_id=ps.rider_id
  for update;

  if not found then raise exception 'ORDER_NOT_ASSIGNED_TO_YOU'; end if;
  if o.fulfillment is distinct from 'delivery' then raise exception 'NOT_DELIVERY_ORDER'; end if;
  if o.assignment_status not in ('ACCEPTED','PICKING_UP','OUT_FOR_DELIVERY') then
    raise exception 'ORDER_NOT_READY_FOR_DELIVERY';
  end if;

  select * into op from order_payments where order_id=o.id;
  if found and op.status<>'VERIFIED' then raise exception 'PAYMENT_NOT_VERIFIED'; end if;

  select * into pin_row
  from order_delivery_pins
  where order_id=o.id and used_at is null and invalidated_at is null
  for update;

  if not found then raise exception 'PIN_NOT_ISSUED'; end if;
  if pin_row.expires_at <= now() then return jsonb_build_object('ok',false,'error','PIN_EXPIRED'); end if;
  if pin_row.attempts >= pin_row.max_attempts then return jsonb_build_object('ok',false,'error','PIN_LOCKED'); end if;

  update order_delivery_pins set attempts=attempts+1 where id=pin_row.id;
  pin_row.attempts := pin_row.attempts + 1;

  if crypt(v_pin,pin_row.pin_hash) <> pin_row.pin_hash then
    perform _payment_audit(o.id,ps.restaurant_id,'DELIVERY_PIN_FAILED',null,null,'rider',auth.uid(),null,null,null);
    v_left := greatest(pin_row.max_attempts - pin_row.attempts, 0);
    return jsonb_build_object(
      'ok',false,
      'error',case when v_left=0 then 'PIN_LOCKED' else 'INVALID_VERIFICATION_CODE' end,
      'attempts_remaining',v_left
    );
  end if;

  -- Correct PIN: consume once and complete the delivery with a timestamp.
  update order_delivery_pins
  set used_at=now(),rider_id=ps.rider_id
  where id=pin_row.id;

  update orders
  set status='served',
      assignment_status='DELIVERED',
      delivered_at=coalesce(delivered_at,now()),
      updated_at=now()
  where id=o.id;

  update riders
  set duty_status='AVAILABLE',
      last_delivered_at=now(),
      last_available_at=now(),
      last_seen_at=now(),
      deliveries_completed_count=deliveries_completed_count+1,
      updated_at=now()
  where id=ps.rider_id;

  update rider_assignment_history
  set status='DELIVERED',completed_at=now()
  where order_id=o.id
    and rider_id=ps.rider_id
    and status not in('DELIVERED','CANCELLED');

  update rider_portal_sessions set last_seen_at=now() where id=ps.id;
  perform _payment_audit(o.id,ps.restaurant_id,'DELIVERY_VERIFIED',null,null,'rider',auth.uid(),null,null,null);
  perform dispatch_waiting_deliveries(ps.restaurant_id,50);

  return jsonb_build_object('ok',true,'order_id',o.id,'message','Delivery Successfully Verified');
end
$function$;
CREATE OR REPLACE FUNCTION public.rider_public_brand(p_restaurant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype;
begin
  select * into s from rider_brand_session(trim(p_restaurant_id));
  if not found or s.id is null then
    return jsonb_build_object('ok', false);
  end if;
  return jsonb_build_object(
    'ok', true,
    'restaurant_id', s.restaurant_id,
    'restaurant_name', s.restaurant_name,
    'logo_url', s.logo_url,
    'theme', coalesce(s.theme, '{}'::jsonb)
  );
end $function$;
CREATE OR REPLACE FUNCTION public.rider_register_with_invite(p_invite_token text, p_full_name text, p_phone text, p_pin text, p_photo_url text DEFAULT NULL::text, p_email text DEFAULT NULL::text, p_whatsapp text DEFAULT NULL::text, p_primary_area text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_inv rider_invitations%rowtype;
  v_row riders%rowtype;
  v_pin text := btrim(coalesce(p_pin, ''));
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Authentication required'; end if;

  select * into v_inv
  from rider_invitations
  where invite_token = btrim(p_invite_token)
  for update;

  if not found then raise exception 'Invalid invite'; end if;
  if v_inv.is_revoked then raise exception 'Invite revoked'; end if;
  if v_inv.used_at is not null then raise exception 'Invite already used'; end if;
  if v_inv.expires_at < now() then raise exception 'Invite expired'; end if;
  if coalesce(btrim(p_full_name), '') = '' then raise exception 'Name required'; end if;
  if coalesce(btrim(p_phone), '') = '' then raise exception 'Phone required'; end if;
  if length(v_pin) < 4 then raise exception 'PIN must be at least 4 digits'; end if;

  insert into riders (
    restaurant_id, full_name, phone, email, whatsapp, photo_url,
    pin_hash, duty_status, primary_area, auth_user_id
  ) values (
    v_inv.restaurant_id,
    btrim(p_full_name),
    btrim(p_phone),
    nullif(btrim(coalesce(p_email, '')), ''),
    nullif(btrim(coalesce(p_whatsapp, '')), ''),
    nullif(btrim(coalesce(p_photo_url, '')), ''),
    extensions.crypt(v_pin, extensions.gen_salt('bf', 8)),
    'OFF_DUTY',
    nullif(btrim(coalesce(p_primary_area, '')), ''),
    v_uid
  )
  returning * into v_row;

  if v_row.primary_area is not null then
    insert into rider_area_assignments (rider_id, restaurant_id, area_name)
    values (v_row.id, v_inv.restaurant_id, v_row.primary_area)
    on conflict (rider_id, area_name) do nothing;
  end if;

  update rider_invitations set
    used_at = now(),
    used_by_rider_id = v_row.id
  where id = v_inv.id;

  return jsonb_build_object(
    'ok', true,
    'rider_id', v_row.id,
    'restaurant_id', v_row.restaurant_id,
    'full_name', v_row.full_name
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_set_availability(p_session_id uuid, p_area_name text, p_available boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if not is_rider_for_session(p_session_id, p_area_name) then
    return false;
  end if;
  return true;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_set_duty_status(p_rider_id uuid, p_duty_status text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if p_duty_status not in('OFF_DUTY','AVAILABLE') then raise exception 'INVALID_DUTY_STATUS'; end if;
  update riders set duty_status=p_duty_status,last_available_at=case when p_duty_status='AVAILABLE' then now() else last_available_at end,last_seen_at=now(),updated_at=now() where id=p_rider_id and is_active=true and duty_status in('OFF_DUTY','AVAILABLE');
  return found;
end $function$;
CREATE OR REPLACE FUNCTION public.rider_update_location(p_order_id uuid, p_lat double precision, p_lng double precision)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare v_row orders%rowtype;
begin
  if p_lat is null or p_lng is null or p_lat < -90 or p_lat > 90 or p_lng < -180 or p_lng > 180 then raise exception 'Invalid GPS'; end if;
  update orders set rider_lat=p_lat,rider_lng=p_lng where id=p_order_id and fulfillment='delivery' and status in ('pending','cooking') and is_rider_for_session(session_id,area_name) returning * into v_row;
  return v_row;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_update_photo(p_rider_id uuid, p_device_token text, p_photo_url text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_rider riders%rowtype;
begin
  select * into v_rider from riders where id = p_rider_id and is_active = true for update;
  if not found then raise exception 'Rider not found'; end if;
  if v_rider.active_device_token is distinct from btrim(coalesce(p_device_token, '')) then
    raise exception 'Logged in on another device';
  end if;
  if coalesce(btrim(p_photo_url), '') = '' then raise exception 'Photo URL required'; end if;

  update riders set
    photo_url = btrim(p_photo_url),
    updated_at = now(),
    last_seen_at = now()
  where id = p_rider_id
  returning * into v_rider;

  return jsonb_build_object('ok', true, 'photo_url', v_rider.photo_url);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rider_validate_device(p_rider_id uuid, p_device_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_rider riders%rowtype;
begin
  select * into v_rider from riders where id = p_rider_id and is_active = true;
  if not found then
    return jsonb_build_object('ok', false, 'reason', 'not_found');
  end if;
  if v_rider.active_device_token is null
     or v_rider.active_device_token is distinct from btrim(coalesce(p_device_token, '')) then
    return jsonb_build_object('ok', false, 'reason', 'device_kicked');
  end if;

  update riders set last_seen_at = now() where id = p_rider_id;

  return jsonb_build_object(
    'ok', true,
    'duty_status', v_rider.duty_status,
    'photo_url', v_rider.photo_url,
    'full_name', v_rider.full_name
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.self_register_restaurant(p_name text, p_pin text, p_phone text, p_plan text DEFAULT 'trial'::text, p_city text DEFAULT NULL::text, p_device_token text DEFAULT ''::text, p_plan_tier text DEFAULT 'growth'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_id text := btrim(lower(regexp_replace(trim(coalesce(p_name, '')), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_phone text := normalize_phone(p_phone);
  v_kind text := case when p_plan = 'paid' then 'paid' else 'trial' end;
  v_tier text := case when lower(coalesce(p_plan_tier, 'growth')) in ('starter', 'growth', 'pro') then lower(p_plan_tier) else 'growth' end;
  v_now timestamptz := now();
  v_trial_days int := 30;
  v_code text;
  v_recovery text;
  v_device text := case when length(trim(coalesce(p_device_token, ''))) >= 16
                        then encode(digest(trim(p_device_token), 'sha256'), 'hex') end;
  v_device_count int;
  v_phone_rate_key text := encode(digest('phone:' || v_phone, 'sha256'), 'hex');
  v_device_rate_key text;
  v_ip text;
  v_ip_rate_key text;
begin
  if length(v_name) < 2 or length(v_name) > 80 or length(v_id) < 2 then raise exception 'INVALID_NAME'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(p_pin)) > 6 then raise exception 'INVALID_PIN'; end if;
  if length(v_phone) < 10 or length(v_phone) > 15 then raise exception 'INVALID_PHONE'; end if;

  -- Rate-limit by phone, stable device token, and gateway-provided client IP.
  if not public._consume_registration_rate_limit(v_phone_rate_key, 5, interval '1 hour') then
    return jsonb_build_object('ok', false, 'code', 'REGISTRATION_RATE_LIMITED');
  end if;

  if v_device is not null then
    v_device_rate_key := encode(digest('device:' || v_device, 'sha256'), 'hex');
    if not public._consume_registration_rate_limit(v_device_rate_key, 10, interval '15 minutes') then
      return jsonb_build_object('ok', false, 'code', 'REGISTRATION_RATE_LIMITED');
    end if;
  end if;

  v_ip := public.rate_limit_client_ip();
  if v_ip is not null and v_ip <> 'unknown' then
    v_ip_rate_key := encode(digest('registration-ip:' || v_ip, 'sha256'), 'hex');
    if not public._consume_registration_rate_limit(v_ip_rate_key, 20, interval '1 hour') then
      return jsonb_build_object('ok', false, 'code', 'REGISTRATION_RATE_LIMITED');
    end if;
  end if;

  -- Keep the existing two-restaurant-per-device protection.
  if exists(select 1 from restaurant_plans where restaurant_id = v_id) then raise exception 'RESTAURANT_EXISTS'; end if;
  if exists(select 1 from restaurant_plans where normalize_phone(contact_phone) = v_phone) then raise exception 'PHONE_ALREADY_REGISTERED'; end if;
  if exists(
    select 1 from restaurant_plans
    where extensions.similarity(btrim(lower(regexp_replace(coalesce(restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-'), v_id) >= 0.6
  ) then raise exception 'NAME_TOO_SIMILAR'; end if;
  if v_device is not null then
    select count(*) into v_device_count from restaurant_plans where device_hash = v_device;
    if v_device_count >= 2 then raise exception 'DEVICE_LIMIT'; end if;
  end if;

  select greatest(coalesce(nullif(value, '')::int, 30), 1)
  into v_trial_days from app_settings where key = 'default_trial_days';

  v_code := 'TO-' || upper(substr(encode(gen_random_bytes(5), 'hex'), 1, 8));
  v_recovery := 'RC-' || upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 12));

  insert into restaurant_plans(
    restaurant_id, restaurant_name, plan_status, plan_tier, trial_ends_at, billing_cycle, activated_at,
    activation_required, initial_pin_hash, contact_phone, city, registered_via, recovery_hash,
    device_hash, notes
  ) values(
    v_id, v_name, 'trial', v_tier, v_now + make_interval(days => coalesce(v_trial_days, 30)), 'month', v_now,
    true, crypt(trim(p_pin), gen_salt('bf', 10)), trim(p_phone), nullif(trim(coalesce(p_city, '')), ''),
    'self', encode(digest(v_recovery, 'sha256'), 'hex'), v_device,
    case when v_kind = 'paid' then 'Paid tier selected (' || v_tier || '): complete payment via Subscription screen' end
  );

  insert into activation_codes(code, is_used, is_revoked, restaurant_id, assigned_at)
  values(v_code, false, false, v_id, v_now);

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('self_register', v_id, 'success', jsonb_build_object('plan', v_kind, 'plan_tier', v_tier, 'phone_last4', right(v_phone, 4)));

  delete from public.registration_rate_limits where updated_at < now() - interval '2 days';

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_id,
    'restaurant_name', v_name,
    'plan', v_kind,
    'plan_tier', v_tier,
    'activation_code', v_code,
    'recovery_code', v_recovery
  );
exception when unique_violation then
  raise exception 'RESTAURANT_EXISTS';
end;
$function$;
CREATE OR REPLACE FUNCTION public.set_restaurant_plan_secure(p_admin_key text, p_restaurant_id text, p_plan_type text, p_days integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$

DECLARE

  v_now timestamptz := pg_catalog.now();

  v_due_date timestamptz;
  v_grace_until timestamptz;

  v_status text := 'active';

  v_clean_rest_id text;

  v_result json;

BEGIN

  -- ----------------------------------------------------------
  -- Admin authentication
  -- ----------------------------------------------------------

  IF NOT public.verify_admin_key(p_admin_key)
  THEN

    RAISE EXCEPTION
      'Unauthorized: Invalid Admin Security Key';

  END IF;


  -- ----------------------------------------------------------
  -- Restaurant ID validation
  -- ----------------------------------------------------------

  v_clean_rest_id :=
    pg_catalog.trim(p_restaurant_id);


  IF v_clean_rest_id IS NULL
     OR v_clean_rest_id = ''
  THEN

    RAISE EXCEPTION
      'Invalid Parameter: Restaurant ID cannot be empty';

  END IF;


  -- ----------------------------------------------------------
  -- Plan validation
  -- ----------------------------------------------------------

  IF p_plan_type NOT IN (
    'trial',
    'monthly',
    'yearly',
    'complimentary',
    'sold_out'
  )
  THEN

    RAISE EXCEPTION
      'Invalid Parameter: Invalid plan type';

  END IF;


  -- ----------------------------------------------------------
  -- Days validation
  -- ----------------------------------------------------------

  IF p_plan_type != 'sold_out'
     AND (
       p_days IS NULL
       OR p_days <= 0
       OR p_days > 3650
     )
  THEN

    RAISE EXCEPTION
      'Invalid Parameter: Days must be between 1 and 3650';

  END IF;


  -- ----------------------------------------------------------
  -- Calculate plan dates
  -- ----------------------------------------------------------

  IF p_plan_type = 'sold_out'
  THEN

    v_due_date :=
      v_now - interval '11 days';

    v_grace_until :=
      v_now - interval '1 day';

    v_status :=
      'sold_out';

  ELSE

    v_due_date :=
      v_now + (p_days || ' days')::interval;

    v_grace_until :=
      v_due_date + interval '10 days';

    v_status :=
      'active';

  END IF;


  -- ----------------------------------------------------------
  -- Insert / Update
  -- ----------------------------------------------------------

  INSERT INTO public.restaurant_plans (
    restaurant_id,
    plan_type,
    status,
    due_date,
    grace_until,
    updated_at
  )

  VALUES (
    v_clean_rest_id,
    p_plan_type,
    v_status,
    v_due_date,
    v_grace_until,
    v_now
  )

  ON CONFLICT (restaurant_id)
  DO UPDATE SET

    plan_type =
      EXCLUDED.plan_type,

    status =
      EXCLUDED.status,

    due_date =
      EXCLUDED.due_date,

    grace_until =
      EXCLUDED.grace_until,

    updated_at =
      EXCLUDED.updated_at;


  -- ----------------------------------------------------------
  -- Return result
  -- ----------------------------------------------------------

  SELECT pg_catalog.json_build_object(

    'success', true,

    'restaurant_id',
    v_clean_rest_id,

    'plan_type',
    p_plan_type,

    'status',
    v_status,

    'due_date',
    v_due_date

  )
  INTO v_result;


  RETURN v_result;

END;

$function$;
CREATE OR REPLACE FUNCTION public.set_session_default_branch()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  if new.branch_id is null then
    select branch_id into new.branch_id from sessions where restaurant_id=new.restaurant_id order by created_at desc limit 1;
    if new.branch_id is null then
      select id into new.branch_id from restaurant_branches where restaurant_id=new.restaurant_id and is_default=true and is_active=true order by created_at limit 1;
    end if;
  end if;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_change_pin(p_session_id uuid, p_tab_secret text, p_current_pin text, p_new_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare v_uid uuid:=auth.uid(); v_session sessions%rowtype; v_access staff_access%rowtype;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_tab_secret,'')))<16 then raise exception 'Tab session missing'; end if;
  if length(trim(coalesce(p_current_pin,'')))<4 or length(trim(coalesce(p_new_pin,'')))<4 or length(trim(coalesce(p_new_pin,'')))>32 then raise exception 'Invalid PIN'; end if;
  select * into v_session from sessions where id=p_session_id and is_active=true for update;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;
  select * into v_access from staff_access where session_id=p_session_id and user_id=v_uid and tab_secret=p_tab_secret;
  if not found then raise exception 'NOT_AUTHORIZED'; end if;
  if v_session.pin_hash is null or crypt(p_current_pin,v_session.pin_hash)<>v_session.pin_hash then raise exception 'INVALID_CURRENT_PIN'; end if;
  perform set_config('table_order.allow_security_update','on',true);
  update sessions set pin_hash=crypt(trim(p_new_pin),gen_salt('bf',10)) where restaurant_id=v_session.restaurant_id;
  return jsonb_build_object('ok',true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_close_shift(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare uid uuid:=auth.uid(); a staff_access%rowtype; s sessions%rowtype;
begin
  if uid is null then raise exception 'Authentication required'; end if;
  select * into a from staff_access where session_id=p_session_id and user_id=uid and tab_secret=p_tab_secret;
  if not found then select * into a from staff_access where session_id=p_session_id and user_id=uid; end if;
  if not found then raise exception 'NOT_STAFF_FOR_SESSION'; end if;
  select * into s from sessions where id=p_session_id for update; if not found then raise exception 'SESSION_NOT_FOUND'; end if;
  update sessions set is_active=false,closed_at=now(),last_seen_at=now() where id=p_session_id;
  delete from staff_access where session_id=p_session_id;
  return jsonb_build_object('ok',true,'session_id',p_session_id);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_create_rider(p_session_id uuid, p_tab_secret text, p_full_name text, p_phone text, p_pin text, p_photo_url text DEFAULT NULL::text, p_email text DEFAULT NULL::text, p_whatsapp text DEFAULT NULL::text, p_primary_area text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE
  s sessions%ROWTYPE;
  r riders%ROWTYPE;
  link rider_portal_links%ROWTYPE;
  token text;
BEGIN

  -- Staff session verify
  s := assert_staff_for_session(
    p_session_id,
    p_tab_secret
  );

  -- Basic validation
  IF nullif(trim(coalesce(p_full_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'RIDER_NAME_REQUIRED';
  END IF;

  IF nullif(trim(coalesce(p_phone, '')), '') IS NULL THEN
    RAISE EXCEPTION 'RIDER_PHONE_REQUIRED';
  END IF;

  IF p_pin IS NULL OR p_pin !~ '^[0-9]{4,}$' THEN
    RAISE EXCEPTION 'PIN_MUST_BE_AT_LEAST_4_DIGITS';
  END IF;

  -- Create rider
  INSERT INTO riders (
    restaurant_id,
    full_name,
    phone,
    pin_hash,
    photo_url,
    email,
    whatsapp,
    primary_area,
    duty_status
  )
  VALUES (
    s.restaurant_id,
    trim(p_full_name),
    trim(p_phone),
    crypt(
      trim(p_pin),
      gen_salt('bf'::text)
    ),
    nullif(trim(coalesce(p_photo_url, '')), ''),
    nullif(trim(coalesce(p_email, '')), ''),
    nullif(trim(coalesce(p_whatsapp, '')), ''),
    nullif(trim(coalesce(p_primary_area, '')), ''),
    'OFF_DUTY'
  )
  RETURNING * INTO r;

  -- Generate permanent rider portal token
  token := encode(
    gen_random_bytes(24),
    'hex'
  );

  -- Create permanent portal link
  INSERT INTO rider_portal_links (
    rider_id,
    restaurant_id,
    link_token,
    is_revoked
  )
  VALUES (
    r.id,
    s.restaurant_id,
    token,
    false
  )
  RETURNING * INTO link;

  -- Assign primary area
  IF r.primary_area IS NOT NULL THEN

    INSERT INTO rider_area_assignments (
      rider_id,
      restaurant_id,
      area_name
    )
    VALUES (
      r.id,
      s.restaurant_id,
      r.primary_area
    )
    ON CONFLICT DO NOTHING;

  END IF;

  -- Return only safe rider information.
  -- PIN/hash is NEVER returned.
  RETURN jsonb_build_object(
    'ok', true,
    'rider_id', r.id,
    'full_name', r.full_name,
    'phone', r.phone,
    'whatsapp', r.whatsapp,
    'email', r.email,
    'primary_area', r.primary_area,
    'link_token', link.link_token
  );

END;
$function$;
CREATE OR REPLACE FUNCTION public.staff_create_rider_invite(p_session_id uuid, p_tab_secret text, p_note text DEFAULT NULL::text, p_expires_hours integer DEFAULT 168)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session sessions%rowtype;
  v_inv rider_invitations%rowtype;
  v_hours int;
begin
  v_session := assert_staff_for_session(p_session_id, p_tab_secret);
  v_hours := greatest(1, least(coalesce(p_expires_hours, 168), 720));

  insert into rider_invitations (restaurant_id, created_by_session_id, note, expires_at)
  values (
    v_session.restaurant_id,
    v_session.id,
    nullif(btrim(coalesce(p_note, '')), ''),
    now() + (v_hours::text || ' hours')::interval
  )
  returning * into v_inv;

  return jsonb_build_object(
    'id', v_inv.id,
    'invite_token', v_inv.invite_token,
    'restaurant_id', v_inv.restaurant_id,
    'expires_at', v_inv.expires_at,
    'note', v_inv.note
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_deactivate_rider(p_session_id uuid, p_tab_secret text, p_rider_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  update riders set is_active=false,duty_status='OFF_DUTY',updated_at=now() where id=p_rider_id and restaurant_id=s.restaurant_id;
  update rider_portal_links set is_revoked=true,revoked_at=now() where rider_id=p_rider_id and is_revoked=false;
  update rider_portal_sessions set revoked_at=now() where rider_id=p_rider_id and revoked_at is null;
  return found;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_delete_payment_method(p_session_id uuid, p_tab_secret text, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s sessions%rowtype;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  delete from restaurant_payment_methods where id=p_id and restaurant_id=s.restaurant_id;
  if not found then raise exception 'PAYMENT_METHOD_NOT_FOUND'; end if;
  return jsonb_build_object('ok',true);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_delete_rider_link(p_session_id uuid, p_tab_secret text, p_rider_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  update rider_portal_links set is_revoked=true,revoked_at=now() where rider_id=p_rider_id and restaurant_id=s.restaurant_id and is_revoked=false;
  if not found then
    update rider_portal_sessions set revoked_at=now() where rider_id=p_rider_id and restaurant_id=s.restaurant_id and revoked_at is null;
    return found;
  end if;
  update rider_portal_sessions set revoked_at=now() where rider_id=p_rider_id and restaurant_id=s.restaurant_id and revoked_at is null;
  return true;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_get_delivery_pin(p_session_id uuid, p_tab_secret text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s sessions%rowtype; o orders%rowtype;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  select * into o from orders where id=p_order_id;
  if not found or not exists(select 1 from sessions se where se.id=o.session_id and se.restaurant_id=s.restaurant_id) then
    raise exception 'ORDER_NOT_FOUND';
  end if;
  if o.fulfillment is distinct from 'delivery' then raise exception 'NOT_DELIVERY_ORDER'; end if;
  return jsonb_build_object('ok',true,'order_id',o.id,'delivery_verification',
    case when o.assignment_status='DELIVERED' then 'DELIVERED' else 'PENDING' end) || _pin_view(o.id);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_heartbeat(p_session_id uuid, p_tab_secret text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  update staff_access set last_seen_at=now() where session_id=p_session_id and user_id=auth.uid() and tab_secret=p_tab_secret;
  if not found then return false; end if;
  update sessions set last_seen_at=now() where id=p_session_id and is_active=true;
  return true;
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_issue_delivery_pin(p_session_id uuid, p_tab_secret text, p_order_id uuid, p_regenerate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s sessions%rowtype; o orders%rowtype; op order_payments%rowtype; uid uuid := auth.uid(); v_pin text;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  select * into o from orders where id=p_order_id for update;
  if not found or not exists(select 1 from sessions se where se.id=o.session_id and se.restaurant_id=s.restaurant_id) then
    raise exception 'ORDER_NOT_FOUND';
  end if;
  if o.fulfillment is distinct from 'delivery' then raise exception 'NOT_DELIVERY_ORDER'; end if;
  select * into op from order_payments where order_id=o.id;
  if found and op.status<>'VERIFIED' then raise exception 'PAYMENT_NOT_VERIFIED'; end if;
  if exists(select 1 from order_delivery_pins where order_id=o.id and used_at is not null) then
    raise exception 'DELIVERY_ALREADY_VERIFIED';
  end if;
  if exists(select 1 from order_delivery_pins where order_id=o.id and used_at is null and invalidated_at is null)
     and not coalesce(p_regenerate,false) then
    raise exception 'PIN_ALREADY_ISSUED';
  end if;
  v_pin := _issue_delivery_pin(o.id,s.restaurant_id,uid);
  return jsonb_build_object('ok',true,'order_id',o.id,'delivery_pin',v_pin,'expires_in_minutes',120);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_link_invite_to_rider(p_session_id uuid, p_tab_secret text, p_invite_token text, p_rider_id uuid)
 RETURNS TABLE(success boolean, message text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_invitation_id uuid;
begin
  select id into v_invitation_id
  from rider_invitations
  where invite_token = p_invite_token
    and is_revoked = false
  limit 1;

  if v_invitation_id is null then
    return query select false::boolean, 'Invite not found'::text;
    return;
  end if;

  update rider_invitations
  set rider_id_assigned = p_rider_id
  where id = v_invitation_id;

  return query select true::boolean, 'Linked successfully'::text;

exception when others then
  return query select false::boolean, 'Link failed: ' || sqlerrm;
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_list_branches(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype;
b jsonb;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'branch_name',x.branch_name,'area',x.area,'address',x.address,'phone',x.phone,'is_default',x.is_default,'is_active',x.is_active) order by x.is_default desc,x.branch_name),'[]'::jsonb)
  into b from restaurant_branches x where x.restaurant_id=s.restaurant_id and x.is_active=true;
  return b;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_list_payment_claims(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s sessions%rowtype; result jsonb;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  select coalesce(jsonb_agg(jsonb_build_object('order_id',op.order_id,'table_id',o.table_id,'fulfillment',o.fulfillment,
    'customer_name',o.customer_name,'amount',op.amount,'method_name',op.method_name,'method_code',op.method_code,
    'status',op.status,'claim_count',op.claim_count,'claimed_at',op.claimed_at,'verified_at',op.verified_at,
    'rejection_reason',op.rejection_reason) order by op.claimed_at desc nulls last),'[]'::jsonb)
    into result
    from order_payments op join orders o on o.id=op.order_id
    where op.restaurant_id=s.restaurant_id and op.updated_at > now()-interval '24 hours';
  return result;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_list_payment_methods(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s sessions%rowtype; result jsonb;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'method_code',m.method_code,'display_name',m.display_name,
    'account_title',m.account_title,'account_number',m.account_number,'qr_url',m.qr_url,'instructions',m.instructions,
    'is_enabled',m.is_enabled,'sort_order',m.sort_order) order by m.sort_order,m.created_at),'[]'::jsonb)
    into result from restaurant_payment_methods m where m.restaurant_id=s.restaurant_id;
  return result;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_list_rider_invites(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session sessions%rowtype;
  v_rows jsonb;
begin
  v_session := assert_staff_for_session(p_session_id, p_tab_secret);

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', i.id,
    'invite_token', i.invite_token,
    'note', i.note,
    'expires_at', i.expires_at,
    'used_at', i.used_at,
    'is_revoked', i.is_revoked,
    'created_at', i.created_at
  ) order by i.created_at desc), '[]'::jsonb)
  into v_rows
  from rider_invitations i
  where i.restaurant_id = v_session.restaurant_id
    and i.created_at > now() - interval '30 days';

  return v_rows;
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_list_riders(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype; rows jsonb;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',r.id,'full_name',r.full_name,'phone',r.phone,'email',r.email,'whatsapp',r.whatsapp,'photo_url',r.photo_url,'bike_number',r.bike_number,
    'duty_status',r.duty_status,'is_active',r.is_active,'primary_area',r.primary_area,'deliveries_completed_count',r.deliveries_completed_count,
    'avg_rating',rider_avg_rating(r.rating_sum,r.rating_count),'rating_count',r.rating_count,
    'link_token',l.link_token,'link_revoked',coalesce(l.is_revoked,true)
  ) order by r.created_at),'[]'::jsonb) into rows
  from riders r left join lateral(select * from rider_portal_links x where x.rider_id=r.id and x.is_revoked=false order by x.created_at desc limit 1) l on true
  where r.restaurant_id=s.restaurant_id and r.is_active=true;
  return rows;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_login(p_restaurant_name text, p_pin text, p_activation_code text DEFAULT ''::text, p_tab_secret text DEFAULT ''::text, p_silent boolean DEFAULT false, p_device_token text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_ip text := public.rate_limit_client_ip();
  v_uid_bucket text;
  v_ip_bucket text;
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if length(v_slug) < 2 or length(v_slug) > 80 then
    raise exception 'INVALID_RESTAURANT';
  end if;

  v_uid_bucket := 'staff-pin:uid:' || encode(digest(v_slug || ':' || v_uid::text, 'sha256'), 'hex');
  v_ip_bucket := case
    when v_ip is null or v_ip = 'unknown' then null
    else 'staff-pin:ip:' || encode(digest(v_slug || ':' || v_ip, 'sha256'), 'hex')
  end;

  if public.rate_limit_blocked(v_uid_bucket)
     or (v_ip_bucket is not null and public.rate_limit_blocked(v_ip_bucket)) then
    raise exception 'STAFF_LOGIN_TEMPORARILY_BLOCKED';
  end if;

  begin
    v_result := public._staff_login_unratelimited(
      p_restaurant_name, p_pin, p_activation_code, p_tab_secret, p_silent, p_device_token
    );
  exception when others then
    if sqlerrm = 'INVALID_PIN' then
      -- Per-user: 5 failures / 15 minutes.
      perform public.rate_limit_record_failure(v_uid_bucket, 5, 900, 900);
      -- Per restaurant + IP: 30 failures / 15 minutes.
      -- The restaurant slug is included so one venue cannot block another.
      if v_ip_bucket is not null then
        perform public.rate_limit_record_failure(v_ip_bucket, 30, 900, 900);
      end if;
    end if;
    raise;
  end;

  -- Clear only the successful user's bucket. Do not clear the shared IP bucket.
  delete from public.rate_limit_counters where bucket_key = v_uid_bucket;
  return v_result;
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_login_impl(p_restaurant_name text, p_pin text, p_activation_code text DEFAULT ''::text, p_tab_secret text DEFAULT ''::text, p_silent boolean DEFAULT false, p_device_token text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name,''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_restaurant_id text;
  v_active sessions%rowtype;
  v_old sessions%rowtype;
  v_new sessions%rowtype;
  v_access staff_access%rowtype;
  v_code activation_codes%rowtype;
  v_plan restaurant_plans%rowtype;
  v_plan_json jsonb;
  v_pay jsonb;
  v_now timestamptz := now();
  v_device_hash text := case when length(trim(coalesce(p_device_token,''))) >= 16
                             then encode(digest(trim(p_device_token),'sha256'),'hex') end;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_pin,''))) < 4 or length(trim(coalesce(p_pin,''))) > 32 then raise exception 'INVALID_PIN'; end if;
  if length(v_slug) < 2 or length(v_slug) > 80 then raise exception 'INVALID_RESTAURANT'; end if;
  if length(trim(coalesce(p_tab_secret,''))) < 16 then raise exception 'Tab session missing'; end if;

  -- 1) Plan lookup: exact id first, then normalised name.
  select * into v_plan from restaurant_plans where restaurant_id = v_slug;
  if not found then
    select * into v_plan from restaurant_plans
    where btrim(lower(regexp_replace(coalesce(restaurant_name,''), '[^a-zA-Z0-9]+', '-', 'g')), '-') = v_slug
    order by created_at desc
    limit 1;
  end if;
  if not found then raise exception 'RESTAURANT_NOT_PROVISIONED'; end if;
  v_restaurant_id := v_plan.restaurant_id;

  v_plan_json := ensure_restaurant_plan_access(v_restaurant_id, p_restaurant_name);
  select * into v_plan from restaurant_plans where restaurant_id = v_restaurant_id;
  v_pay := list_active_payment_accounts();

  -- 1b) Self-registered restaurant on a NEW device: recovery code is required.
  --     (First activation uses the auto activation code, so it is skipped here.)
  if v_plan.registered_via = 'self' and v_plan.activation_required = false
     and (v_device_hash is null or v_plan.device_hash is distinct from v_device_hash) then
    if v_plan.recovery_hash is null
       or encode(digest(upper(trim(coalesce(p_activation_code,''))),'sha256'),'hex') <> v_plan.recovery_hash then
      raise exception 'NEW_DEVICE_RECOVERY_CODE_REQUIRED';
    end if;
  end if;

  -- 2) A session is already live for this restaurant: PIN + resume or takeover rule.
  select * into v_active from sessions
  where restaurant_id = v_restaurant_id and is_active = true
  order by created_at desc limit 1 for update;
  if found then
    if v_active.pin_hash is null or crypt(p_pin, v_active.pin_hash) <> v_active.pin_hash then raise exception 'INVALID_PIN'; end if;
    select * into v_access from staff_access where session_id = v_active.id;
    if found and v_access.user_id = v_uid and v_access.tab_secret = p_tab_secret then
      update staff_access set last_seen_at = v_now where session_id = v_active.id;
      update sessions set last_seen_at = v_now where id = v_active.id;
      if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
      return jsonb_build_object('ok',true,'session',to_jsonb(v_active)-'pin_hash','resumed',true,'plan',v_plan_json,'payment_accounts',v_pay);
    end if;
    if p_silent then return jsonb_build_object('ok',false,'code','SILENT_RESUME_FAILED'); end if;
    if found and v_access.last_seen_at > v_now - interval '45 seconds' then raise exception 'RESTAURANT_ALREADY_ACTIVE'; end if;
    update staff_access set user_id = v_uid, tab_secret = p_tab_secret, last_seen_at = v_now where session_id = v_active.id;
    if not found then insert into staff_access(session_id,user_id,tab_secret,last_seen_at) values(v_active.id,v_uid,p_tab_secret,v_now); end if;
    update sessions set last_seen_at = v_now where id = v_active.id;
    select * into v_active from sessions where id = v_active.id;
    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok',true,'session',to_jsonb(v_active)-'pin_hash','resumed',true,'plan',v_plan_json,'payment_accounts',v_pay);
  end if;

  -- 3) Earlier shift existed: new shift with the same PIN (no code needed).
  select * into v_old from sessions where restaurant_id = v_restaurant_id order by created_at desc limit 1;
  if found then
    if v_old.pin_hash is null or crypt(p_pin, v_old.pin_hash) <> v_old.pin_hash then raise exception 'INVALID_PIN'; end if;
    insert into sessions(
      restaurant_id,restaurant_name,pin_hash,qr_secret,rider_secret,is_active,
      shift_started_at,last_seen_at,logo_url,theme,tax_percent,tax_label
    ) values(
      v_restaurant_id, v_plan.restaurant_name, v_old.pin_hash,
      coalesce(nullif(trim(v_old.qr_secret),''), encode(gen_random_bytes(16),'hex')),
      coalesce(nullif(trim(v_old.rider_secret),''), encode(gen_random_bytes(24),'hex')),
      true, v_now, v_now, v_old.logo_url, coalesce(v_old.theme,'{}'::jsonb),
      coalesce(v_old.tax_percent,0), coalesce(nullif(v_old.tax_label,''),'Tax')
    ) returning * into v_new;
    insert into staff_access(session_id,user_id,tab_secret,last_seen_at) values(v_new.id,v_uid,p_tab_secret,v_now);
    insert into menu_items(session_id,category,name,price,description,photo_url,is_available,sort_order,translations)
      select v_new.id,category,name,price,description,photo_url,is_available,sort_order,translations
      from menu_items where session_id = v_old.id;
    begin
      insert into delivery_areas(session_id,name,charge) select v_new.id,name,charge from delivery_areas where session_id = v_old.id;
    exception when others then null;
    end;
    begin
      insert into deals(session_id,name,description,price,original_price,photo_url,is_active,valid_from,valid_until,mood_tags,sort_order)
        select v_new.id,name,description,price,original_price,photo_url,is_active,valid_from,valid_until,mood_tags,sort_order
        from deals where session_id = v_old.id;
    exception when others then null;
    end;
    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok',true,'session',to_jsonb(v_new)-'pin_hash','new_shift',true,'plan',v_plan_json,'payment_accounts',v_pay);
  end if;

  -- 4) First ever login for an admin-provisioned restaurant: activation code is required.
  if length(trim(coalesce(p_activation_code,''))) < 4 then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  select * into v_code from activation_codes
  where upper(trim(code)) = upper(trim(p_activation_code))
    and is_used = false
    and coalesce(is_revoked,false) = false
    and (restaurant_id is null or restaurant_id = v_restaurant_id)
  for update;
  if not found then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  if v_plan.initial_pin_hash is null or crypt(p_pin, v_plan.initial_pin_hash) <> v_plan.initial_pin_hash then raise exception 'INVALID_PIN'; end if;

  insert into sessions(
    restaurant_id,restaurant_name,pin_hash,qr_secret,rider_secret,is_active,
    shift_started_at,last_seen_at,tax_percent,tax_label
  ) values(
    v_restaurant_id, v_plan.restaurant_name, v_plan.initial_pin_hash,
    encode(gen_random_bytes(16),'hex'), encode(gen_random_bytes(24),'hex'),
    true, v_now, v_now, 0, 'Tax'
  ) returning * into v_new;

  update activation_codes set is_used = true, used_by = v_restaurant_id, used_at = v_now where id = v_code.id;

  update restaurant_plans
  set activation_required = false, initial_pin_hash = null, device_hash = coalesce(v_device_hash, device_hash), updated_at = v_now
  where restaurant_id = v_restaurant_id;

  insert into staff_access(session_id,user_id,tab_secret,last_seen_at) values(v_new.id,v_uid,p_tab_secret,v_now);

  return jsonb_build_object('ok',true,'session',to_jsonb(v_new)-'pin_hash','new_restaurant',true,'plan',v_plan_json,'payment_accounts',v_pay);
exception when unique_violation then
  raise exception 'RESTAURANT_ALREADY_ACTIVE';
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_logout(p_session_id uuid, p_tab_secret text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  delete from staff_access
  where session_id = p_session_id
    and user_id = auth.uid()
    and tab_secret = p_tab_secret;
  return found;
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_loyalty_config(p_session_id uuid, p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_session sessions%rowtype;
begin
  select s.* into v_session
  from sessions s
  join staff_access a on a.session_id = s.id
  where s.id = p_session_id
    and s.is_active = true
    and a.user_id = v_uid
    and a.tab_secret = p_tab_secret;
  if not found then raise exception 'NOT_AUTHORIZED'; end if;
  return coalesce(v_session.theme->'loyalty', '{}'::jsonb);
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_mark_order_paid(p_session_id uuid, p_tab_secret text, p_order_id uuid, p_payment_method text DEFAULT 'CASH'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
  v_uid uuid := auth.uid();
  v_method text := upper(trim(coalesce(p_payment_method, '')));
  v_previous_status text;
begin
  s := assert_staff_for_session(p_session_id, p_tab_secret);

  if v_method <> 'CASH' then
    raise exception 'CASH_METHOD_REQUIRED_USE_QR_VERIFICATION';
  end if;

  select * into o
  from orders
  where id = p_order_id and session_id = p_session_id
  for update;

  if not found then
    raise exception 'ORDER_NOT_FOUND';
  end if;
  if o.status <> 'served' then
    raise exception 'ORDER_NOT_SERVED';
  end if;
  if o.status = 'cancelled' then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into op
  from order_payments
  where order_id = o.id
  for update;

  if o.paid_at is not null then
    return jsonb_build_object('ok', true, 'status', 'PAID', 'already_paid', true);
  end if;

  if found and op.status = 'PAYMENT_CLAIMED' then
    raise exception 'QR_PAYMENT_REVIEW_PENDING';
  end if;

  if found and op.status = 'VERIFIED' then
    update orders
    set paid_at = coalesce(paid_at, op.verified_at, now()),
        payment_status = 'paid',
        payment_method = lower(op.method_code),
        updated_at = now()
    where id = o.id;

    return jsonb_build_object('ok', true, 'status', 'PAID', 'method', op.method_code);
  end if;

  v_previous_status := case when found then op.status else null end;

  if found then
    update order_payments
    set method_code = 'CASH',
        method_name = 'Cash',
        amount = o.total,
        status = 'VERIFIED',
        verified_by = v_uid,
        verified_at = now(),
        rejected_at = null,
        rejection_reason = null,
        updated_at = now()
    where id = op.id;
  else
    insert into order_payments (
      order_id, session_id, restaurant_id, method_code, method_name,
      amount, status, verified_by, verified_at
    ) values (
      o.id, o.session_id, s.restaurant_id, 'CASH', 'Cash',
      o.total, 'VERIFIED', v_uid, now()
    );
  end if;

  perform _payment_audit(
    o.id, s.restaurant_id, 'CASH_RECEIVED',
    v_previous_status, 'VERIFIED', 'staff', v_uid,
    o.total, 'CASH', null
  );

  update orders
  set paid_at = now(),
      payment_status = 'paid',
      payment_method = 'cash',
      updated_at = now()
  where id = o.id;

  return jsonb_build_object('ok', true, 'order_id', o.id, 'status', 'PAID', 'method', 'CASH');
end
$function$;
CREATE OR REPLACE FUNCTION public.staff_regenerate_rider_link(p_session_id uuid, p_tab_secret text, p_rider_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype; r riders%rowtype; l rider_portal_links%rowtype;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  select * into r from riders where id=p_rider_id and restaurant_id=s.restaurant_id and is_active=true;
  if not found then raise exception 'RIDER_NOT_FOUND'; end if;
  update rider_portal_links set is_revoked=true,revoked_at=now() where rider_id=r.id and is_revoked=false;
  update rider_portal_sessions set revoked_at=now() where rider_id=r.id and revoked_at is null;
  insert into rider_portal_links(restaurant_id,rider_id) values(s.restaurant_id,r.id) returning * into l;
  return jsonb_build_object('ok',true,'link_token',l.link_token);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_request_branch(p_session_id uuid, p_tab_secret text, p_branch_name text, p_address text DEFAULT ''::text, p_area text DEFAULT ''::text, p_phone text DEFAULT ''::text, p_notes text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  s sessions%rowtype;
  v_req_id uuid;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  if length(trim(coalesce(p_branch_name,'')))<2 then raise exception 'BRANCH_NAME_REQUIRED'; end if;
  if exists(select 1 from restaurant_branches where restaurant_id=s.restaurant_id and lower(branch_name)=lower(trim(p_branch_name)) and is_active=true) then raise exception 'BRANCH_ALREADY_EXISTS'; end if;
  insert into branch_requests(restaurant_id,requested_by_session_id,branch_name,address,area,phone,notes)
  values(s.restaurant_id,s.id,trim(p_branch_name),nullif(trim(p_address),''),nullif(trim(p_area),''),nullif(trim(p_phone),''),nullif(trim(p_notes),''))
  returning id into v_req_id;
  return jsonb_build_object('ok',true,'request_id',v_req_id);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_resume(p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_access staff_access%rowtype;
  v_session sessions%rowtype;
  v_plan jsonb;
begin
  if v_uid is null or length(trim(coalesce(p_tab_secret,'')))<16 then return jsonb_build_object('ok',false); end if;
  select * into v_access from staff_access where user_id=v_uid and tab_secret=p_tab_secret limit 1;
  if not found then return jsonb_build_object('ok',false); end if;
  select * into v_session from sessions where id=v_access.session_id and is_active=true;
  if not found then delete from staff_access where id=v_access.id; return jsonb_build_object('ok',false); end if;
  update staff_access set last_seen_at=now() where id=v_access.id;
  update sessions set last_seen_at=now() where id=v_session.id;
  v_plan := ensure_restaurant_plan_access(v_session.restaurant_id,v_session.restaurant_name);
  select * into v_session from sessions where id=v_session.id;
  return jsonb_build_object('ok',true,'session',to_jsonb(v_session)-'pin_hash','plan',v_plan,'payment_accounts',coalesce(list_active_payment_accounts(),'[]'::jsonb));
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_review_payment(p_session_id uuid, p_tab_secret text, p_order_id uuid, p_decision text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
  uid uuid := auth.uid();
  v_reason text := nullif(trim(coalesce(p_reason,'')),'');
  v_pin text := null;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  if p_decision not in ('VERIFY','REJECT') then raise exception 'INVALID_DECISION'; end if;

  select * into o from orders where id=p_order_id for update;
  if not found or not exists(
    select 1 from sessions se where se.id=o.session_id and se.restaurant_id=s.restaurant_id
  ) then
    raise exception 'ORDER_NOT_FOUND';
  end if;

  if o.status='cancelled' or (o.fulfillment='delivery' and o.status='served') then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into op from order_payments where order_id=o.id for update;
  if not found then raise exception 'PAYMENT_NOT_FOUND'; end if;
  if op.status='VERIFIED' then raise exception 'PAYMENT_ALREADY_VERIFIED'; end if;
  if op.status<>'PAYMENT_CLAIMED' then raise exception 'PAYMENT_NOT_CLAIMED'; end if;

  if p_decision='VERIFY' then
    update order_payments set
      status='VERIFIED',verified_by=uid,verified_at=now(),
      rejected_at=null,rejection_reason=null,updated_at=now()
    where id=op.id;

    update orders set
      payment_status='paid',
      payment_method=lower(op.method_code),
      paid_at=coalesce(paid_at, now()),
      updated_at=now()
    where id=o.id;

    perform _payment_audit(
      o.id,s.restaurant_id,'PAYMENT_VERIFIED',op.status,'VERIFIED',
      'staff',uid,op.amount,op.method_code,null
    );

    if o.fulfillment='delivery' then
      v_pin := _issue_delivery_pin(o.id,s.restaurant_id,uid);
    end if;
    return jsonb_build_object(
      'ok',true,'order_id',o.id,'status','VERIFIED','delivery_pin',v_pin
    );
  end if;

  if v_reason is null or length(v_reason)<3 or length(v_reason)>300 then
    raise exception 'REJECTION_REASON_REQUIRED';
  end if;

  update order_payments set
    status='REJECTED',rejected_at=now(),rejection_reason=v_reason,updated_at=now()
  where id=op.id;

  perform _payment_audit(
    o.id,s.restaurant_id,'PAYMENT_REJECTED',op.status,'REJECTED',
    'staff',uid,op.amount,op.method_code,v_reason
  );
  return jsonb_build_object('ok',true,'order_id',o.id,'status','REJECTED');
end
$function$;
CREATE OR REPLACE FUNCTION public.staff_revoke_invite(p_session_id uuid, p_tab_secret text, p_invite_token text)
 RETURNS TABLE(success boolean, message text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  update rider_invitations
  set is_revoked = true
  where invite_token = p_invite_token;

  return query select true::boolean, 'Invite revoked/deleted'::text;

exception when others then
  return query select false::boolean, 'Delete failed: ' || sqlerrm;
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_revoke_rider_invite(p_session_id uuid, p_tab_secret text, p_invite_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_session sessions%rowtype;
begin
  v_session := assert_staff_for_session(p_session_id, p_tab_secret);
  update rider_invitations
  set is_revoked = true
  where id = p_invite_id
    and restaurant_id = v_session.restaurant_id
    and used_at is null;
  return found;
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_set_current_branch(p_session_id uuid, p_tab_secret text, p_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype; b restaurant_branches%rowtype; active_count int;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  select * into b from restaurant_branches where id=p_branch_id and restaurant_id=s.restaurant_id and is_active=true;
  if not found then raise exception 'BRANCH_NOT_FOUND'; end if;
  select count(*) into active_count from orders where session_id=s.id and status not in('served','cancelled');
  if active_count>0 then raise exception 'BRANCH_SWITCH_BLOCKED_ACTIVE_ORDERS'; end if;
  update sessions set branch_id=b.id where id=s.id;
  return jsonb_build_object('ok',true,'branch_id',b.id,'branch_name',b.branch_name);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_set_rider_duty(p_session_id uuid, p_tab_secret text, p_rider_id uuid, p_duty_status text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare s sessions%rowtype; ok boolean:=false;
begin
  s:=assert_staff_for_session(p_session_id,p_tab_secret);
  if p_duty_status not in('OFF_DUTY','AVAILABLE') then raise exception 'INVALID_DUTY_STATUS'; end if;
  update riders set duty_status=p_duty_status,last_available_at=case when p_duty_status='AVAILABLE' then now() else last_available_at end,last_seen_at=now(),updated_at=now() where id=p_rider_id and restaurant_id=s.restaurant_id and is_active=true and duty_status in('OFF_DUTY','AVAILABLE');
  ok:=found;
  if ok and p_duty_status='AVAILABLE' then perform dispatch_waiting_deliveries(s.restaurant_id,25); end if;
  return ok;
end $function$;
CREATE OR REPLACE FUNCTION public.staff_update_branding(p_session_id uuid, p_tab_secret text, p_logo_url text, p_theme jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_logo text := nullif(trim(coalesce(p_logo_url, '')), '');
  v_theme jsonb := coalesce(p_theme, '{}'::jsonb);
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required. Please login again.';
  end if;
  if p_session_id is null or nullif(trim(coalesce(p_tab_secret, '')), '') is null then
    raise exception 'Staff session missing. Please login again.';
  end if;
  if v_logo is null or length(v_logo) > 2048 then
    raise exception 'Invalid logo URL.';
  end if;
  if jsonb_typeof(v_theme) <> 'object' then
    raise exception 'Invalid brand theme.';
  end if;

  -- Require the exact authenticated staff user and tab lease, still active.
  if not exists (
    select 1
      from public.staff_access sa
      join public.sessions s on s.id = sa.session_id
     where sa.session_id = p_session_id
       and sa.user_id = v_uid
       and sa.tab_secret = trim(p_tab_secret)
       and sa.last_seen_at > now() - interval '60 seconds'
       and s.is_active = true
  ) then
    raise exception 'Staff session expired. Logout and login again, then upload the logo.';
  end if;

  update public.sessions
     set logo_url = v_logo,
         theme = v_theme
   where id = p_session_id and is_active = true
   returning id into v_id;

  if v_id is null then
    raise exception 'Active restaurant session not found.';
  end if;

  return jsonb_build_object('id', v_id, 'logo_url', v_logo, 'theme', v_theme);
end;
$function$;
CREATE OR REPLACE FUNCTION public.staff_upsert_payment_method(p_session_id uuid, p_tab_secret text, p_id uuid, p_method_code text, p_display_name text, p_account_title text, p_account_number text, p_qr_url text, p_instructions text, p_is_enabled boolean DEFAULT true, p_sort_order integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s sessions%rowtype; m restaurant_payment_methods%rowtype;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  -- A method may only be enabled when a customer can actually pay with it.
  if coalesce(p_is_enabled,true) and coalesce(trim(p_account_number),'')='' and coalesce(trim(p_qr_url),'')='' then
    raise exception 'PAYMENT_METHOD_INCOMPLETE';
  end if;
  if p_id is null then
    insert into restaurant_payment_methods(restaurant_id,method_code,display_name,account_title,account_number,qr_url,instructions,is_enabled,sort_order)
    values(s.restaurant_id,upper(trim(p_method_code)),trim(p_display_name),trim(coalesce(p_account_title,'')),trim(coalesce(p_account_number,'')),
           trim(coalesce(p_qr_url,'')),trim(coalesce(p_instructions,'')),coalesce(p_is_enabled,true),coalesce(p_sort_order,0))
    returning * into m;
  else
    update restaurant_payment_methods set method_code=upper(trim(p_method_code)),display_name=trim(p_display_name),
      account_title=trim(coalesce(p_account_title,'')),account_number=trim(coalesce(p_account_number,'')),
      qr_url=trim(coalesce(p_qr_url,'')),instructions=trim(coalesce(p_instructions,'')),
      is_enabled=coalesce(p_is_enabled,true),sort_order=coalesce(p_sort_order,0),updated_at=now()
    where id=p_id and restaurant_id=s.restaurant_id returning * into m;
    if not found then raise exception 'PAYMENT_METHOD_NOT_FOUND'; end if;
  end if;
  return jsonb_build_object('ok',true,'id',m.id,'is_enabled',m.is_enabled);
end $function$;
CREATE OR REPLACE FUNCTION public.submit_subscription_payment(p_session_id uuid, p_tab_secret text, p_amount numeric, p_method text DEFAULT NULL::text, p_transaction_id text DEFAULT NULL::text, p_payment_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_proof_url text DEFAULT NULL::text, p_billing_cycle text DEFAULT NULL::text, p_payment_account_id uuid DEFAULT NULL::uuid, p_confirmed boolean DEFAULT false, p_plan_tier text DEFAULT 'growth'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_session sessions%rowtype;
  v_access staff_access%rowtype;
  v_req subscription_payment_requests%rowtype;
  v_cycle text;
  v_tier text;
  v_expected numeric;
  v_currency text;
  v_account payment_accounts%rowtype;
  v_txn text := lower(trim(coalesce(p_transaction_id, '')));
  v_prices jsonb;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_tab_secret, ''))) < 16 then raise exception 'Tab session missing'; end if;
  if length(v_txn) < 4 then raise exception 'INVALID_TRANSACTION_REFERENCE'; end if;
  if p_payment_account_id is null then raise exception 'PAYMENT_ACCOUNT_REQUIRED'; end if;
  if coalesce(p_confirmed, false) is not true then raise exception 'PAYMENT_CONFIRMATION_REQUIRED'; end if;

  perform pg_advisory_xact_lock(hashtext(v_txn));

  select * into v_session from sessions where id = p_session_id and is_active = true;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;
  select * into v_access from staff_access where session_id = p_session_id and user_id = v_uid and tab_secret = p_tab_secret;
  if not found then raise exception 'NOT_AUTHORIZED'; end if;

  select * into v_account from payment_accounts where id = p_payment_account_id and is_active = true;
  if not found then raise exception 'PAYMENT_ACCOUNT_NOT_FOUND'; end if;

  if exists(
    select 1 from subscription_payment_requests
    where lower(trim(coalesce(transaction_id, ''))) = v_txn
      and status in ('pending', 'approved')
  ) or exists(
    select 1 from payment_records
    where lower(trim(coalesce(reference_note, ''))) = v_txn
  ) then
    raise exception 'DUPLICATE_TRANSACTION_REFERENCE';
  end if;

  if exists(select 1 from subscription_payment_requests where restaurant_id = v_session.restaurant_id and status = 'pending') then
    raise exception 'PENDING_REQUEST_EXISTS';
  end if;

  v_cycle := coalesce(nullif(trim(p_billing_cycle), ''), 'month');
  if v_cycle not in ('month', 'six_months', 'year') then raise exception 'INVALID_BILLING_CYCLE'; end if;

  v_tier := lower(coalesce(nullif(trim(p_plan_tier), ''), 'growth'));
  if v_tier not in ('starter', 'growth', 'pro') then raise exception 'INVALID_PLAN_TIER'; end if;

  v_prices := get_subscription_price_info();
  v_currency := coalesce(v_prices->>'currency', 'PKR');
  v_expected := (v_prices->'tiers'->v_tier->>
    case when v_cycle = 'year' then 'yearly' when v_cycle = 'six_months' then 'six_months' else 'monthly' end
  )::numeric;

  if v_expected is null or abs(coalesce(p_amount, 0) - v_expected) > 0.01 then
    raise exception 'INVALID_AMOUNT';
  end if;

  insert into subscription_payment_requests(
    restaurant_id, amount, currency, method, transaction_id, payment_date, proof_url, status,
    billing_cycle, created_by_session, payment_account_id, customer_confirmed, price_locked, currency_locked, plan_tier
  ) values(
    v_session.restaurant_id, v_expected, v_currency,
    coalesce(nullif(trim(v_account.label), ''), nullif(trim(p_method), ''), 'Payment'),
    nullif(trim(p_transaction_id), ''), coalesce(p_payment_date, now()), nullif(trim(p_proof_url), ''),
    'pending', v_cycle, p_session_id, v_account.id, true, v_expected, v_currency, v_tier
  ) returning * into v_req;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('subscription_payment_submitted', v_session.restaurant_id, 'success', jsonb_build_object(
    'request_id', v_req.id, 'amount', v_expected, 'cycle', v_cycle, 'plan_tier', v_tier,
    'transaction_id', v_req.transaction_id, 'payment_account_id', v_account.id
  ));

  return jsonb_build_object('ok', true, 'status', 'pending', 'request', to_jsonb(v_req));
end;
$function$;
CREATE OR REPLACE FUNCTION public.touch_overheads_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.touch_raw_materials_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.touch_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.trg_order_status_deduct_stock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
begin
  -- Only fire when status changes TO served or completed
  if (TG_OP = 'UPDATE')
     and (OLD.status is distinct from NEW.status)
     and (NEW.status in ('served', 'completed'))
     and (OLD.status not in ('served', 'completed'))
  then
    perform deduct_stock_for_order(NEW.id);
  end if;
  return NEW;
end;
$function$;
CREATE OR REPLACE FUNCTION public.verify_admin_key(p_admin_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$

DECLARE
  v_stored_key text;
  v_headers json;
  v_client_ip text;
  v_attempts record;

BEGIN

  -- Get request headers
  BEGIN

    v_headers :=
      pg_catalog.current_setting(
        'request.headers',
        true
      )::json;

    -- Try trusted gateway IP headers
    v_client_ip :=
      COALESCE(
        NULLIF(trim(v_headers->>'cf-connecting-ip'), ''),
        NULLIF(trim(pg_catalog.split_part(
          v_headers->>'x-forwarded-for',
          ',',
          1
        )), ''),
        NULLIF(trim(v_headers->>'x-real-ip'), '')
      );

  EXCEPTION
    WHEN OTHERS THEN
      v_client_ip := NULL;
  END;


  -- Fail closed if no IP is available
  IF v_client_ip IS NULL
     OR trim(v_client_ip) = ''
  THEN

    RAISE EXCEPTION
      'Security check failed: client IP could not be identified.';

  END IF;


  v_client_ip := trim(v_client_ip);


  -- Check current lock
  SELECT *
  INTO v_attempts
  FROM public.admin_login_attempts
  WHERE ip_address = v_client_ip;


  IF v_attempts.blocked_until IS NOT NULL
     AND v_attempts.blocked_until > pg_catalog.now()
  THEN

    RAISE EXCEPTION
      'Too many failed attempts. Admin console is temporarily locked.';

  END IF;


  -- Read protected admin key
  SELECT value
  INTO v_stored_key
  FROM public.app_settings
  WHERE key = 'admin_key';


  IF v_stored_key IS NULL
     OR v_stored_key = ''
  THEN

    RETURN false;

  END IF;


  -- Correct key
  IF v_stored_key = p_admin_key THEN

    DELETE FROM public.admin_login_attempts
    WHERE ip_address = v_client_ip;

    RETURN true;

  END IF;


  -- Wrong key: atomic rate-limit update
  INSERT INTO public.admin_login_attempts (
    ip_address,
    attempt_count,
    last_attempt,
    blocked_until
  )
  VALUES (
    v_client_ip,
    1,
    pg_catalog.now(),
    NULL
  )

  ON CONFLICT (ip_address)
  DO UPDATE SET

    attempt_count =
      CASE
        WHEN public.admin_login_attempts.last_attempt
             < pg_catalog.now() - interval '15 minutes'
        THEN 1

        ELSE public.admin_login_attempts.attempt_count + 1
      END,

    blocked_until =
      CASE
        WHEN public.admin_login_attempts.last_attempt
             >= pg_catalog.now() - interval '15 minutes'
         AND public.admin_login_attempts.attempt_count + 1 >= 5
        THEN pg_catalog.now() + interval '15 minutes'

        ELSE NULL
      END,

    last_attempt = pg_catalog.now();


  RETURN false;

END;

$function$;
CREATE OR REPLACE FUNCTION public._payment_audit(p_order_id uuid, p_restaurant_id text, p_event text, p_from text, p_to text, p_actor_type text, p_actor uuid, p_amount numeric, p_method text, p_reason text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  insert into payment_events(order_id,restaurant_id,event_type,from_status,to_status,actor_type,actor_user_id,amount,method_code,reason)
  values(p_order_id,p_restaurant_id,p_event,p_from,p_to,p_actor_type,p_actor,p_amount,p_method,p_reason);
$function$;
CREATE OR REPLACE FUNCTION public._payment_customer_order_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select o.id from orders o where o.customer_user_id=auth.uid();
$function$;
CREATE OR REPLACE FUNCTION public._payment_staff_restaurant_ids()
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select s.restaurant_id from staff_access sa join sessions s on s.id=sa.session_id where sa.user_id=auth.uid();
$function$;
CREATE OR REPLACE FUNCTION public._pin_key()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'vault', 'pg_temp'
AS $function$
  select d.decrypted_secret from vault.decrypted_secrets d where d.name='delivery_pin_key' limit 1;
$function$;
CREATE OR REPLACE FUNCTION public.customer_active_promo(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select coalesce(
    (select jsonb_build_object(
        'text', nullif(trim(coalesce(s.active_promo_text,'')),''),
        'image_url', nullif(trim(coalesce(s.active_promo_image_url,'')),''),
        'updated_at', s.active_promo_updated_at
      )
     from sessions s where s.id = p_session_id),
    jsonb_build_object('text', null, 'image_url', null)
  );
$function$;
CREATE OR REPLACE FUNCTION public.customer_get_room(p_restaurant_id text, p_qr_secret text)
 RETURNS TABLE(id uuid, restaurant_id text, restaurant_name text, logo_url text, theme jsonb, tax_percent numeric, tax_label text)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select s.id, s.restaurant_id, s.restaurant_name, s.logo_url,
         s.theme, s.tax_percent, s.tax_label
    from public.sessions s
   where s.restaurant_id = p_restaurant_id
     and s.qr_secret = p_qr_secret
     and s.is_active = true
   limit 1;
$function$;
CREATE OR REPLACE FUNCTION public.customer_list_restaurant_reviews(p_restaurant_id text)
 RETURNS TABLE(average_rating numeric, review_count bigint, id uuid, display_name text, stars integer, review_text text, created_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
 select coalesce((select round(avg(r.stars)::numeric,1) from public.restaurant_reviews r where r.restaurant_id=p_restaurant_id and r.status='approved'),0),
 (select count(*) from public.restaurant_reviews r where r.restaurant_id=p_restaurant_id and r.status='approved'),
 r.id,r.display_name,r.stars,r.review_text,r.created_at
 from public.restaurant_reviews r where r.restaurant_id=p_restaurant_id and r.status='approved'
 order by r.created_at desc limit 8;
$function$;
CREATE OR REPLACE FUNCTION public.get_platform_branding()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object(
    'logo_data',
    coalesce((select value from public.app_settings where key = 'platform_logo_data' limit 1), '')
  );
$function$;
CREATE OR REPLACE FUNCTION public.is_actor_for_session(p_session_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select exists (
    select 1 from sessions s
    where s.id = p_session_id
      and s.is_active = true
      and (
        exists (select 1 from staff_access sa where sa.session_id = s.id and sa.user_id = auth.uid())
        or exists (select 1 from rider_access ra where ra.session_id = s.id and ra.user_id = auth.uid())
        or exists (select 1 from riders r where r.restaurant_id = s.restaurant_id and r.auth_user_id = auth.uid())
        or exists (select 1 from rider_portal_sessions ps where ps.restaurant_id = s.restaurant_id and ps.auth_user_id = auth.uid())
      )
  );
$function$;
CREATE OR REPLACE FUNCTION public.is_actor_for_order(p_order_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select exists (
    select 1 from orders o
    where o.id = p_order_id
      and (
        o.customer_user_id = auth.uid()
        or is_actor_for_session(o.session_id)
      )
  );
$function$;
CREATE OR REPLACE FUNCTION public.is_customer_for_table(p_session_id uuid, p_table_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select exists (
    select 1 from customer_access ca
    join sessions s on s.id = ca.session_id
    where ca.session_id = p_session_id
      and ca.table_id = p_table_id
      and ca.user_id = auth.uid()
      and s.is_active = true
  );
$function$;
CREATE OR REPLACE FUNCTION public.is_rider_for_session(p_session_id uuid, p_area text DEFAULT NULL::text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select exists (
    select 1 from rider_access ra
    join sessions s on s.id = ra.session_id
    where ra.session_id = p_session_id
      and ra.user_id = auth.uid()
      and s.is_active = true
      and (p_area is null or ra.area_name = '__all__' or ra.area_name = p_area)
  );
$function$;
CREATE OR REPLACE FUNCTION public.is_staff_for_session(p_session_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select exists (
    select 1 from staff_access sa
    join sessions s on s.id = sa.session_id
    where sa.session_id = p_session_id
      and sa.user_id = auth.uid()
      and s.is_active = true
      and sa.last_seen_at > now() - interval '60 seconds'
  );
$function$;
CREATE OR REPLACE FUNCTION public.is_staff_user_for_session(p_session_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select exists (
    select 1 from staff_access sa
    join sessions s on s.id = sa.session_id
    where sa.session_id = p_session_id
      and sa.user_id = auth.uid()
      and s.is_active = true
  );
$function$;
CREATE OR REPLACE FUNCTION public.normalize_phone(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select case
    when d like '00%' then substr(d, 3)
    when d like '0%'  then '92' || substr(d, 2)
    else d
  end
  from (select regexp_replace(coalesce(p,''), '[^0-9]', '', 'g') as d) x;
$function$;
CREATE OR REPLACE FUNCTION public.rate_limit_blocked(p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select exists (select 1 from rate_limit_counters where bucket_key = p_key and blocked_until > now());
$function$;
CREATE OR REPLACE FUNCTION public.rider_avg_rating(p_rating_sum integer, p_rating_count integer)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$ select case when coalesce(p_rating_count,0)<=0 then null else round(p_rating_sum::numeric/p_rating_count::numeric,2) end $function$;
CREATE OR REPLACE FUNCTION public.rider_brand_session(p_restaurant_id text)
 RETURNS sessions
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select s from sessions s
  where s.restaurant_id = p_restaurant_id and s.is_active = true
  order by
    (case when s.theme is not null and s.theme <> '{}'::jsonb then 0 else 1 end),
    (case when coalesce(s.logo_url, '') <> '' then 0 else 1 end),
    s.created_at desc nulls last
  limit 1
$function$;
CREATE OR REPLACE FUNCTION public.rider_validate_invite(p_invite_token text, p_restaurant_id text)
 RETURNS TABLE(rider_id uuid, full_name text, phone text, primary_area text)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select 
    coalesce(ri.rider_id_assigned, ri.used_by_rider_id) as rider_id,
    r.full_name,
    r.phone,
    r.primary_area
  from rider_invitations ri
  left join riders r on (
    r.id = ri.rider_id_assigned 
    or r.id = ri.used_by_rider_id
  )
  where ri.invite_token = p_invite_token
    and ri.restaurant_id = p_restaurant_id
    and ri.is_revoked = false
    and (ri.expires_at is null or ri.expires_at > now())
    and r.id is not null
  limit 1;
$function$;

-- 6. Public RLS policies.
CREATE POLICY "activation_codes_deny_all" ON public."activation_codes" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "admin_audit_deny" ON public."admin_audit_log" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "admin_login_attempts_deny" ON public."admin_login_attempts" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "alerts_staff_select" ON public."alerts" AS PERMISSIVE FOR SELECT TO "authenticated" USING (is_staff_for_session(session_id));
CREATE POLICY "alerts_staff_update" ON public."alerts" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "app_settings_deny" ON public."app_settings" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "branch_requests_staff_insert" ON public."branch_requests" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((EXISTS ( SELECT 1
   FROM (sessions s
     JOIN staff_access a ON ((a.session_id = s.id)))
  WHERE ((s.restaurant_id = branch_requests.restaurant_id) AND (s.is_active = true) AND (a.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "branch_requests_staff_select" ON public."branch_requests" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM (sessions s
     JOIN staff_access a ON ((a.session_id = s.id)))
  WHERE ((s.restaurant_id = branch_requests.restaurant_id) AND (s.is_active = true) AND (a.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "customer_access_select" ON public."customer_access" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "daily_profit_staff_all" ON public."daily_profit_snapshots" AS PERMISSIVE FOR ALL TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "deals_select" ON public."deals" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((is_staff_for_session(session_id) OR (EXISTS ( SELECT 1
   FROM customer_access ca
  WHERE ((ca.session_id = deals.session_id) AND (ca.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "deals_staff_delete" ON public."deals" AS PERMISSIVE FOR DELETE TO "authenticated" USING (is_staff_for_session(session_id));
CREATE POLICY "deals_staff_insert" ON public."deals" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "deals_staff_update" ON public."deals" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "delivery_areas_select" ON public."delivery_areas" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((is_staff_for_session(session_id) OR (EXISTS ( SELECT 1
   FROM customer_access ca
  WHERE ((ca.session_id = delivery_areas.session_id) AND (ca.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "delivery_areas_staff_delete" ON public."delivery_areas" AS PERMISSIVE FOR DELETE TO "authenticated" USING (is_staff_for_session(session_id));
CREATE POLICY "delivery_areas_staff_insert" ON public."delivery_areas" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "delivery_areas_staff_update" ON public."delivery_areas" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "inventory_log_staff_all" ON public."inventory_log" AS PERMISSIVE FOR ALL TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "loyalty_credits_customer_select" ON public."loyalty_order_credits" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((customer_user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "menu_items_select" ON public."menu_items" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((is_staff_for_session(session_id) OR (EXISTS ( SELECT 1
   FROM customer_access ca
  WHERE ((ca.session_id = menu_items.session_id) AND (ca.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "menu_items_staff_delete" ON public."menu_items" AS PERMISSIVE FOR DELETE TO "authenticated" USING (is_staff_for_session(session_id));
CREATE POLICY "menu_items_staff_insert" ON public."menu_items" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "menu_items_staff_update" ON public."menu_items" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "order_payments_staff_read" ON public."order_payments" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((restaurant_id IN ( SELECT _payment_staff_restaurant_ids() AS _payment_staff_restaurant_ids)));
CREATE POLICY "orders_select" ON public."orders" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((is_staff_for_session(session_id) OR ((customer_user_id = ( SELECT auth.uid() AS uid)) AND is_customer_for_table(session_id, table_id)) OR ((fulfillment = 'delivery'::text) AND is_rider_for_session(session_id, area_name))));
CREATE POLICY "orders_staff_update" ON public."orders" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "overheads_staff_all" ON public."overheads" AS PERMISSIVE FOR ALL TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "payment_accounts_deny" ON public."payment_accounts" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "payment_events_staff_read" ON public."payment_events" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((restaurant_id IN ( SELECT _payment_staff_restaurant_ids() AS _payment_staff_restaurant_ids)));
CREATE POLICY "payment_records_deny" ON public."payment_records" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "private_system_secrets_deny" ON public."private_system_secrets" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "raw_materials_staff_all" ON public."raw_materials" AS PERMISSIVE FOR ALL TO "authenticated" USING (is_staff_for_session(session_id)) WITH CHECK (is_staff_for_session(session_id));
CREATE POLICY "recipes_staff_all" ON public."recipes" AS PERMISSIVE FOR ALL TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM menu_items mi
  WHERE ((mi.id = recipes.menu_item_id) AND is_staff_for_session(mi.session_id))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM menu_items mi
  WHERE ((mi.id = recipes.menu_item_id) AND is_staff_for_session(mi.session_id)))));
CREATE POLICY "restaurant_branches_deny_all" ON public."restaurant_branches" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "restaurant_management_deny" ON public."restaurant_management" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "restaurant_payments_deny" ON public."restaurant_payments" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "restaurant_plans_deny_all" ON public."restaurant_plans" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "rider_access_select" ON public."rider_access" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "rider_area_assignments_deny_all" ON public."rider_area_assignments" AS PERMISSIVE FOR ALL TO "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "rider_assignment_history_deny_all" ON public."rider_assignment_history" AS PERMISSIVE FOR ALL TO "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "rider_availability_self" ON public."rider_availability" AS PERMISSIVE FOR ALL TO "authenticated" USING ((user_id = ( SELECT auth.uid() AS uid))) WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "rider_invitations_deny_all" ON public."rider_invitations" AS PERMISSIVE FOR ALL TO "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "rider_portal_links_deny_all" ON public."rider_portal_links" AS PERMISSIVE FOR ALL TO "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "rider_portal_sessions_deny_all" ON public."rider_portal_sessions" AS PERMISSIVE FOR ALL TO "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "rider_ratings_deny_all" ON public."rider_ratings" AS PERMISSIVE FOR ALL TO "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "riders_deny_all" ON public."riders" AS PERMISSIVE FOR ALL TO "authenticated" USING (false) WITH CHECK (false);
CREATE POLICY "sessions_staff_update_only" ON public."sessions" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (is_staff_for_session(id)) WITH CHECK (is_staff_for_session(id));
CREATE POLICY "staff_access_select" ON public."staff_access" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "subscription_payment_requests_deny" ON public."subscription_payment_requests" AS PERMISSIVE FOR ALL TO "anon", "authenticated" USING (false) WITH CHECK (false);

-- 7. Triggers (only created when absent).
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.alerts'::regclass AND tgname='trg_alerts_rate_limit' AND NOT tgisinternal) THEN CREATE TRIGGER trg_alerts_rate_limit BEFORE INSERT ON alerts FOR EACH ROW EXECUTE FUNCTION check_alert_rate_limit(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_award_loyalty_on_served' AND NOT tgisinternal) THEN CREATE TRIGGER trg_award_loyalty_on_served AFTER UPDATE OF status ON orders FOR EACH ROW EXECUTE FUNCTION award_loyalty_on_served(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_deduct_stock' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_deduct_stock AFTER UPDATE OF status ON orders FOR EACH ROW EXECUTE FUNCTION trg_order_status_deduct_stock(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_delivery_verification' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_delivery_verification BEFORE INSERT ON orders FOR EACH ROW EXECUTE FUNCTION _orders_set_delivery_verification(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_protect' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_protect BEFORE UPDATE ON orders FOR EACH ROW EXECUTE FUNCTION protect_order_system_fields(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_rate_limit' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_rate_limit BEFORE INSERT ON orders FOR EACH ROW EXECUTE FUNCTION check_order_rate_limit(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_stock_cancel' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_stock_cancel AFTER UPDATE OF status ON orders FOR EACH ROW EXECUTE FUNCTION orders_apply_stock(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_stock_insert' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_stock_insert BEFORE INSERT ON orders FOR EACH ROW EXECUTE FUNCTION orders_apply_stock(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_touch' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_touch BEFORE UPDATE ON orders FOR EACH ROW EXECUTE FUNCTION touch_updated_at(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='trg_orders_updated_at' AND NOT tgisinternal) THEN CREATE TRIGGER trg_orders_updated_at BEFORE UPDATE ON orders FOR EACH ROW EXECUTE FUNCTION touch_updated_at(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.overheads'::regclass AND tgname='trg_overheads_touch' AND NOT tgisinternal) THEN CREATE TRIGGER trg_overheads_touch BEFORE UPDATE ON overheads FOR EACH ROW EXECUTE FUNCTION touch_overheads_updated_at(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.raw_materials'::regclass AND tgname='trg_raw_materials_touch' AND NOT tgisinternal) THEN CREATE TRIGGER trg_raw_materials_touch BEFORE UPDATE ON raw_materials FOR EACH ROW EXECUTE FUNCTION touch_raw_materials_updated_at(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.restaurant_management'::regclass AND tgname='restaurant_management_updated_at' AND NOT tgisinternal) THEN CREATE TRIGGER restaurant_management_updated_at BEFORE UPDATE ON restaurant_management FOR EACH ROW EXECUTE FUNCTION restaurant_management_touch_updated_at(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.sessions'::regclass AND tgname='sessions_default_branch_trigger' AND NOT tgisinternal) THEN CREATE TRIGGER sessions_default_branch_trigger BEFORE INSERT ON sessions FOR EACH ROW EXECUTE FUNCTION set_session_default_branch(); END IF; END $getorder$;
DO $getorder$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.sessions'::regclass AND tgname='trg_sessions_protect' AND NOT tgisinternal) THEN CREATE TRIGGER trg_sessions_protect BEFORE UPDATE ON sessions FOR EACH ROW EXECUTE FUNCTION protect_session_security_fields(); END IF; END $getorder$;
