CREATE TABLE IF NOT EXISTS public.projects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_code text NOT NULL UNIQUE,
  quote_id uuid REFERENCES public.quotes(id) ON DELETE SET NULL,
  customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  name text NOT NULL,
  description text,
  status text NOT NULL DEFAULT 'planning'
    CHECK (status IN ('planning','in_progress','on_hold','delayed','completed','cancelled')),
  priority text NOT NULL DEFAULT 'normal'
    CHECK (priority IN ('low','normal','high','urgent')),
  manager_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  contract_value numeric(18,4) CHECK (contract_value IS NULL OR contract_value >= 0),
  currency_code text REFERENCES public.currencies(code) ON DELETE RESTRICT,
  start_date date,
  target_end_date date,
  completed_at timestamptz,
  progress_percent numeric(5,2) NOT NULL DEFAULT 0
    CHECK (progress_percent >= 0 AND progress_percent <= 100),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  archived_at timestamptz,
  CHECK (length(trim(name)) > 0),
  CHECK (customer_user_id IS NOT NULL OR organization_id IS NOT NULL),
  CHECK (target_end_date IS NULL OR start_date IS NULL OR target_end_date >= start_date)
);

CREATE TABLE IF NOT EXISTS public.project_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  member_role text NOT NULL DEFAULT 'member'
    CHECK (member_role IN ('manager','member','viewer')),
  added_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (project_id,user_id)
);

CREATE TABLE IF NOT EXISTS public.project_milestones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  name text NOT NULL,
  description text,
  status text NOT NULL DEFAULT 'upcoming'
    CHECK (status IN ('upcoming','in_progress','completed','delayed','cancelled')),
  due_date date,
  completed_at timestamptz,
  sort_order integer NOT NULL DEFAULT 0,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  milestone_id uuid REFERENCES public.project_milestones(id) ON DELETE SET NULL,
  parent_task_id uuid REFERENCES public.tasks(id) ON DELETE RESTRICT,
  title text NOT NULL,
  description text,
  status text NOT NULL DEFAULT 'todo'
    CHECK (status IN ('todo','in_progress','blocked','completed','cancelled')),
  priority text NOT NULL DEFAULT 'normal'
    CHECK (priority IN ('low','normal','high','urgent')),
  assigned_to uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  start_date date,
  due_date date,
  completed_at timestamptz,
  weight numeric(8,2) NOT NULL DEFAULT 1 CHECK (weight > 0),
  is_customer_visible boolean NOT NULL DEFAULT false,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(title)) > 0),
  CHECK (due_date IS NULL OR start_date IS NULL OR due_date >= start_date)
);

CREATE TABLE IF NOT EXISTS public.task_dependencies (
  task_id uuid NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
  depends_on_task_id uuid NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (task_id,depends_on_task_id),
  CHECK (task_id <> depends_on_task_id)
);

CREATE TABLE IF NOT EXISTS public.task_comments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id uuid NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  body text NOT NULL,
  is_internal boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(body)) > 0)
);

CREATE TABLE IF NOT EXISTS public.project_updates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  visibility text NOT NULL DEFAULT 'customer'
    CHECK (visibility IN ('customer','internal')),
  title text NOT NULL,
  body text NOT NULL,
  progress_snapshot numeric(5,2)
    CHECK (progress_snapshot IS NULL OR (progress_snapshot >= 0 AND progress_snapshot <= 100)),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(title)) > 0),
  CHECK (length(trim(body)) > 0)
);

CREATE TABLE IF NOT EXISTS public.project_deliverables (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  file_metadata_id uuid REFERENCES public.files_metadata(id) ON DELETE RESTRICT,
  title text NOT NULL,
  description text,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','review','published','archived')),
  uploaded_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(title)) > 0)
);

CREATE TABLE IF NOT EXISTS public.project_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES public.projects(id) ON DELETE RESTRICT,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.task_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id uuid NOT NULL REFERENCES public.tasks(id) ON DELETE RESTRICT,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE SEQUENCE IF NOT EXISTS public.project_code_seq;

CREATE OR REPLACE FUNCTION app_private.assign_project_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  NEW.project_code := 'PJ-' || to_char(now(), 'YYYYMMDD') || '-' ||
    lpad(nextval('public.project_code_seq')::text, 6, '0');
  NEW.created_at := now();
  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.can_access_project(target_project_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.id = target_project_id
      AND (
        p.customer_user_id = (SELECT auth.uid())
        OR (p.organization_id IS NOT NULL AND app_private.is_organization_member(p.organization_id))
        OR p.manager_user_id = (SELECT auth.uid())
        OR EXISTS (
          SELECT 1 FROM public.project_members pm
          WHERE pm.project_id=p.id AND pm.user_id=(SELECT auth.uid())
        )
        OR app_private.has_permission('projects.read')
        OR app_private.has_permission('projects.manage')
      )
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.can_manage_project(target_project_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.id=target_project_id
      AND (
        p.manager_user_id=(SELECT auth.uid())
        OR app_private.has_permission('projects.manage')
        OR EXISTS (
          SELECT 1 FROM public.project_members pm
          WHERE pm.project_id=p.id AND pm.user_id=(SELECT auth.uid()) AND pm.member_role='manager'
        )
      )
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.recalculate_project_progress()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  target_project uuid;
BEGIN
  target_project := COALESCE(NEW.project_id,OLD.project_id);
  UPDATE public.projects p
  SET progress_percent = COALESCE((
    SELECT round(
      100.0 * COALESCE(sum(t.weight) FILTER (WHERE t.status='completed'),0)
      / NULLIF(sum(t.weight) FILTER (WHERE t.status <> 'cancelled'),0),
      2
    )
    FROM public.tasks t
    WHERE t.project_id=target_project
  ),0),
  updated_at=now()
  WHERE p.id=target_project;
  RETURN COALESCE(NEW,OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.track_project_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.project_status_history(project_id,from_status,to_status,changed_by)
    VALUES(NEW.id,NULL,NEW.status,auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.project_status_history(project_id,from_status,to_status,changed_by)
    VALUES(NEW.id,OLD.status,NEW.status,auth.uid());
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.track_task_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.task_status_history(task_id,from_status,to_status,changed_by)
    VALUES(NEW.id,NULL,NEW.status,auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.task_status_history(task_id,from_status,to_status,changed_by)
    VALUES(NEW.id,OLD.status,NEW.status,auth.uid());
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.assign_project_code() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.can_access_project(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION app_private.can_manage_project(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION app_private.recalculate_project_progress() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.track_project_status() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.track_task_status() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_private.can_access_project(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.can_manage_project(uuid) TO authenticated;

CREATE INDEX IF NOT EXISTS idx_projects_customer_created ON public.projects(customer_user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_projects_org_created ON public.projects(organization_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_projects_manager_status ON public.projects(manager_user_id,status);
CREATE INDEX IF NOT EXISTS idx_project_members_user_project ON public.project_members(user_id,project_id);
CREATE INDEX IF NOT EXISTS idx_project_milestones_project_sort ON public.project_milestones(project_id,sort_order);
CREATE INDEX IF NOT EXISTS idx_tasks_project_status_due ON public.tasks(project_id,status,due_date);
CREATE INDEX IF NOT EXISTS idx_tasks_assigned_status_due ON public.tasks(assigned_to,status,due_date);
CREATE INDEX IF NOT EXISTS idx_tasks_milestone ON public.tasks(milestone_id);
CREATE INDEX IF NOT EXISTS idx_tasks_parent ON public.tasks(parent_task_id);
CREATE INDEX IF NOT EXISTS idx_task_dependencies_depends_on ON public.task_dependencies(depends_on_task_id);
CREATE INDEX IF NOT EXISTS idx_task_comments_task_created ON public.task_comments(task_id,created_at);
CREATE INDEX IF NOT EXISTS idx_project_updates_project_created ON public.project_updates(project_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_project_deliverables_project_status ON public.project_deliverables(project_id,status);

ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_milestones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_dependencies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_updates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_deliverables ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_status_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY projects_read_member ON public.projects
FOR SELECT TO authenticated USING (app_private.can_access_project(id));
CREATE POLICY projects_insert_manager ON public.projects
FOR INSERT TO authenticated
WITH CHECK (app_private.has_permission('projects.manage') AND created_by=(SELECT auth.uid()));
CREATE POLICY projects_update_manager ON public.projects
FOR UPDATE TO authenticated
USING (app_private.can_manage_project(id))
WITH CHECK (app_private.can_manage_project(id));

CREATE POLICY project_members_read_member ON public.project_members
FOR SELECT TO authenticated USING (app_private.can_access_project(project_id));
CREATE POLICY project_members_insert_manager ON public.project_members
FOR INSERT TO authenticated
WITH CHECK (app_private.can_manage_project(project_id));
CREATE POLICY project_members_update_manager ON public.project_members
FOR UPDATE TO authenticated
USING (app_private.can_manage_project(project_id))
WITH CHECK (app_private.can_manage_project(project_id));
CREATE POLICY project_members_delete_manager ON public.project_members
FOR DELETE TO authenticated USING (app_private.can_manage_project(project_id));

CREATE POLICY milestones_read_member ON public.project_milestones
FOR SELECT TO authenticated USING (app_private.can_access_project(project_id));
CREATE POLICY milestones_insert_manager ON public.project_milestones
FOR INSERT TO authenticated WITH CHECK (app_private.can_manage_project(project_id));
CREATE POLICY milestones_update_manager ON public.project_milestones
FOR UPDATE TO authenticated USING (app_private.can_manage_project(project_id))
WITH CHECK (app_private.can_manage_project(project_id));
CREATE POLICY milestones_delete_manager ON public.project_milestones
FOR DELETE TO authenticated USING (app_private.can_manage_project(project_id));

CREATE POLICY tasks_read_member_or_customer_visible ON public.tasks
FOR SELECT TO authenticated
USING (
  app_private.can_access_project(project_id)
  AND (is_customer_visible OR app_private.has_permission('projects.read') OR app_private.can_manage_project(project_id) OR assigned_to=(SELECT auth.uid()))
);
CREATE POLICY tasks_insert_manager ON public.tasks
FOR INSERT TO authenticated
WITH CHECK (app_private.can_manage_project(project_id) AND created_by=(SELECT auth.uid()));
CREATE POLICY tasks_update_manager_or_assignee ON public.tasks
FOR UPDATE TO authenticated
USING (app_private.can_manage_project(project_id) OR assigned_to=(SELECT auth.uid()))
WITH CHECK (
  app_private.can_manage_project(project_id)
  OR (assigned_to=(SELECT auth.uid()) AND app_private.can_access_project(project_id))
);
CREATE POLICY tasks_delete_manager ON public.tasks
FOR DELETE TO authenticated USING (app_private.can_manage_project(project_id));

CREATE POLICY task_dependencies_read_member ON public.task_dependencies
FOR SELECT TO authenticated
USING (
  EXISTS (SELECT 1 FROM public.tasks t WHERE t.id=task_id AND app_private.can_access_project(t.project_id))
);
CREATE POLICY task_dependencies_insert_manager ON public.task_dependencies
FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (SELECT 1 FROM public.tasks t WHERE t.id=task_id AND app_private.can_manage_project(t.project_id))
  AND EXISTS (SELECT 1 FROM public.tasks t WHERE t.id=depends_on_task_id AND t.project_id=(SELECT project_id FROM public.tasks WHERE id=task_id))
);
CREATE POLICY task_dependencies_delete_manager ON public.task_dependencies
FOR DELETE TO authenticated
USING (EXISTS (SELECT 1 FROM public.tasks t WHERE t.id=task_id AND app_private.can_manage_project(t.project_id)));

CREATE POLICY task_comments_read_member ON public.task_comments
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.tasks t
    WHERE t.id=task_id
      AND app_private.can_access_project(t.project_id)
      AND (NOT is_internal OR app_private.has_permission('projects.read') OR app_private.can_manage_project(t.project_id))
  )
);
CREATE POLICY task_comments_insert_member ON public.task_comments
FOR INSERT TO authenticated
WITH CHECK (
  created_by=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.tasks t
    WHERE t.id=task_id
      AND app_private.can_access_project(t.project_id)
      AND (NOT is_internal OR app_private.can_manage_project(t.project_id))
  )
);
CREATE POLICY task_comments_update_author_or_manager ON public.task_comments
FOR UPDATE TO authenticated
USING (created_by=(SELECT auth.uid()) OR EXISTS (
  SELECT 1 FROM public.tasks t WHERE t.id=task_id AND app_private.can_manage_project(t.project_id)
))
WITH CHECK (created_by=(SELECT auth.uid()) OR EXISTS (
  SELECT 1 FROM public.tasks t WHERE t.id=task_id AND app_private.can_manage_project(t.project_id)
));
CREATE POLICY task_comments_delete_author_or_manager ON public.task_comments
FOR DELETE TO authenticated
USING (created_by=(SELECT auth.uid()) OR EXISTS (
  SELECT 1 FROM public.tasks t WHERE t.id=task_id AND app_private.can_manage_project(t.project_id)
));

CREATE POLICY project_updates_read_customer_or_staff ON public.project_updates
FOR SELECT TO authenticated
USING (
  app_private.can_access_project(project_id)
  AND (visibility='customer' OR app_private.can_manage_project(project_id) OR app_private.has_permission('projects.read'))
);
CREATE POLICY project_updates_insert_manager ON public.project_updates
FOR INSERT TO authenticated
WITH CHECK (app_private.can_manage_project(project_id) AND created_by=(SELECT auth.uid()));
CREATE POLICY project_updates_delete_manager ON public.project_updates
FOR DELETE TO authenticated USING (app_private.can_manage_project(project_id));

CREATE POLICY project_deliverables_read_published_or_staff ON public.project_deliverables
FOR SELECT TO authenticated
USING (
  app_private.can_access_project(project_id)
  AND (status='published' OR app_private.can_manage_project(project_id) OR app_private.has_permission('projects.read'))
);
CREATE POLICY project_deliverables_insert_manager ON public.project_deliverables
FOR INSERT TO authenticated WITH CHECK (app_private.can_manage_project(project_id));
CREATE POLICY project_deliverables_update_manager ON public.project_deliverables
FOR UPDATE TO authenticated USING (app_private.can_manage_project(project_id))
WITH CHECK (app_private.can_manage_project(project_id));
CREATE POLICY project_deliverables_delete_manager ON public.project_deliverables
FOR DELETE TO authenticated USING (app_private.can_manage_project(project_id));

CREATE POLICY project_status_history_read_member ON public.project_status_history
FOR SELECT TO authenticated USING (app_private.can_access_project(project_id));
CREATE POLICY task_status_history_read_member ON public.task_status_history
FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.tasks t WHERE t.id=task_id AND app_private.can_access_project(t.project_id)));

GRANT SELECT ON public.projects, public.project_members, public.project_milestones,
  public.tasks, public.task_dependencies, public.task_comments, public.project_updates,
  public.project_deliverables, public.project_status_history, public.task_status_history TO authenticated;
GRANT INSERT, UPDATE ON public.projects TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.project_members, public.project_milestones,
  public.tasks, public.task_dependencies, public.task_comments, public.project_deliverables TO authenticated;
GRANT INSERT, DELETE ON public.project_updates TO authenticated;

DROP TRIGGER IF EXISTS assign_project_code_before_insert ON public.projects;
CREATE TRIGGER assign_project_code_before_insert BEFORE INSERT ON public.projects
FOR EACH ROW EXECUTE FUNCTION app_private.assign_project_code();
DROP TRIGGER IF EXISTS recalculate_project_progress_after_task_change ON public.tasks;
CREATE TRIGGER recalculate_project_progress_after_task_change
AFTER INSERT OR UPDATE OR DELETE ON public.tasks
FOR EACH ROW EXECUTE FUNCTION app_private.recalculate_project_progress();
DROP TRIGGER IF EXISTS track_project_status_changes ON public.projects;
CREATE TRIGGER track_project_status_changes AFTER INSERT OR UPDATE OF status ON public.projects
FOR EACH ROW EXECUTE FUNCTION app_private.track_project_status();
DROP TRIGGER IF EXISTS track_task_status_changes ON public.tasks;
CREATE TRIGGER track_task_status_changes AFTER INSERT OR UPDATE OF status ON public.tasks
FOR EACH ROW EXECUTE FUNCTION app_private.track_task_status();

DROP TRIGGER IF EXISTS set_projects_updated_at ON public.projects;
CREATE TRIGGER set_projects_updated_at BEFORE UPDATE ON public.projects
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_project_milestones_updated_at ON public.project_milestones;
CREATE TRIGGER set_project_milestones_updated_at BEFORE UPDATE ON public.project_milestones
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_tasks_updated_at ON public.tasks;
CREATE TRIGGER set_tasks_updated_at BEFORE UPDATE ON public.tasks
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_task_comments_updated_at ON public.task_comments;
CREATE TRIGGER set_task_comments_updated_at BEFORE UPDATE ON public.task_comments
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS audit_projects ON public.projects;
CREATE TRIGGER audit_projects AFTER INSERT OR UPDATE OR DELETE ON public.projects
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
DROP TRIGGER IF EXISTS audit_tasks ON public.tasks;
CREATE TRIGGER audit_tasks AFTER INSERT OR UPDATE OR DELETE ON public.tasks
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
