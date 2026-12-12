DROP POLICY IF EXISTS files_metadata_read_authorized ON public.files_metadata;
CREATE POLICY files_metadata_read_authorized ON public.files_metadata
FOR SELECT TO authenticated
USING (
  uploaded_by = (SELECT auth.uid())
  OR owner_user_id = (SELECT auth.uid())
  OR app_private.has_permission('files.read')
  OR app_private.has_permission('files.manage')
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  OR (
    bucket_id='project-files'
    AND resource_type='project'
    AND resource_id IS NOT NULL
    AND app_private.can_access_project(resource_id)
  )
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

DROP POLICY IF EXISTS files_metadata_insert_authorized ON public.files_metadata;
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
      bucket_id IN ('customer-documents','contract-documents')
      AND organization_id IS NOT NULL
      AND (app_private.is_organization_member(organization_id) OR app_private.has_permission('files.manage') OR app_private.has_permission('crm.organizations.manage'))
    )
    OR (
      bucket_id = 'project-files'
      AND resource_type='project'
      AND resource_id IS NOT NULL
      AND split_part(object_name,'/',1)=resource_id::text
      AND app_private.can_manage_project(resource_id)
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
