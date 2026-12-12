insert into public.permissions (key, module, action, description)
values
  ('messaging.read', 'messaging', 'read', 'Read channels, contacts, campaigns and message history'),
  ('messaging.manage', 'messaging', 'manage', 'Manage communication channels, contacts and templates'),
  ('messaging.send', 'messaging', 'send', 'Send WhatsApp messages and campaigns')
on conflict (key) do update
set module=excluded.module, action=excluded.action, description=excluded.description;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
cross join public.permissions p
where r.key='super_admin'
  and p.key in ('messaging.read','messaging.manage','messaging.send')
on conflict (role_id, permission_id) do nothing;

create or replace function public.current_user_has_permission(p_permission_key text)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select coalesce(app_private.has_permission(p_permission_key), false)
  where p_permission_key is not null and length(p_permission_key) <= 120;
$function$;

revoke all on function public.current_user_has_permission(text) from public, anon;
grant execute on function public.current_user_has_permission(text) to authenticated;

drop policy if exists communication_campaigns_admin_read on public.communication_campaigns;
create policy communication_campaigns_read on public.communication_campaigns
for select to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.read')
);

drop policy if exists communication_channels_admin_read on public.communication_channels;
create policy communication_channels_read on public.communication_channels
for select to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.read')
);

drop policy if exists communication_channels_global_manage on public.communication_channels;
create policy communication_channels_manage_insert on public.communication_channels
for insert to authenticated
with check (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
);
create policy communication_channels_manage_update on public.communication_channels
for update to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
)
with check (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
);
create policy communication_channels_manage_delete on public.communication_channels
for delete to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
);

drop policy if exists communication_contacts_admin_read on public.communication_contacts;
create policy communication_contacts_read on public.communication_contacts
for select to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.read')
);

drop policy if exists communication_messages_admin_read on public.communication_messages;
create policy communication_messages_read on public.communication_messages
for select to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.read')
);

drop policy if exists communication_templates_admin_read on public.communication_templates;
create policy communication_templates_read on public.communication_templates
for select to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.read')
);
create policy communication_templates_manage_insert on public.communication_templates
for insert to authenticated
with check (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
);
create policy communication_templates_manage_update on public.communication_templates
for update to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
)
with check (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
);
create policy communication_templates_manage_delete on public.communication_templates
for delete to authenticated
using (
  app_private.is_organization_admin(organization_id)
  or app_private.has_permission('messaging.manage')
);

comment on function public.current_user_has_permission(text) is
'Safe authenticated-session permission predicate for Edge Function and UI checks. Runs as invoker; never accepts a user id.';
