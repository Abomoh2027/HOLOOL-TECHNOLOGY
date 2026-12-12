CREATE TABLE IF NOT EXISTS public.quote_internal_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_version_id uuid NOT NULL REFERENCES public.quote_versions(id) ON DELETE RESTRICT,
  note text NOT NULL,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(note)) > 0)
);
ALTER TABLE public.quote_internal_notes ENABLE ROW LEVEL SECURITY;

CREATE POLICY quote_internal_notes_read_sales ON public.quote_internal_notes
FOR SELECT TO authenticated
USING (app_private.has_permission('sales.quotes.read'));
CREATE POLICY quote_internal_notes_insert_sales ON public.quote_internal_notes
FOR INSERT TO authenticated
WITH CHECK (
  app_private.has_permission('sales.quotes.manage')
  AND created_by=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.quote_versions qv WHERE qv.id=quote_version_id)
);

REVOKE SELECT ON public.quote_versions FROM authenticated;
GRANT SELECT (
  id, quote_id, version_number, currency_code, valid_until, status,
  subtotal, discount_total, tax_total, total_amount, terms, customer_notes,
  created_at, sent_at
) ON public.quote_versions TO authenticated;
GRANT SELECT, INSERT ON public.quote_internal_notes TO authenticated;

DROP POLICY IF EXISTS task_dependencies_read_member ON public.task_dependencies;
CREATE POLICY task_dependencies_read_member ON public.task_dependencies
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.tasks t
    WHERE t.id=task_id
      AND app_private.can_access_project(t.project_id)
      AND (t.is_customer_visible OR app_private.has_permission('projects.read') OR app_private.can_manage_project(t.project_id))
  )
  AND EXISTS (
    SELECT 1 FROM public.tasks dep
    WHERE dep.id=depends_on_task_id
      AND (dep.is_customer_visible OR app_private.has_permission('projects.read') OR app_private.can_manage_project(dep.project_id))
  )
);

DROP POLICY IF EXISTS task_comments_read_member ON public.task_comments;
CREATE POLICY task_comments_read_member ON public.task_comments
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.tasks t
    WHERE t.id=task_id
      AND app_private.can_access_project(t.project_id)
      AND (
        app_private.has_permission('projects.read')
        OR app_private.can_manage_project(t.project_id)
        OR (t.is_customer_visible AND NOT is_internal)
      )
  )
);

DROP POLICY IF EXISTS task_comments_insert_member ON public.task_comments;
CREATE POLICY task_comments_insert_member ON public.task_comments
FOR INSERT TO authenticated
WITH CHECK (
  created_by=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.tasks t
    WHERE t.id=task_id
      AND app_private.can_access_project(t.project_id)
      AND (
        app_private.has_permission('projects.read')
        OR app_private.can_manage_project(t.project_id)
        OR (t.is_customer_visible AND NOT is_internal)
      )
  )
);

DROP POLICY IF EXISTS task_status_history_read_member ON public.task_status_history;
CREATE POLICY task_status_history_read_member ON public.task_status_history
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.tasks t
    WHERE t.id=task_id
      AND app_private.can_access_project(t.project_id)
      AND (t.is_customer_visible OR app_private.has_permission('projects.read') OR app_private.can_manage_project(t.project_id))
  )
);

CREATE OR REPLACE FUNCTION app_private.guard_assignee_task_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.assigned_to=(SELECT auth.uid())
     AND NOT app_private.can_manage_project(OLD.project_id) THEN
    IF NEW.project_id IS DISTINCT FROM OLD.project_id
      OR NEW.milestone_id IS DISTINCT FROM OLD.milestone_id
      OR NEW.parent_task_id IS DISTINCT FROM OLD.parent_task_id
      OR NEW.title IS DISTINCT FROM OLD.title
      OR NEW.description IS DISTINCT FROM OLD.description
      OR NEW.priority IS DISTINCT FROM OLD.priority
      OR NEW.assigned_to IS DISTINCT FROM OLD.assigned_to
      OR NEW.created_by IS DISTINCT FROM OLD.created_by
      OR NEW.start_date IS DISTINCT FROM OLD.start_date
      OR NEW.due_date IS DISTINCT FROM OLD.due_date
      OR NEW.weight IS DISTINCT FROM OLD.weight
      OR NEW.is_customer_visible IS DISTINCT FROM OLD.is_customer_visible
      OR NEW.sort_order IS DISTINCT FROM OLD.sort_order THEN
      RAISE EXCEPTION 'Assigned staff may only update task status and completion fields';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.guard_assignee_task_update() FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER IF EXISTS guard_assignee_task_update ON public.tasks;
CREATE TRIGGER guard_assignee_task_update
BEFORE UPDATE ON public.tasks
FOR EACH ROW EXECUTE FUNCTION app_private.guard_assignee_task_update();
