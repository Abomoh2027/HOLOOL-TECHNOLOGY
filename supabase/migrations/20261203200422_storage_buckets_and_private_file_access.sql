INSERT INTO public.permissions (key, module, action, description) VALUES
  ('files.read','files','read','Read files metadata and authorized objects'),
  ('files.manage','files','manage','Manage files across platform buckets')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
CROSS JOIN public.permissions p
WHERE r.key IN ('super_admin','system_admin','general_manager')
  AND p.key IN ('files.read','files.manage')
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS public.files_metadata (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text NOT NULL CHECK (bucket_id IN (
    'public-assets','portfolio-media','service-media','product-media',
    'customer-documents','quote-attachments','contract-documents',
    'project-files','support-attachments','payment-proofs','user-avatars'
  )),
  object_name text NOT NULL,
  original_file_name text NOT NULL,
  mime_type text NOT NULL,
  byte_size bigint NOT NULL CHECK (byte_size > 0),
  uploaded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  owner_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  quote_request_id uuid REFERENCES public.quote_requests(id) ON DELETE RESTRICT,
  resource_type text,
  resource_id uuid,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (bucket_id, object_name),
  CONSTRAINT files_object_name_not_blank CHECK (length(trim(object_name)) > 0),
  CONSTRAINT files_original_name_not_blank CHECK (length(trim(original_file_name)) > 0)
);

CREATE INDEX IF NOT EXISTS idx_files_metadata_uploaded_by ON public.files_metadata(uploaded_by, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_files_metadata_owner ON public.files_metadata(owner_user_id) WHERE owner_user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_files_metadata_org ON public.files_metadata(organization_id) WHERE organization_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_files_metadata_quote_request ON public.files_metadata(quote_request_id) WHERE quote_request_id IS NOT NULL;

ALTER TABLE public.files_metadata ENABLE ROW LEVEL SECURITY;

CREATE POLICY files_metadata_read_authorized ON public.files_metadata
FOR SELECT TO authenticated
USING (
  uploaded_by = (SELECT auth.uid())
  OR owner_user_id = (SELECT auth.uid())
  OR app_private.has_permission('files.read')
  OR app_private.has_permission('files.manage')
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  OR (
    quote_request_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.quote_requests qr
      WHERE qr.id = quote_request_id
        AND (
          qr.customer_user_id = (SELECT auth.uid())
          OR (qr.organization_id IS NOT NULL AND app_private.is_organization_member(qr.organization_id))
          OR app_private.has_permission('sales.quotes.read')
        )
    )
  )
  OR (bucket_id = 'public-assets' AND app_private.has_permission('settings.manage'))
  OR (bucket_id = 'portfolio-media' AND app_private.has_permission('content.manage'))
  OR (bucket_id IN ('service-media','product-media') AND app_private.has_permission('catalog.services.manage'))
  OR (bucket_id IN ('support-attachments') AND app_private.has_permission('support.manage'))
  OR (bucket_id = 'payment-proofs' AND app_private.has_permission('finance.read'))
);

CREATE POLICY files_metadata_insert_authorized ON public.files_metadata
FOR INSERT TO authenticated
WITH CHECK (
  uploaded_by = (SELECT auth.uid())
  AND (
    (bucket_id = 'public-assets' AND (app_private.has_permission('settings.manage') OR app_private.has_permission('content.manage')))
    OR (bucket_id = 'portfolio-media' AND app_private.has_permission('content.manage'))
    OR (bucket_id IN ('service-media','product-media') AND app_private.has_permission('catalog.services.manage'))
    OR (bucket_id = 'user-avatars' AND owner_user_id = (SELECT auth.uid()))
    OR (
      bucket_id IN ('customer-documents','contract-documents','project-files')
      AND organization_id IS NOT NULL
      AND (app_private.is_organization_member(organization_id) OR app_private.has_permission('files.manage') OR app_private.has_permission('crm.organizations.manage'))
    )
    OR (
      bucket_id = 'quote-attachments'
      AND quote_request_id IS NOT NULL
      AND EXISTS (
        SELECT 1 FROM public.quote_requests qr
        WHERE qr.id = quote_request_id
          AND (
            qr.customer_user_id = (SELECT auth.uid())
            OR (qr.organization_id IS NOT NULL AND app_private.is_organization_member(qr.organization_id))
            OR app_private.has_permission('sales.quotes.manage')
          )
      )
    )
    OR (
      bucket_id = 'support-attachments'
      AND (
        owner_user_id = (SELECT auth.uid())
        OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
        OR app_private.has_permission('support.manage')
      )
    )
    OR (
      bucket_id = 'payment-proofs'
      AND (
        owner_user_id = (SELECT auth.uid())
        OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
        OR app_private.has_permission('finance.manage')
      )
    )
  )
);

CREATE POLICY files_metadata_update_authorized ON public.files_metadata
FOR UPDATE TO authenticated
USING (
  uploaded_by = (SELECT auth.uid())
  OR app_private.has_permission('files.manage')
)
WITH CHECK (
  uploaded_by = (SELECT auth.uid())
  OR app_private.has_permission('files.manage')
);

CREATE POLICY files_metadata_delete_authorized ON public.files_metadata
FOR DELETE TO authenticated
USING (
  uploaded_by = (SELECT auth.uid())
  OR app_private.has_permission('files.manage')
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.files_metadata TO authenticated;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('public-assets','public-assets',true,10485760,ARRAY['image/jpeg','image/png','image/webp','image/avif','application/pdf']::text[]),
  ('portfolio-media','portfolio-media',true,52428800,ARRAY['image/jpeg','image/png','image/webp','image/avif','video/mp4','application/pdf']::text[]),
  ('service-media','service-media',true,20971520,ARRAY['image/jpeg','image/png','image/webp','image/avif','video/mp4','application/pdf']::text[]),
  ('product-media','product-media',true,20971520,ARRAY['image/jpeg','image/png','image/webp','image/avif','application/pdf']::text[]),
  ('customer-documents','customer-documents',false,26214400,ARRAY['application/pdf','image/jpeg','image/png','image/webp','text/plain','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']::text[]),
  ('quote-attachments','quote-attachments',false,15728640,ARRAY['application/pdf','image/jpeg','image/png','image/webp','text/plain','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']::text[]),
  ('contract-documents','contract-documents',false,26214400,ARRAY['application/pdf','image/jpeg','image/png','image/webp','text/plain','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']::text[]),
  ('project-files','project-files',false,26214400,ARRAY['application/pdf','image/jpeg','image/png','image/webp','text/plain','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']::text[]),
  ('support-attachments','support-attachments',false,15728640,ARRAY['application/pdf','image/jpeg','image/png','image/webp','text/plain']::text[]),
  ('payment-proofs','payment-proofs',false,10485760,ARRAY['application/pdf','image/jpeg','image/png','image/webp']::text[]),
  ('user-avatars','user-avatars',false,5242880,ARRAY['image/jpeg','image/png','image/webp','image/avif']::text[])
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS holool_storage_read_authorized ON storage.objects;
CREATE POLICY holool_storage_read_authorized ON storage.objects
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = bucket_id AND fm.object_name = name
  )
);

DROP POLICY IF EXISTS holool_storage_insert_authorized ON storage.objects;
CREATE POLICY holool_storage_insert_authorized ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = bucket_id
      AND fm.object_name = name
      AND fm.uploaded_by = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS holool_storage_update_authorized ON storage.objects;
CREATE POLICY holool_storage_update_authorized ON storage.objects
FOR UPDATE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = bucket_id AND fm.object_name = name
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = bucket_id
      AND fm.object_name = name
      AND (fm.uploaded_by = (SELECT auth.uid()) OR app_private.has_permission('files.manage'))
  )
);

DROP POLICY IF EXISTS holool_storage_delete_authorized ON storage.objects;
CREATE POLICY holool_storage_delete_authorized ON storage.objects
FOR DELETE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = bucket_id
      AND fm.object_name = name
      AND (fm.uploaded_by = (SELECT auth.uid()) OR app_private.has_permission('files.manage'))
  )
);
