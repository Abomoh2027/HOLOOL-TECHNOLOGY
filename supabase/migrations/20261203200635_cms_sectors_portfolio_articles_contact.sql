INSERT INTO public.permissions (key, module, action, description) VALUES
  ('crm.contacts.read','crm.contacts','read','Read contact messages'),
  ('crm.contacts.manage','crm.contacts','manage','Process contact messages')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r CROSS JOIN public.permissions p
WHERE r.key IN ('super_admin','system_admin','general_manager','sales_manager','sales_employee')
  AND p.key IN ('crm.contacts.read','crm.contacts.manage')
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS public.sectors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  sort_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT sectors_slug_format CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$')
);

CREATE TABLE IF NOT EXISTS public.sector_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sector_id uuid NOT NULL REFERENCES public.sectors(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  name text NOT NULL,
  description text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (sector_id, locale),
  CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.sector_services (
  sector_id uuid NOT NULL REFERENCES public.sectors(id) ON DELETE CASCADE,
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
  sort_order integer NOT NULL DEFAULT 0,
  PRIMARY KEY (sector_id, service_id)
);

CREATE TABLE IF NOT EXISTS public.cms_pages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  page_key text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
  is_homepage boolean NOT NULL DEFAULT false,
  sort_order integer NOT NULL DEFAULT 0,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.cms_page_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  page_id uuid NOT NULL REFERENCES public.cms_pages(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  slug text NOT NULL,
  title text NOT NULL,
  excerpt text,
  body jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(body) = 'array'),
  seo_title text,
  seo_description text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (page_id, locale),
  UNIQUE (locale, slug),
  CHECK (length(trim(slug)) > 0),
  CHECK (length(trim(title)) > 0)
);

CREATE TABLE IF NOT EXISTS public.portfolio_projects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  sector_id uuid REFERENCES public.sectors(id) ON DELETE SET NULL,
  project_type text,
  city text,
  country_code text,
  client_display_name text,
  client_public_consent boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','review','published','archived')),
  started_on date,
  completed_on date,
  duration_days integer CHECK (duration_days IS NULL OR duration_days >= 0),
  verified_results jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(verified_results) = 'array'),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT portfolio_slug_format CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  CONSTRAINT portfolio_client_consent CHECK (client_display_name IS NULL OR client_public_consent),
  CONSTRAINT portfolio_dates_check CHECK (completed_on IS NULL OR started_on IS NULL OR completed_on >= started_on)
);

CREATE TABLE IF NOT EXISTS public.portfolio_project_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES public.portfolio_projects(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  name text NOT NULL,
  summary text,
  challenge text,
  solution text,
  scope_of_work jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(scope_of_work) = 'array'),
  technologies jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(technologies) = 'array'),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (project_id, locale),
  CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.article_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  sort_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.article_category_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id uuid NOT NULL REFERENCES public.article_categories(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  name text NOT NULL,
  description text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (category_id, locale),
  CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.articles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id uuid REFERENCES public.article_categories(id) ON DELETE SET NULL,
  slug text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','review','published','archived')),
  author_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.article_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  article_id uuid NOT NULL REFERENCES public.articles(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  title text NOT NULL,
  excerpt text,
  body jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(body) = 'array'),
  seo_title text,
  seo_description text,
  keywords jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(keywords) = 'array'),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (article_id, locale),
  CHECK (length(trim(title)) > 0)
);

CREATE TABLE IF NOT EXISTS public.faqs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_key text,
  sort_order integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.faq_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  faq_id uuid NOT NULL REFERENCES public.faqs(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  question text NOT NULL,
  answer text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (faq_id, locale),
  CHECK (length(trim(question)) > 0),
  CHECK (length(trim(answer)) > 0)
);

CREATE TABLE IF NOT EXISTS public.banners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  placement_key text NOT NULL,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
  image_path text,
  target_url text,
  starts_at timestamptz,
  ends_at timestamptz,
  sort_order integer NOT NULL DEFAULT 0,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at > starts_at)
);

CREATE TABLE IF NOT EXISTS public.banner_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  banner_id uuid NOT NULL REFERENCES public.banners(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  title text,
  subtitle text,
  button_label text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (banner_id, locale)
);

CREATE TABLE IF NOT EXISTS public.announcements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
  starts_at timestamptz,
  ends_at timestamptz,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at > starts_at)
);

CREATE TABLE IF NOT EXISTS public.announcement_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  announcement_id uuid NOT NULL REFERENCES public.announcements(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  title text NOT NULL,
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (announcement_id, locale),
  CHECK (length(trim(title)) > 0),
  CHECK (length(trim(body)) > 0)
);

CREATE TABLE IF NOT EXISTS public.contact_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_code text NOT NULL UNIQUE,
  sender_name text NOT NULL,
  email text,
  phone text,
  subject text NOT NULL,
  message text NOT NULL,
  preferred_contact_method text NOT NULL DEFAULT 'email'
    CHECK (preferred_contact_method IN ('phone','whatsapp','email')),
  status text NOT NULL DEFAULT 'new'
    CHECK (status IN ('new','under_review','replied','converted','closed','spam')),
  assigned_to uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  internal_notes text,
  source text NOT NULL DEFAULT 'website' CHECK (source IN ('website','android','other')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(sender_name)) >= 2),
  CHECK (length(trim(subject)) >= 2),
  CHECK (length(trim(message)) >= 5)
);

CREATE SEQUENCE IF NOT EXISTS public.contact_message_reference_seq;

CREATE OR REPLACE FUNCTION app_private.assign_contact_reference()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  NEW.reference_code := 'CM-' || to_char(now(), 'YYYYMMDD') || '-' ||
    lpad(nextval('public.contact_message_reference_seq')::text, 6, '0');
  NEW.status := 'new';
  NEW.assigned_to := NULL;
  NEW.internal_notes := NULL;
  NEW.created_at := now();
  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.assign_contact_reference() FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_sector_services_service ON public.sector_services(service_id);
CREATE INDEX IF NOT EXISTS idx_cms_page_translations_slug ON public.cms_page_translations(locale, slug);
CREATE INDEX IF NOT EXISTS idx_portfolio_projects_sector_status ON public.portfolio_projects(sector_id, status, completed_on DESC);
CREATE INDEX IF NOT EXISTS idx_articles_status_published ON public.articles(status, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_faqs_status_sort ON public.faqs(status, sort_order);
CREATE INDEX IF NOT EXISTS idx_banners_placement_status ON public.banners(placement_key, status, sort_order);
CREATE INDEX IF NOT EXISTS idx_contact_messages_status_created ON public.contact_messages(status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_contact_messages_assigned ON public.contact_messages(assigned_to, status);

DO $do$
DECLARE
  table_name text;
BEGIN
  FOREACH table_name IN ARRAY ARRAY[
    'sectors','sector_translations','cms_pages','cms_page_translations',
    'portfolio_projects','portfolio_project_translations','article_categories',
    'article_category_translations','articles','article_translations',
    'faqs','faq_translations','banners','banner_translations',
    'announcements','announcement_translations','contact_messages'
  ]
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', table_name);
  END LOOP;
END
$do$;

CREATE POLICY sectors_read_anon ON public.sectors
FOR SELECT TO anon USING (is_active);
CREATE POLICY sectors_read_authenticated ON public.sectors
FOR SELECT TO authenticated USING (is_active OR app_private.has_permission('content.manage'));
CREATE POLICY sectors_insert_content ON public.sectors
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY sectors_update_content ON public.sectors
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY sectors_delete_content ON public.sectors
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY sector_translations_read_anon ON public.sector_translations
FOR SELECT TO anon USING (EXISTS (SELECT 1 FROM public.sectors s WHERE s.id=sector_id AND s.is_active));
CREATE POLICY sector_translations_read_authenticated ON public.sector_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.sectors s WHERE s.id=sector_id AND (s.is_active OR app_private.has_permission('content.manage')))
);
CREATE POLICY sector_translations_insert_content ON public.sector_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY sector_translations_update_content ON public.sector_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY sector_translations_delete_content ON public.sector_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY sector_services_read_anon ON public.sector_services
FOR SELECT TO anon USING (
  EXISTS (SELECT 1 FROM public.sectors s WHERE s.id=sector_id AND s.is_active)
  AND EXISTS (SELECT 1 FROM public.services v WHERE v.id=service_id AND v.status='published')
);
CREATE POLICY sector_services_read_authenticated ON public.sector_services
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.sectors s WHERE s.id=sector_id AND (s.is_active OR app_private.has_permission('content.manage')))
);
CREATE POLICY sector_services_insert_content ON public.sector_services
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY sector_services_update_content ON public.sector_services
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY sector_services_delete_content ON public.sector_services
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY cms_pages_read_anon ON public.cms_pages
FOR SELECT TO anon USING (status='published');
CREATE POLICY cms_pages_read_authenticated ON public.cms_pages
FOR SELECT TO authenticated USING (status='published' OR app_private.has_permission('content.manage'));
CREATE POLICY cms_pages_insert_content ON public.cms_pages
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY cms_pages_update_content ON public.cms_pages
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY cms_pages_delete_content ON public.cms_pages
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY cms_page_translations_read_anon ON public.cms_page_translations
FOR SELECT TO anon USING (EXISTS (SELECT 1 FROM public.cms_pages p WHERE p.id=page_id AND p.status='published'));
CREATE POLICY cms_page_translations_read_authenticated ON public.cms_page_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.cms_pages p WHERE p.id=page_id AND (p.status='published' OR app_private.has_permission('content.manage')))
);
CREATE POLICY cms_page_translations_insert_content ON public.cms_page_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY cms_page_translations_update_content ON public.cms_page_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY cms_page_translations_delete_content ON public.cms_page_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY portfolio_projects_read_anon ON public.portfolio_projects
FOR SELECT TO anon USING (status='published');
CREATE POLICY portfolio_projects_read_authenticated ON public.portfolio_projects
FOR SELECT TO authenticated USING (status='published' OR app_private.has_permission('content.manage'));
CREATE POLICY portfolio_projects_insert_content ON public.portfolio_projects
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY portfolio_projects_update_content ON public.portfolio_projects
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY portfolio_projects_delete_content ON public.portfolio_projects
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY portfolio_translations_read_anon ON public.portfolio_project_translations
FOR SELECT TO anon USING (EXISTS (SELECT 1 FROM public.portfolio_projects p WHERE p.id=project_id AND p.status='published'));
CREATE POLICY portfolio_translations_read_authenticated ON public.portfolio_project_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.portfolio_projects p WHERE p.id=project_id AND (p.status='published' OR app_private.has_permission('content.manage')))
);
CREATE POLICY portfolio_translations_insert_content ON public.portfolio_project_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY portfolio_translations_update_content ON public.portfolio_project_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY portfolio_translations_delete_content ON public.portfolio_project_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY article_categories_read_anon ON public.article_categories
FOR SELECT TO anon USING (is_active);
CREATE POLICY article_categories_read_authenticated ON public.article_categories
FOR SELECT TO authenticated USING (is_active OR app_private.has_permission('content.manage'));
CREATE POLICY article_categories_insert_content ON public.article_categories
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY article_categories_update_content ON public.article_categories
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY article_categories_delete_content ON public.article_categories
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY article_category_translations_read_anon ON public.article_category_translations
FOR SELECT TO anon USING (EXISTS (SELECT 1 FROM public.article_categories c WHERE c.id=category_id AND c.is_active));
CREATE POLICY article_category_translations_read_authenticated ON public.article_category_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.article_categories c WHERE c.id=category_id AND (c.is_active OR app_private.has_permission('content.manage')))
);
CREATE POLICY article_category_translations_insert_content ON public.article_category_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY article_category_translations_update_content ON public.article_category_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY article_category_translations_delete_content ON public.article_category_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY articles_read_anon ON public.articles
FOR SELECT TO anon USING (status='published' AND published_at IS NOT NULL AND published_at <= now());
CREATE POLICY articles_read_authenticated ON public.articles
FOR SELECT TO authenticated USING (
  (status='published' AND published_at IS NOT NULL AND published_at <= now())
  OR app_private.has_permission('content.manage')
);
CREATE POLICY articles_insert_content ON public.articles
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY articles_update_content ON public.articles
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY articles_delete_content ON public.articles
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY article_translations_read_anon ON public.article_translations
FOR SELECT TO anon USING (
  EXISTS (SELECT 1 FROM public.articles a WHERE a.id=article_id AND a.status='published' AND a.published_at IS NOT NULL AND a.published_at <= now())
);
CREATE POLICY article_translations_read_authenticated ON public.article_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.articles a WHERE a.id=article_id AND (
    (a.status='published' AND a.published_at IS NOT NULL AND a.published_at <= now())
    OR app_private.has_permission('content.manage')
  ))
);
CREATE POLICY article_translations_insert_content ON public.article_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY article_translations_update_content ON public.article_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY article_translations_delete_content ON public.article_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY faqs_read_anon ON public.faqs
FOR SELECT TO anon USING (status='published');
CREATE POLICY faqs_read_authenticated ON public.faqs
FOR SELECT TO authenticated USING (status='published' OR app_private.has_permission('content.manage'));
CREATE POLICY faqs_insert_content ON public.faqs
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY faqs_update_content ON public.faqs
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY faqs_delete_content ON public.faqs
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY faq_translations_read_anon ON public.faq_translations
FOR SELECT TO anon USING (EXISTS (SELECT 1 FROM public.faqs f WHERE f.id=faq_id AND f.status='published'));
CREATE POLICY faq_translations_read_authenticated ON public.faq_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.faqs f WHERE f.id=faq_id AND (f.status='published' OR app_private.has_permission('content.manage')))
);
CREATE POLICY faq_translations_insert_content ON public.faq_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY faq_translations_update_content ON public.faq_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY faq_translations_delete_content ON public.faq_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY banners_read_anon ON public.banners
FOR SELECT TO anon USING (
  status='published' AND (starts_at IS NULL OR starts_at <= now()) AND (ends_at IS NULL OR ends_at > now())
);
CREATE POLICY banners_read_authenticated ON public.banners
FOR SELECT TO authenticated USING (
  (status='published' AND (starts_at IS NULL OR starts_at <= now()) AND (ends_at IS NULL OR ends_at > now()))
  OR app_private.has_permission('content.manage')
);
CREATE POLICY banners_insert_content ON public.banners
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY banners_update_content ON public.banners
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY banners_delete_content ON public.banners
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY banner_translations_read_anon ON public.banner_translations
FOR SELECT TO anon USING (
  EXISTS (SELECT 1 FROM public.banners b WHERE b.id=banner_id AND b.status='published'
    AND (b.starts_at IS NULL OR b.starts_at <= now()) AND (b.ends_at IS NULL OR b.ends_at > now()))
);
CREATE POLICY banner_translations_read_authenticated ON public.banner_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.banners b WHERE b.id=banner_id AND (
    (b.status='published' AND (b.starts_at IS NULL OR b.starts_at <= now()) AND (b.ends_at IS NULL OR b.ends_at > now()))
    OR app_private.has_permission('content.manage')
  ))
);
CREATE POLICY banner_translations_insert_content ON public.banner_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY banner_translations_update_content ON public.banner_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY banner_translations_delete_content ON public.banner_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY announcements_read_anon ON public.announcements
FOR SELECT TO anon USING (
  status='published' AND (starts_at IS NULL OR starts_at <= now()) AND (ends_at IS NULL OR ends_at > now())
);
CREATE POLICY announcements_read_authenticated ON public.announcements
FOR SELECT TO authenticated USING (
  (status='published' AND (starts_at IS NULL OR starts_at <= now()) AND (ends_at IS NULL OR ends_at > now()))
  OR app_private.has_permission('content.manage')
);
CREATE POLICY announcements_insert_content ON public.announcements
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY announcements_update_content ON public.announcements
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY announcements_delete_content ON public.announcements
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY announcement_translations_read_anon ON public.announcement_translations
FOR SELECT TO anon USING (
  EXISTS (SELECT 1 FROM public.announcements a WHERE a.id=announcement_id AND a.status='published'
    AND (a.starts_at IS NULL OR a.starts_at <= now()) AND (a.ends_at IS NULL OR a.ends_at > now()))
);
CREATE POLICY announcement_translations_read_authenticated ON public.announcement_translations
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.announcements a WHERE a.id=announcement_id AND (
    (a.status='published' AND (a.starts_at IS NULL OR a.starts_at <= now()) AND (a.ends_at IS NULL OR a.ends_at > now()))
    OR app_private.has_permission('content.manage')
  ))
);
CREATE POLICY announcement_translations_insert_content ON public.announcement_translations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY announcement_translations_update_content ON public.announcement_translations
FOR UPDATE TO authenticated USING (app_private.has_permission('content.manage'))
WITH CHECK (app_private.has_permission('content.manage'));
CREATE POLICY announcement_translations_delete_content ON public.announcement_translations
FOR DELETE TO authenticated USING (app_private.has_permission('content.manage'));

CREATE POLICY contact_messages_submit_anon ON public.contact_messages
FOR INSERT TO anon WITH CHECK (
  status='new' AND assigned_to IS NULL AND internal_notes IS NULL AND source='website'
);
CREATE POLICY contact_messages_submit_authenticated ON public.contact_messages
FOR INSERT TO authenticated WITH CHECK (
  status='new' AND assigned_to IS NULL AND internal_notes IS NULL AND source IN ('website','android')
);
CREATE POLICY contact_messages_read_authorized ON public.contact_messages
FOR SELECT TO authenticated USING (app_private.has_permission('crm.contacts.read'));
CREATE POLICY contact_messages_update_authorized ON public.contact_messages
FOR UPDATE TO authenticated USING (app_private.has_permission('crm.contacts.manage'))
WITH CHECK (app_private.has_permission('crm.contacts.manage'));

GRANT SELECT ON public.sectors, public.sector_translations, public.sector_services,
  public.cms_pages, public.cms_page_translations, public.portfolio_projects,
  public.portfolio_project_translations, public.article_categories,
  public.article_category_translations, public.articles, public.article_translations,
  public.faqs, public.faq_translations, public.banners, public.banner_translations,
  public.announcements, public.announcement_translations TO anon, authenticated;
GRANT INSERT ON public.contact_messages TO anon, authenticated;
GRANT SELECT, UPDATE ON public.contact_messages TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.sectors, public.sector_translations, public.sector_services,
  public.cms_pages, public.cms_page_translations, public.portfolio_projects,
  public.portfolio_project_translations, public.article_categories,
  public.article_category_translations, public.articles, public.article_translations,
  public.faqs, public.faq_translations, public.banners, public.banner_translations,
  public.announcements, public.announcement_translations TO authenticated;

DROP TRIGGER IF EXISTS set_sectors_updated_at ON public.sectors;
CREATE TRIGGER set_sectors_updated_at BEFORE UPDATE ON public.sectors
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_sector_translations_updated_at ON public.sector_translations;
CREATE TRIGGER set_sector_translations_updated_at BEFORE UPDATE ON public.sector_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_cms_pages_updated_at ON public.cms_pages;
CREATE TRIGGER set_cms_pages_updated_at BEFORE UPDATE ON public.cms_pages
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_cms_page_translations_updated_at ON public.cms_page_translations;
CREATE TRIGGER set_cms_page_translations_updated_at BEFORE UPDATE ON public.cms_page_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_portfolio_projects_updated_at ON public.portfolio_projects;
CREATE TRIGGER set_portfolio_projects_updated_at BEFORE UPDATE ON public.portfolio_projects
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_portfolio_project_translations_updated_at ON public.portfolio_project_translations;
CREATE TRIGGER set_portfolio_project_translations_updated_at BEFORE UPDATE ON public.portfolio_project_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_article_categories_updated_at ON public.article_categories;
CREATE TRIGGER set_article_categories_updated_at BEFORE UPDATE ON public.article_categories
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_article_category_translations_updated_at ON public.article_category_translations;
CREATE TRIGGER set_article_category_translations_updated_at BEFORE UPDATE ON public.article_category_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_articles_updated_at ON public.articles;
CREATE TRIGGER set_articles_updated_at BEFORE UPDATE ON public.articles
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_article_translations_updated_at ON public.article_translations;
CREATE TRIGGER set_article_translations_updated_at BEFORE UPDATE ON public.article_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_faqs_updated_at ON public.faqs;
CREATE TRIGGER set_faqs_updated_at BEFORE UPDATE ON public.faqs
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_faq_translations_updated_at ON public.faq_translations;
CREATE TRIGGER set_faq_translations_updated_at BEFORE UPDATE ON public.faq_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_banners_updated_at ON public.banners;
CREATE TRIGGER set_banners_updated_at BEFORE UPDATE ON public.banners
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_banner_translations_updated_at ON public.banner_translations;
CREATE TRIGGER set_banner_translations_updated_at BEFORE UPDATE ON public.banner_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_announcements_updated_at ON public.announcements;
CREATE TRIGGER set_announcements_updated_at BEFORE UPDATE ON public.announcements
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_announcement_translations_updated_at ON public.announcement_translations;
CREATE TRIGGER set_announcement_translations_updated_at BEFORE UPDATE ON public.announcement_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_contact_messages_updated_at ON public.contact_messages;
CREATE TRIGGER set_contact_messages_updated_at BEFORE UPDATE ON public.contact_messages
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS assign_contact_reference_before_insert ON public.contact_messages;
CREATE TRIGGER assign_contact_reference_before_insert BEFORE INSERT ON public.contact_messages
FOR EACH ROW EXECUTE FUNCTION app_private.assign_contact_reference();

DROP TRIGGER IF EXISTS audit_files_metadata ON public.files_metadata;
CREATE TRIGGER audit_files_metadata AFTER INSERT OR UPDATE OR DELETE ON public.files_metadata
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
DROP TRIGGER IF EXISTS audit_cms_pages ON public.cms_pages;
CREATE TRIGGER audit_cms_pages AFTER INSERT OR UPDATE OR DELETE ON public.cms_pages
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
DROP TRIGGER IF EXISTS audit_portfolio_projects ON public.portfolio_projects;
CREATE TRIGGER audit_portfolio_projects AFTER INSERT OR UPDATE OR DELETE ON public.portfolio_projects
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
DROP TRIGGER IF EXISTS audit_articles ON public.articles;
CREATE TRIGGER audit_articles AFTER INSERT OR UPDATE OR DELETE ON public.articles
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
