CREATE OR REPLACE FUNCTION app_private.assign_contact_reference()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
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

WITH sectors(slug, sort_order, name_ar, name_en) AS (
  VALUES
  ('government',10,'المؤسسات الحكومية','Government Organizations'),
  ('private-business',20,'المؤسسات الخاصة','Private Organizations'),
  ('education',30,'التعليم','Education'),
  ('healthcare',40,'الصحة','Healthcare'),
  ('tourism-hotels',50,'السياحة والفنادق','Tourism & Hotels'),
  ('restaurants',60,'المطاعم','Restaurants'),
  ('commerce-retail',70,'التجارة والتجزئة','Commerce & Retail'),
  ('ecommerce',80,'التجارة الإلكترونية','E-commerce'),
  ('industry',90,'الصناعة','Industry'),
  ('telecommunications',100,'الاتصالات','Telecommunications'),
  ('construction-engineering',110,'المقاولات والمشاريع الهندسية','Construction & Engineering')
),
upserted AS (
  INSERT INTO public.sectors (slug, sort_order, is_active)
  SELECT slug, sort_order, true FROM sectors
  ON CONFLICT (slug) DO UPDATE SET sort_order=EXCLUDED.sort_order
  RETURNING id,slug
)
INSERT INTO public.sector_translations (sector_id,locale,name)
SELECT u.id,l.locale,CASE WHEN l.locale='ar' THEN s.name_ar ELSE s.name_en END
FROM upserted u JOIN sectors s ON s.slug=u.slug
CROSS JOIN (VALUES ('ar'::text),('en'::text)) l(locale)
ON CONFLICT (sector_id,locale) DO NOTHING;

INSERT INTO public.cms_pages (page_key,status,is_homepage,sort_order)
VALUES
 ('home','draft',true,0),
 ('about','draft',false,10),
 ('services','draft',false,20),
 ('products','draft',false,30),
 ('packages','draft',false,40),
 ('sectors','draft',false,50),
 ('projects','draft',false,60),
 ('success-stories','draft',false,70),
 ('news','draft',false,80),
 ('contact','draft',false,90),
 ('faq','draft',false,100),
 ('quote-request','draft',false,110),
 ('privacy-policy','draft',false,120),
 ('terms-of-use','draft',false,130),
 ('refund-policy','draft',false,140),
 ('payment-terms','draft',false,150),
 ('sla','draft',false,160)
ON CONFLICT (page_key) DO NOTHING;

WITH categories(slug, sort_order, name_ar, name_en) AS (
  VALUES
  ('technology-news',10,'الأخبار التقنية','Technology News'),
  ('technical-guides',20,'الأدلة التقنية','Technical Guides'),
  ('knowledge-base',30,'المعرفة التقنية','Technical Knowledge'),
  ('case-studies',40,'دراسات الحالة','Case Studies')
),
upserted AS (
  INSERT INTO public.article_categories (slug,sort_order,is_active)
  SELECT slug,sort_order,true FROM categories
  ON CONFLICT (slug) DO UPDATE SET sort_order=EXCLUDED.sort_order
  RETURNING id,slug
)
INSERT INTO public.article_category_translations (category_id,locale,name)
SELECT u.id,l.locale,CASE WHEN l.locale='ar' THEN c.name_ar ELSE c.name_en END
FROM upserted u JOIN categories c ON c.slug=u.slug
CROSS JOIN (VALUES ('ar'::text),('en'::text)) l(locale)
ON CONFLICT (category_id,locale) DO NOTHING;
