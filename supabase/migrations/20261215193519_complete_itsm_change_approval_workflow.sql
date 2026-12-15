create or replace function public.list_support_approvers()
returns table (
  user_id uuid,
  display_name text
)
language sql
stable
security definer
set search_path = pg_catalog, public, app_private, auth
as $function$
  select
    p.id,
    coalesce(nullif(btrim(p.display_name), ''), 'عضو فريق الدعم')
  from public.profiles p
  where auth.uid() is not null
    and app_private.has_permission('support.manage')
    and exists (
      select 1
      from public.user_role_assignments ura
      join public.role_permissions rp on rp.role_id = ura.role_id
      join public.permissions perm on perm.id = rp.permission_id
      where ura.user_id = p.id
        and ura.is_active
        and perm.key = 'support.manage'
    )
  order by coalesce(nullif(btrim(p.display_name), ''), 'عضو فريق الدعم'), p.id;
$function$;

revoke all on function public.list_support_approvers() from public, anon;
grant execute on function public.list_support_approvers() to authenticated;

create or replace function public.submit_itsm_change_for_approval(
  p_change_id uuid,
  p_approver_ids uuid[]
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, app_private, auth
as $function$
declare
  v_actor uuid;
  v_change public.itsm_changes%rowtype;
  v_required_count integer;
  v_supplied_count integer;
  v_eligible_count integer;
begin
  v_actor := auth.uid();
  if v_actor is null then
    raise exception 'Authentication is required';
  end if;

  if not app_private.has_permission('support.manage') then
    raise exception 'Permission denied: support.manage is required';
  end if;

  select *
    into v_change
  from public.itsm_changes
  where id = p_change_id
  for update;

  if not found then
    raise exception 'Change request not found';
  end if;

  if v_change.status <> 'draft' then
    raise exception 'Only draft change requests can be submitted';
  end if;

  v_required_count := case
    when v_change.change_type = 'standard' then 0
    when v_change.risk_level = 'critical' then 2
    else 1
  end;
  v_supplied_count := coalesce(cardinality(p_approver_ids), 0);

  if v_supplied_count <> v_required_count then
    raise exception 'This change requires exactly % approver(s)', v_required_count;
  end if;

  if v_supplied_count <> (
    select count(distinct selected.user_id)
    from unnest(coalesce(p_approver_ids, '{}'::uuid[])) as selected(user_id)
  ) then
    raise exception 'Approver list must contain distinct users';
  end if;

  if exists (
    select 1
    from unnest(coalesce(p_approver_ids, '{}'::uuid[])) as selected(user_id)
    where selected.user_id is null
  ) then
    raise exception 'Approver list cannot contain null values';
  end if;

  select count(distinct selected.user_id)
    into v_eligible_count
  from unnest(coalesce(p_approver_ids, '{}'::uuid[])) as selected(user_id)
  where exists (
    select 1
    from public.user_role_assignments ura
    join public.role_permissions rp on rp.role_id = ura.role_id
    join public.permissions perm on perm.id = rp.permission_id
    where ura.user_id = selected.user_id
      and ura.is_active
      and perm.key = 'support.manage'
  );

  if v_eligible_count <> v_required_count then
    raise exception 'Every approver must have an active support.manage permission';
  end if;

  if v_required_count > 0 then
    insert into public.itsm_change_approvals (change_id, approver_user_id, decision)
    select p_change_id, selected.user_id, 'pending'
    from unnest(p_approver_ids) as selected(user_id);
  end if;

  update public.itsm_changes
  set status = 'submitted'
  where id = p_change_id;

  update public.itsm_changes
  set status = 'assessment'
  where id = p_change_id;

  return jsonb_build_object(
    'change_id', p_change_id,
    'status', 'assessment',
    'required_approvals', v_required_count,
    'assigned_approvals', v_supplied_count
  );
end;
$function$;

revoke all on function public.submit_itsm_change_for_approval(uuid, uuid[]) from public, anon;
grant execute on function public.submit_itsm_change_for_approval(uuid, uuid[]) to authenticated;
