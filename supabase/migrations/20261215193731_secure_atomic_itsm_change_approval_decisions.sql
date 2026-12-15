-- Keep privileged implementation routines outside the exposed public API schema.
alter function public.list_support_approvers() set schema app_private;
alter function public.submit_itsm_change_for_approval(uuid, uuid[]) set schema app_private;

grant usage on schema app_private to authenticated;
grant execute on function app_private.list_support_approvers() to authenticated;
grant execute on function app_private.submit_itsm_change_for_approval(uuid, uuid[]) to authenticated;

create or replace function public.list_support_approvers()
returns table (user_id uuid, display_name text)
language sql
stable
security invoker
set search_path = pg_catalog, public, app_private
as $function$
  select * from app_private.list_support_approvers();
$function$;
revoke all on function public.list_support_approvers() from public, anon;
grant execute on function public.list_support_approvers() to authenticated;

create or replace function public.submit_itsm_change_for_approval(
  p_change_id uuid,
  p_approver_ids uuid[]
)
returns jsonb
language sql
security invoker
set search_path = pg_catalog, public, app_private
as $function$
  select app_private.submit_itsm_change_for_approval(p_change_id, p_approver_ids);
$function$;
revoke all on function public.submit_itsm_change_for_approval(uuid, uuid[]) from public, anon;
grant execute on function public.submit_itsm_change_for_approval(uuid, uuid[]) to authenticated;

create or replace function app_private.decide_itsm_change_approval(
  p_approval_id uuid,
  p_decision text,
  p_comments text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, app_private, auth
as $function$
declare
  v_actor uuid;
  v_change_id uuid;
  v_change public.itsm_changes%rowtype;
  v_approved_count integer;
  v_required_count integer;
  v_updated_count integer;
begin
  v_actor := auth.uid();
  if v_actor is null then
    raise exception 'Authentication is required';
  end if;
  if not app_private.has_permission('support.manage') then
    raise exception 'Permission denied: support.manage is required';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;

  select a.change_id
    into v_change_id
  from public.itsm_change_approvals a
  where a.id = p_approval_id
    and a.approver_user_id = v_actor
    and a.decision = 'pending';

  if v_change_id is null then
    raise exception 'Pending approval not found for the current approver';
  end if;

  -- Serialize decisions for the same change before counting sign-offs.
  select *
    into v_change
  from public.itsm_changes
  where id = v_change_id
  for update;

  if not found or v_change.status <> 'assessment' then
    raise exception 'The change request is no longer awaiting assessment';
  end if;

  update public.itsm_change_approvals
  set decision = p_decision,
      comments = nullif(btrim(p_comments), ''),
      decided_at = now()
  where id = p_approval_id
    and change_id = v_change_id
    and approver_user_id = v_actor
    and decision = 'pending';

  get diagnostics v_updated_count = row_count;
  if v_updated_count <> 1 then
    raise exception 'Approval was already decided';
  end if;

  if p_decision = 'rejected' then
    update public.itsm_changes
    set status = 'rejected'
    where id = v_change_id and status = 'assessment';
  else
    v_required_count := case
      when v_change.change_type = 'standard' then 0
      when v_change.risk_level = 'critical' then 2
      else 1
    end;

    select count(*)
      into v_approved_count
    from public.itsm_change_approvals a
    where a.change_id = v_change_id and a.decision = 'approved';

    if v_approved_count >= v_required_count then
      update public.itsm_changes
      set status = 'approved'
      where id = v_change_id and status = 'assessment';
    end if;
  end if;

  return jsonb_build_object(
    'change_id', v_change_id,
    'decision', p_decision,
    'approved_count', coalesce(v_approved_count, 0),
    'required_approvals', case
      when v_change.change_type = 'standard' then 0
      when v_change.risk_level = 'critical' then 2
      else 1
    end,
    'status', (select c.status from public.itsm_changes c where c.id = v_change_id)
  );
end;
$function$;

revoke all on function app_private.decide_itsm_change_approval(uuid, text, text) from public, anon;
grant execute on function app_private.decide_itsm_change_approval(uuid, text, text) to authenticated;
grant usage on schema app_private to authenticated;

create or replace function public.decide_itsm_change_approval(
  p_approval_id uuid,
  p_decision text,
  p_comments text default null
)
returns jsonb
language sql
security invoker
set search_path = pg_catalog, public, app_private
as $function$
  select app_private.decide_itsm_change_approval(p_approval_id, p_decision, p_comments);
$function$;
revoke all on function public.decide_itsm_change_approval(uuid, text, text) from public, anon;
grant execute on function public.decide_itsm_change_approval(uuid, text, text) to authenticated;
