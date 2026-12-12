DROP POLICY IF EXISTS holool_storage_read_authorized ON storage.objects;
CREATE POLICY holool_storage_read_authorized ON storage.objects
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = objects.bucket_id
      AND fm.object_name = objects.name
  )
);

DROP POLICY IF EXISTS holool_storage_insert_authorized ON storage.objects;
CREATE POLICY holool_storage_insert_authorized ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = objects.bucket_id
      AND fm.object_name = objects.name
      AND fm.uploaded_by = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS holool_storage_update_authorized ON storage.objects;
CREATE POLICY holool_storage_update_authorized ON storage.objects
FOR UPDATE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = objects.bucket_id
      AND fm.object_name = objects.name
      AND (fm.uploaded_by = (SELECT auth.uid()) OR app_private.has_permission('files.manage'))
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = objects.bucket_id
      AND fm.object_name = objects.name
      AND (fm.uploaded_by = (SELECT auth.uid()) OR app_private.has_permission('files.manage'))
  )
);

DROP POLICY IF EXISTS holool_storage_delete_authorized ON storage.objects;
CREATE POLICY holool_storage_delete_authorized ON storage.objects
FOR DELETE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.files_metadata fm
    WHERE fm.bucket_id = objects.bucket_id
      AND fm.object_name = objects.name
      AND (fm.uploaded_by = (SELECT auth.uid()) OR app_private.has_permission('files.manage'))
  )
);

DROP POLICY IF EXISTS files_metadata_update_authorized ON public.files_metadata;
CREATE POLICY files_metadata_update_authorized ON public.files_metadata
FOR UPDATE TO authenticated
USING (app_private.has_permission('files.manage'))
WITH CHECK (app_private.has_permission('files.manage'));
