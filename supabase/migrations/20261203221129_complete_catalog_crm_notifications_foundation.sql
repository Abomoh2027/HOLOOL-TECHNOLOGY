-- Additive implementation of missing catalog, CRM and notifications foundations.
-- Existing data and table definitions are preserved.

INSERT INTO public.roles (key,name_ar,name_en,description,is_system)
VALUES
 ('customer','عميل','Customer','حساب عميل فردي',true),
 ('customer_organization_admin','مسؤول مؤسسة عميل','Customer Organization Admin','مسؤول حساب مؤسسة العميل',true)
ON CONFLICT (key) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.product_categories (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 parent_id uuid REFERENCES public.product_categories(id) ON DELETE SET NULL,
 slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
 sort_order integer NOT NULL DEFAULT 0,
 is_active boolean NOT NULL DEFAULT true,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.product_category_translations (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 category_id uuid NOT NULL REFERENCES public.product_categories(id) ON DELETE CASCADE,
 locale text NOT NULL CHECK (locale IN ('ar','en')),
 name text NOT NULL,
 description text,
 seo_title text,
 seo_description text,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(category_id,locale)
);

CREATE TABLE IF NOT EXISTS public.products (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 category_id uuid REFERENCES public.product_categories(id) ON DELETE SET NULL,
 slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
 sku text UNIQUE,
 product_type text NOT NULL CHECK (product_type IN ('software_license','digital','physical','service_addon')),
 status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
 pricing_model text NOT NULL DEFAULT 'custom_quote'
  CHECK (pricing_model IN ('fixed','starting_at','per_user','per_branch','subscription','custom_quote')),
 is_featured boolean NOT NULL DEFAULT false,
 requires_shipping boolean NOT NULL DEFAULT false,
 track_inventory boolean NOT NULL DEFAULT false,
 stock_quantity integer NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
 allow_backorder boolean NOT NULL DEFAULT false,
 warranty_months integer CHECK (warranty_months IS NULL OR warranty_months >= 0),
 sort_order integer NOT NULL DEFAULT 0,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 published_at timestamptz,
 archived_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.product_translations (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
 locale text NOT NULL CHECK (locale IN ('ar','en')),
 name text NOT NULL,
 short_description text,
 description text,
 specifications jsonb NOT NULL DEFAULT '{}'::jsonb,
 seo_title text,
 seo_description text,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(product_id,locale)
);

CREATE TABLE IF NOT EXISTS public.product_variants (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
 variant_code text NOT NULL,
 sku text UNIQUE,
 attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
 stock_quantity integer NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
 is_active boolean NOT NULL DEFAULT true,
 sort_order integer NOT NULL DEFAULT 0,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(product_id,variant_code)
);

CREATE TABLE IF NOT EXISTS public.product_media (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
 variant_id uuid REFERENCES public.product_variants(id) ON DELETE SET NULL,
 file_metadata_id uuid REFERENCES public.files_metadata(id) ON DELETE SET NULL,
 bucket_id text NOT NULL DEFAULT 'product-media' CHECK (bucket_id='product-media'),
 object_name text NOT NULL,
 media_type text NOT NULL DEFAULT 'image' CHECK (media_type IN ('image','video','document')),
 alt_text text,
 is_primary boolean NOT NULL DEFAULT false,
 sort_order integer NOT NULL DEFAULT 0,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(bucket_id,object_name)
);

CREATE TABLE IF NOT EXISTS public.product_prices (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
 variant_id uuid REFERENCES public.product_variants(id) ON DELETE CASCADE,
 currency_code text NOT NULL REFERENCES public.currencies(code),
 price_type text NOT NULL DEFAULT 'fixed'
  CHECK (price_type IN ('fixed','starting_at','per_user','per_branch','subscription','custom_quote')),
 amount numeric(18,4),
 billing_period text CHECK (billing_period IS NULL OR billing_period IN ('one_time','monthly','yearly')),
 minimum_quantity numeric(12,3) NOT NULL DEFAULT 1 CHECK (minimum_quantity>0),
 is_active boolean NOT NULL DEFAULT true,
 valid_from timestamptz NOT NULL DEFAULT now(),
 valid_until timestamptz,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((price_type='custom_quote' AND amount IS NULL) OR (price_type<>'custom_quote' AND amount IS NOT NULL AND amount>=0)),
 CHECK (valid_until IS NULL OR valid_until>valid_from),
 CHECK (price_type<>'subscription' OR (billing_period IS NOT NULL AND billing_period IN ('monthly','yearly')))
);

CREATE TABLE IF NOT EXISTS public.packages (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
 package_type text NOT NULL DEFAULT 'service_bundle'
  CHECK (package_type IN ('service_bundle','product_bundle','subscription')),
 status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
 is_featured boolean NOT NULL DEFAULT false,
 sort_order integer NOT NULL DEFAULT 0,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 published_at timestamptz,
 archived_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.package_translations (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 package_id uuid NOT NULL REFERENCES public.packages(id) ON DELETE CASCADE,
 locale text NOT NULL CHECK (locale IN ('ar','en')),
 name text NOT NULL,
 description text,
 terms text,
 seo_title text,
 seo_description text,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(package_id,locale)
);

CREATE TABLE IF NOT EXISTS public.package_items (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 package_id uuid NOT NULL REFERENCES public.packages(id) ON DELETE CASCADE,
 service_id uuid REFERENCES public.services(id) ON DELETE RESTRICT,
 product_id uuid REFERENCES public.products(id) ON DELETE RESTRICT,
 quantity numeric(12,3) NOT NULL DEFAULT 1 CHECK (quantity>0),
 unit_label text,
 is_optional boolean NOT NULL DEFAULT false,
 sort_order integer NOT NULL DEFAULT 0,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK (num_nonnulls(service_id,product_id)=1)
);

CREATE TABLE IF NOT EXISTS public.package_prices (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 package_id uuid NOT NULL REFERENCES public.packages(id) ON DELETE CASCADE,
 currency_code text NOT NULL REFERENCES public.currencies(code),
 price_type text NOT NULL DEFAULT 'fixed'
  CHECK (price_type IN ('fixed','starting_at','subscription','custom_quote')),
 amount numeric(18,4),
 billing_period text CHECK (billing_period IS NULL OR billing_period IN ('one_time','monthly','yearly')),
 is_active boolean NOT NULL DEFAULT true,
 valid_from timestamptz NOT NULL DEFAULT now(),
 valid_until timestamptz,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((price_type='custom_quote' AND amount IS NULL) OR (price_type<>'custom_quote' AND amount IS NOT NULL AND amount>=0)),
 CHECK (valid_until IS NULL OR valid_until>valid_from),
 CHECK (price_type<>'subscription' OR (billing_period IS NOT NULL AND billing_period IN ('monthly','yearly')))
);

CREATE TABLE IF NOT EXISTS public.discount_campaigns (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 name text NOT NULL,
 description text,
 discount_type text NOT NULL CHECK (discount_type IN ('percentage','fixed')),
 discount_value numeric(18,4) NOT NULL CHECK (discount_value>0),
 currency_code text REFERENCES public.currencies(code),
 minimum_order_amount numeric(18,4) CHECK (minimum_order_amount IS NULL OR minimum_order_amount>=0),
 maximum_discount_amount numeric(18,4) CHECK (maximum_discount_amount IS NULL OR maximum_discount_amount>=0),
 status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','paused','expired')),
 starts_at timestamptz,
 ends_at timestamptz,
 maximum_redemptions integer CHECK (maximum_redemptions IS NULL OR maximum_redemptions>0),
 per_customer_limit integer CHECK (per_customer_limit IS NULL OR per_customer_limit>0),
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK (discount_type<>'percentage' OR discount_value<=100),
 CHECK (discount_type<>'fixed' OR currency_code IS NOT NULL),
 CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at>starts_at)
);

CREATE TABLE IF NOT EXISTS public.coupons (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 campaign_id uuid NOT NULL REFERENCES public.discount_campaigns(id) ON DELETE CASCADE,
 code text NOT NULL UNIQUE CHECK (code=upper(code) AND code ~ '^[A-Z0-9_-]{3,40}$'),
 is_active boolean NOT NULL DEFAULT true,
 maximum_redemptions integer CHECK (maximum_redemptions IS NULL OR maximum_redemptions>0),
 per_customer_limit integer CHECK (per_customer_limit IS NULL OR per_customer_limit>0),
 starts_at timestamptz,
 ends_at timestamptz,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at>starts_at)
);

CREATE TABLE IF NOT EXISTS public.discount_campaign_targets (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 campaign_id uuid NOT NULL REFERENCES public.discount_campaigns(id) ON DELETE CASCADE,
 product_id uuid REFERENCES public.products(id) ON DELETE CASCADE,
 package_id uuid REFERENCES public.packages(id) ON DELETE CASCADE,
 service_id uuid REFERENCES public.services(id) ON DELETE CASCADE,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK (num_nonnulls(product_id,package_id,service_id)=1)
);

CREATE TABLE IF NOT EXISTS public.exchange_rates (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 from_currency_code text NOT NULL REFERENCES public.currencies(code),
 to_currency_code text NOT NULL REFERENCES public.currencies(code),
 rate numeric(20,10) NOT NULL CHECK (rate>0),
 valid_from timestamptz NOT NULL DEFAULT now(),
 valid_until timestamptz,
 source text,
 approved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK (from_currency_code<>to_currency_code),
 CHECK (valid_until IS NULL OR valid_until>valid_from)
);

CREATE TABLE IF NOT EXISTS public.tax_settings (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 name text NOT NULL,
 country_code text NOT NULL CHECK (country_code ~ '^[A-Z]{2,3}$'),
 region text,
 rate_percent numeric(7,4) NOT NULL CHECK (rate_percent>=0 AND rate_percent<=100),
 is_inclusive boolean NOT NULL DEFAULT false,
 is_active boolean NOT NULL DEFAULT false,
 valid_from date,
 valid_until date,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK (valid_until IS NULL OR valid_from IS NULL OR valid_until>=valid_from)
);

CREATE TABLE IF NOT EXISTS public.opportunities (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 quote_request_id uuid UNIQUE REFERENCES public.quote_requests(id) ON DELETE SET NULL,
 customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE SET NULL,
 title text NOT NULL,
 description text,
 source text NOT NULL DEFAULT 'manual',
 stage text NOT NULL DEFAULT 'new' CHECK (stage IN ('new','contacted','needs_analysis','quoted','negotiation','won','lost')),
 estimated_amount numeric(18,4) CHECK (estimated_amount IS NULL OR estimated_amount>=0),
 currency_code text,
 probability_percent integer NOT NULL DEFAULT 0 CHECK (probability_percent BETWEEN 0 AND 100),
 expected_close_date date,
 assigned_to uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 next_follow_up_at timestamptz,
 lost_reason text,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.customer_interactions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 opportunity_id uuid REFERENCES public.opportunities(id) ON DELETE SET NULL,
 quote_request_id uuid REFERENCES public.quote_requests(id) ON DELETE SET NULL,
 customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE SET NULL,
 interaction_type text NOT NULL CHECK (interaction_type IN ('call','email','whatsapp','meeting','note','task','other')),
 direction text NOT NULL DEFAULT 'internal' CHECK (direction IN ('inbound','outbound','internal')),
 subject text,
 body text,
 occurred_at timestamptz NOT NULL DEFAULT now(),
 next_follow_up_at timestamptz,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION app_private.create_opportunity_from_quote_request()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
 INSERT INTO public.opportunities(
  quote_request_id,customer_user_id,organization_id,title,description,source,stage,
  estimated_amount,currency_code,assigned_to,created_by
 )
 VALUES (
  NEW.id,NEW.customer_user_id,NEW.organization_id,
  COALESCE(NULLIF(NEW.organization_name,''),NEW.requester_name,'طلب جديد') || ' - ' || left(NEW.description,80),
  NEW.description,COALESCE(NEW.source,'website'),'new',
  NEW.estimated_budget,NEW.budget_currency,NEW.assigned_to,auth.uid()
 )
 ON CONFLICT (quote_request_id) DO NOTHING;
 RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.create_opportunity_from_quote_request() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS create_opportunity_from_quote_request ON public.quote_requests;
CREATE TRIGGER create_opportunity_from_quote_request
AFTER INSERT ON public.quote_requests
FOR EACH ROW EXECUTE FUNCTION app_private.create_opportunity_from_quote_request();

CREATE TABLE IF NOT EXISTS public.notifications (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE CASCADE,
 channel text NOT NULL DEFAULT 'in_app' CHECK (channel IN ('in_app','push','email','whatsapp','sms')),
 category text NOT NULL DEFAULT 'operational' CHECK (category IN ('operational','marketing','system')),
 title text NOT NULL,
 body text NOT NULL,
 action_url text,
 resource_type text,
 resource_id uuid,
 payload jsonb NOT NULL DEFAULT '{}'::jsonb,
 is_marketing boolean NOT NULL DEFAULT false,
 sent_at timestamptz,
 read_at timestamptz,
 expires_at timestamptz,
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.user_notification_preferences (
 user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 in_app_enabled boolean NOT NULL DEFAULT true,
 push_enabled boolean NOT NULL DEFAULT true,
 email_enabled boolean NOT NULL DEFAULT true,
 whatsapp_enabled boolean NOT NULL DEFAULT false,
 sms_enabled boolean NOT NULL DEFAULT false,
 marketing_email_opt_in boolean NOT NULL DEFAULT false,
 marketing_push_opt_in boolean NOT NULL DEFAULT false,
 marketing_whatsapp_opt_in boolean NOT NULL DEFAULT false,
 updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.device_tokens (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 platform text NOT NULL CHECK (platform IN ('android','ios','web')),
 provider text NOT NULL DEFAULT 'expo' CHECK (provider IN ('expo','fcm','apns','web_push')),
 token text NOT NULL UNIQUE,
 device_label text,
 is_active boolean NOT NULL DEFAULT true,
 last_seen_at timestamptz NOT NULL DEFAULT now(),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);

-- Foreign-key and common-query indexes.
CREATE INDEX IF NOT EXISTS idx_product_categories_parent ON public.product_categories(parent_id);
CREATE INDEX IF NOT EXISTS idx_product_category_translations_locale ON public.product_category_translations(locale);
CREATE INDEX IF NOT EXISTS idx_products_category_status ON public.products(category_id,status,sort_order);
CREATE INDEX IF NOT EXISTS idx_product_translations_product_locale ON public.product_translations(product_id,locale);
CREATE INDEX IF NOT EXISTS idx_product_variants_product ON public.product_variants(product_id);
CREATE INDEX IF NOT EXISTS idx_product_media_product_sort ON public.product_media(product_id,sort_order);
CREATE INDEX IF NOT EXISTS idx_product_media_variant ON public.product_media(variant_id);
CREATE INDEX IF NOT EXISTS idx_product_media_file_metadata ON public.product_media(file_metadata_id);
CREATE INDEX IF NOT EXISTS idx_product_prices_product_currency ON public.product_prices(product_id,currency_code,is_active);
CREATE INDEX IF NOT EXISTS idx_product_prices_variant ON public.product_prices(variant_id);
CREATE INDEX IF NOT EXISTS idx_packages_status_sort ON public.packages(status,sort_order);
CREATE INDEX IF NOT EXISTS idx_package_translations_package_locale ON public.package_translations(package_id,locale);
CREATE INDEX IF NOT EXISTS idx_package_items_package_sort ON public.package_items(package_id,sort_order);
CREATE INDEX IF NOT EXISTS idx_package_items_service ON public.package_items(service_id);
CREATE INDEX IF NOT EXISTS idx_package_items_product ON public.package_items(product_id);
CREATE INDEX IF NOT EXISTS idx_package_prices_package_currency ON public.package_prices(package_id,currency_code,is_active);
CREATE INDEX IF NOT EXISTS idx_discount_campaigns_status_dates ON public.discount_campaigns(status,starts_at,ends_at);
CREATE INDEX IF NOT EXISTS idx_coupons_campaign ON public.coupons(campaign_id);
CREATE INDEX IF NOT EXISTS idx_discount_campaign_targets_campaign ON public.discount_campaign_targets(campaign_id);
CREATE INDEX IF NOT EXISTS idx_discount_campaign_targets_product ON public.discount_campaign_targets(product_id);
CREATE INDEX IF NOT EXISTS idx_discount_campaign_targets_package ON public.discount_campaign_targets(package_id);
CREATE INDEX IF NOT EXISTS idx_discount_campaign_targets_service ON public.discount_campaign_targets(service_id);
CREATE INDEX IF NOT EXISTS idx_exchange_rates_pair_valid ON public.exchange_rates(from_currency_code,to_currency_code,valid_from DESC);
CREATE INDEX IF NOT EXISTS idx_tax_settings_country_region ON public.tax_settings(country_code,region,is_active);
CREATE INDEX IF NOT EXISTS idx_opportunities_stage_assignee ON public.opportunities(stage,assigned_to,next_follow_up_at);
CREATE INDEX IF NOT EXISTS idx_opportunities_organization ON public.opportunities(organization_id);
CREATE INDEX IF NOT EXISTS idx_opportunities_customer ON public.opportunities(customer_user_id);
CREATE INDEX IF NOT EXISTS idx_customer_interactions_opportunity_time ON public.customer_interactions(opportunity_id,occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_customer_interactions_quote_request ON public.customer_interactions(quote_request_id);
CREATE INDEX IF NOT EXISTS idx_customer_interactions_organization_time ON public.customer_interactions(organization_id,occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_user_created ON public.notifications(user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_unread ON public.notifications(user_id,created_at DESC) WHERE read_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_device_tokens_user_active ON public.device_tokens(user_id,is_active);
CREATE INDEX IF NOT EXISTS idx_communication_campaigns_created_by ON public.communication_campaigns(created_by);
CREATE INDEX IF NOT EXISTS idx_communication_campaigns_organization_id ON public.communication_campaigns(organization_id);
CREATE INDEX IF NOT EXISTS idx_communication_campaigns_template_id ON public.communication_campaigns(template_id);
CREATE INDEX IF NOT EXISTS idx_communication_messages_contact_id ON public.communication_messages(contact_id);
CREATE INDEX IF NOT EXISTS idx_communication_messages_created_by ON public.communication_messages(created_by);
CREATE INDEX IF NOT EXISTS idx_communication_messages_template_id ON public.communication_messages(template_id);

-- Common updated_at and append-only audit triggers for the new business tables.
DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY[
  'product_categories','product_category_translations','products','product_translations','product_variants',
  'packages','package_translations','discount_campaigns','coupons','tax_settings','opportunities',
  'customer_interactions','user_notification_preferences','device_tokens'
 ] LOOP
  EXECUTE format('CREATE TRIGGER %I BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at()', 'set_'||t||'_updated_at', t);
 END LOOP;
 FOREACH t IN ARRAY ARRAY[
  'product_categories','product_category_translations','products','product_translations','product_variants',
  'product_media','product_prices','packages','package_translations','package_items','package_prices',
  'discount_campaigns','coupons','discount_campaign_targets','exchange_rates','tax_settings',
  'opportunities','customer_interactions','device_tokens'
 ] LOOP
  EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log()', 'audit_'||t, t);
 END LOOP;
 FOREACH t IN ARRAY ARRAY[
  'product_categories','product_category_translations','products','product_translations','product_variants',
  'product_media','product_prices','packages','package_translations','package_items','package_prices',
  'discount_campaigns','coupons','discount_campaign_targets','exchange_rates','tax_settings',
  'opportunities','customer_interactions','notifications','user_notification_preferences','device_tokens'
 ] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
 END LOOP;
END $$;

-- Public catalogue read and authenticated publication access.
CREATE POLICY product_categories_anon_read ON public.product_categories FOR SELECT TO anon USING (is_active);
CREATE POLICY product_categories_auth_read ON public.product_categories FOR SELECT TO authenticated
 USING (is_active OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY product_categories_staff_manage ON public.product_categories FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY product_category_translations_anon_read ON public.product_category_translations FOR SELECT TO anon
 USING (EXISTS (SELECT 1 FROM public.product_categories c WHERE c.id=category_id AND c.is_active));
CREATE POLICY product_category_translations_auth_read ON public.product_category_translations FOR SELECT TO authenticated
 USING (EXISTS (SELECT 1 FROM public.product_categories c WHERE c.id=category_id AND c.is_active)
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY product_category_translations_staff_manage ON public.product_category_translations FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY products_anon_read ON public.products FOR SELECT TO anon
 USING (status='published' AND archived_at IS NULL AND published_at IS NOT NULL AND published_at<=now());
CREATE POLICY products_auth_read ON public.products FOR SELECT TO authenticated
 USING ((status='published' AND archived_at IS NULL AND published_at IS NOT NULL AND published_at<=now())
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY products_staff_manage ON public.products FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY product_translations_anon_read ON public.product_translations FOR SELECT TO anon
 USING (EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()));
CREATE POLICY product_translations_auth_read ON public.product_translations FOR SELECT TO authenticated
 USING (EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now())
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY product_translations_staff_manage ON public.product_translations FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY product_variants_anon_read ON public.product_variants FOR SELECT TO anon
 USING (is_active AND EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()));
CREATE POLICY product_variants_auth_read ON public.product_variants FOR SELECT TO authenticated
 USING ((is_active AND EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()))
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY product_variants_staff_manage ON public.product_variants FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage')) WITH CHECK (app_private.has_permission('catalog.services.manage'));

CREATE POLICY product_media_anon_read ON public.product_media FOR SELECT TO anon
 USING (EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()));
CREATE POLICY product_media_auth_read ON public.product_media FOR SELECT TO authenticated
 USING (EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now())
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY product_media_staff_manage ON public.product_media FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY product_prices_anon_read ON public.product_prices FOR SELECT TO anon
 USING (is_active AND valid_from<=now() AND (valid_until IS NULL OR valid_until>now())
  AND EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()));
CREATE POLICY product_prices_auth_read ON public.product_prices FOR SELECT TO authenticated
 USING ((is_active AND valid_from<=now() AND (valid_until IS NULL OR valid_until>now())
  AND EXISTS (SELECT 1 FROM public.products p WHERE p.id=product_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()))
  OR app_private.has_permission('catalog.pricing.manage'));
CREATE POLICY product_prices_staff_manage ON public.product_prices FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.pricing.manage')) WITH CHECK (app_private.has_permission('catalog.pricing.manage'));

CREATE POLICY packages_anon_read ON public.packages FOR SELECT TO anon
 USING (status='published' AND archived_at IS NULL AND published_at IS NOT NULL AND published_at<=now());
CREATE POLICY packages_auth_read ON public.packages FOR SELECT TO authenticated
 USING ((status='published' AND archived_at IS NULL AND published_at IS NOT NULL AND published_at<=now())
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY packages_staff_manage ON public.packages FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY package_translations_anon_read ON public.package_translations FOR SELECT TO anon
 USING (EXISTS (SELECT 1 FROM public.packages p WHERE p.id=package_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()));
CREATE POLICY package_translations_auth_read ON public.package_translations FOR SELECT TO authenticated
 USING (EXISTS (SELECT 1 FROM public.packages p WHERE p.id=package_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now())
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY package_translations_staff_manage ON public.package_translations FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY package_items_anon_read ON public.package_items FOR SELECT TO anon
 USING (EXISTS (SELECT 1 FROM public.packages p WHERE p.id=package_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()));
CREATE POLICY package_items_auth_read ON public.package_items FOR SELECT TO authenticated
 USING (EXISTS (SELECT 1 FROM public.packages p WHERE p.id=package_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now())
  OR app_private.has_permission('catalog.services.read') OR app_private.has_permission('content.manage'));
CREATE POLICY package_items_staff_manage ON public.package_items FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'))
 WITH CHECK (app_private.has_permission('catalog.services.manage') OR app_private.has_permission('content.manage'));

CREATE POLICY package_prices_anon_read ON public.package_prices FOR SELECT TO anon
 USING (is_active AND valid_from<=now() AND (valid_until IS NULL OR valid_until>now())
  AND EXISTS (SELECT 1 FROM public.packages p WHERE p.id=package_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()));
CREATE POLICY package_prices_auth_read ON public.package_prices FOR SELECT TO authenticated
 USING ((is_active AND valid_from<=now() AND (valid_until IS NULL OR valid_until>now())
  AND EXISTS (SELECT 1 FROM public.packages p WHERE p.id=package_id AND p.status='published' AND p.archived_at IS NULL AND p.published_at IS NOT NULL AND p.published_at<=now()))
  OR app_private.has_permission('catalog.pricing.manage'));
CREATE POLICY package_prices_staff_manage ON public.package_prices FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.pricing.manage')) WITH CHECK (app_private.has_permission('catalog.pricing.manage'));

CREATE POLICY discount_campaigns_anon_read ON public.discount_campaigns FOR SELECT TO anon
 USING (status='active' AND (starts_at IS NULL OR starts_at<=now()) AND (ends_at IS NULL OR ends_at>now()));
CREATE POLICY discount_campaigns_auth_read ON public.discount_campaigns FOR SELECT TO authenticated
 USING ((status='active' AND (starts_at IS NULL OR starts_at<=now()) AND (ends_at IS NULL OR ends_at>now()))
  OR app_private.has_permission('catalog.pricing.manage'));
CREATE POLICY discount_campaigns_staff_manage ON public.discount_campaigns FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.pricing.manage')) WITH CHECK (app_private.has_permission('catalog.pricing.manage'));

CREATE POLICY coupons_staff_manage ON public.coupons FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.pricing.manage')) WITH CHECK (app_private.has_permission('catalog.pricing.manage'));

CREATE POLICY discount_campaign_targets_anon_read ON public.discount_campaign_targets FOR SELECT TO anon
 USING (EXISTS (SELECT 1 FROM public.discount_campaigns c WHERE c.id=campaign_id AND c.status='active' AND (c.starts_at IS NULL OR c.starts_at<=now()) AND (c.ends_at IS NULL OR c.ends_at>now())));
CREATE POLICY discount_campaign_targets_auth_read ON public.discount_campaign_targets FOR SELECT TO authenticated
 USING (EXISTS (SELECT 1 FROM public.discount_campaigns c WHERE c.id=campaign_id AND c.status='active' AND (c.starts_at IS NULL OR c.starts_at<=now()) AND (c.ends_at IS NULL OR c.ends_at>now()))
  OR app_private.has_permission('catalog.pricing.manage'));
CREATE POLICY discount_campaign_targets_staff_manage ON public.discount_campaign_targets FOR ALL TO authenticated
 USING (app_private.has_permission('catalog.pricing.manage')) WITH CHECK (app_private.has_permission('catalog.pricing.manage'));

CREATE POLICY exchange_rates_staff_read ON public.exchange_rates FOR SELECT TO authenticated
 USING (app_private.has_permission('settings.manage') OR app_private.has_permission('finance.read'));
CREATE POLICY exchange_rates_staff_manage ON public.exchange_rates FOR ALL TO authenticated
 USING (app_private.has_permission('settings.manage')) WITH CHECK (app_private.has_permission('settings.manage'));
CREATE POLICY tax_settings_staff_read ON public.tax_settings FOR SELECT TO authenticated
 USING (app_private.has_permission('settings.manage') OR app_private.has_permission('finance.read'));
CREATE POLICY tax_settings_staff_manage ON public.tax_settings FOR ALL TO authenticated
 USING (app_private.has_permission('settings.manage')) WITH CHECK (app_private.has_permission('settings.manage'));

CREATE POLICY opportunities_staff_read ON public.opportunities FOR SELECT TO authenticated
 USING (app_private.has_permission('crm.contacts.read') OR app_private.has_permission('crm.contacts.manage'));
CREATE POLICY opportunities_staff_manage ON public.opportunities FOR ALL TO authenticated
 USING (app_private.has_permission('crm.contacts.manage')) WITH CHECK (app_private.has_permission('crm.contacts.manage'));
CREATE POLICY customer_interactions_staff_read ON public.customer_interactions FOR SELECT TO authenticated
 USING (app_private.has_permission('crm.contacts.read') OR app_private.has_permission('crm.contacts.manage'));
CREATE POLICY customer_interactions_staff_manage ON public.customer_interactions FOR ALL TO authenticated
 USING (app_private.has_permission('crm.contacts.manage')) WITH CHECK (app_private.has_permission('crm.contacts.manage'));

CREATE POLICY notifications_recipient_read ON public.notifications FOR SELECT TO authenticated
 USING (user_id=(SELECT auth.uid()));
CREATE POLICY user_notification_preferences_owner_access ON public.user_notification_preferences FOR ALL TO authenticated
 USING (user_id=(SELECT auth.uid())) WITH CHECK (user_id=(SELECT auth.uid()));
CREATE POLICY device_tokens_owner_access ON public.device_tokens FOR ALL TO authenticated
 USING (user_id=(SELECT auth.uid())) WITH CHECK (user_id=(SELECT auth.uid()));

-- Explicit grants for Data API access; row policies above remain authoritative.
GRANT SELECT ON public.product_categories,public.product_category_translations,public.products,
 public.product_translations,public.product_variants,public.product_media,public.product_prices,
 public.packages,public.package_translations,public.package_items,public.package_prices,
 public.discount_campaigns,public.discount_campaign_targets TO anon,authenticated;
GRANT INSERT,UPDATE,DELETE ON public.product_categories,public.product_category_translations,
 public.products,public.product_translations,public.product_variants,public.product_media,
 public.product_prices,public.packages,public.package_translations,public.package_items,
 public.package_prices,public.discount_campaigns,public.coupons,public.discount_campaign_targets
 TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.exchange_rates,public.tax_settings,
 public.opportunities,public.customer_interactions,public.user_notification_preferences,public.device_tokens
 TO authenticated;
GRANT SELECT ON public.notifications TO authenticated;
GRANT ALL ON public.product_categories,public.product_category_translations,public.products,
 public.product_translations,public.product_variants,public.product_media,public.product_prices,
 public.packages,public.package_translations,public.package_items,public.package_prices,
 public.discount_campaigns,public.coupons,public.discount_campaign_targets,public.exchange_rates,
 public.tax_settings,public.opportunities,public.customer_interactions,public.notifications,
 public.user_notification_preferences,public.device_tokens TO service_role;

-- No fictional product/service data, active discount, conversion rate, or tax rate is inserted.
