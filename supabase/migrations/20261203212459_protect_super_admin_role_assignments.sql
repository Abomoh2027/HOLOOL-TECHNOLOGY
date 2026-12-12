insert into public.permissions (key, module, action, description)
values ('users.super_admin.manage', 'users', 'super_admin_manage',
        'Grant or revoke Super Admin and System Admin roles')
on conflict (key) do update
set module=excluded.module, action=excluded.action, description=excluded.description;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.key='users.super_admin.manage'
where r.key='super_admin'
on conflict (role_id, permission_id) do nothing;

create or replace function app_private.guard_user_role_assignment_privilege()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  target_role_key text;
  prior_role_key text;
  another_super_admin_exists boolean;
begin
  if tg_op in ('INSERT','UPDATE') then
    select r.key into target_role_key
    from public.roles r
    where r.id = new.role_id;

    if target_role_key is null then
      raise exception 'Unknown role assignment target';
    end if;

    if target_role_key in ('super_admin','system_admin')
       and not app_private.has_permission('users.super_admin.manage') then
      raise exception 'Only a Super Admin may grant Super Admin or System Admin roles';
    end if;

    if auth.uid() is not null then
      new.assigned_by := auth.uid();
    end if;
  end if;

  if tg_op in ('UPDATE','DELETE') then
    select r.key into prior_role_key
    from public.roles r
    where r.id = old.role_id;

    if prior_role_key = 'super_admin'
       and old.is_active
       and (
         tg_op = 'DELETE'
         or new.is_active is distinct from true
         or new.role_id is distinct from old.role_id
         or new.user_id is distinct from old.user_id
       ) then
      select exists (
        select 1
        from public.user_role_assignments ura
        join public.roles r on r.id = ura.role_id
        where r.key = 'super_admin'
          and ura.is_active
          and ura.id <> old.id
      ) into another_super_admin_exists;

      if not another_super_admin_exists then
        raise exception 'Cannot remove or deactivate the last active Super Admin';
      end if;
    end if;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

drop trigger if exists guard_user_role_assignment_privilege on public.user_role_assignments;
create trigger guard_user_role_assignment_privilege
before insert or update or delete on public.user_role_assignments
for each row execute function app_private.guard_user_role_assignment_privilege();

create or replace function app_private.guard_role_permission_privilege()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  target_role_key text;
  prior_role_key text;
  target_permission_key text;
  prior_permission_key text;
begin
  if tg_op in ('INSERT','UPDATE') then
    select r.key into target_role_key
    from public.roles r where r.id = new.role_id;
    select p.key into target_permission_key
    from public.permissions p where p.id = new.permission_id;

    if target_role_key is null or target_permission_key is null then
      raise exception 'Unknown role or permission';
    end if;

    if target_permission_key = 'users.super_admin.manage'
       and target_role_key <> 'super_admin' then
      raise exception 'Super Admin management permission is reserved for the Super Admin role';
    end if;

    if target_role_key in ('super_admin','system_admin')
       and not app_private.has_permission('users.super_admin.manage') then
      raise exception 'Only a Super Admin may modify privileged role permissions';
    end if;
  end if;

  if tg_op in ('UPDATE','DELETE') then
    select r.key into prior_role_key
    from public.roles r where r.id = old.role_id;
    select p.key into prior_permission_key
    from public.permissions p where p.id = old.permission_id;

    if prior_permission_key = 'users.super_admin.manage' then
      raise exception 'The Super Admin management permission cannot be removed or reassigned';
    end if;

    if prior_role_key in ('super_admin','system_admin')
       and not app_private.has_permission('users.super_admin.manage') then
      raise exception 'Only a Super Admin may modify privileged role permissions';
    end if;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

drop trigger if exists guard_role_permission_privilege on public.role_permissions;
create trigger guard_role_permission_privilege
before insert or update or delete on public.role_permissions
for each row execute function app_private.guard_role_permission_privilege();

comment on function app_private.guard_user_role_assignment_privilege() is
'Server-side privilege escalation guard: only Super Admin can grant privileged roles, and the last active Super Admin cannot be removed.';
comment on function app_private.guard_role_permission_privilege() is
'Server-side privilege escalation guard for Super Admin and System Admin role permissions.';
