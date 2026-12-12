create table if not exists public.communication_channels (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.customer_organizations(id) on delete cascade,
  channel text not null default 'whatsapp' check (channel = 'whatsapp'),
  provider text not null default 'twilio' check (provider = 'twilio'),
  sender_address text not null,
  provider_sender_sid text,
  is_sandbox boolean not null default true,
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  unique (organization_id, channel, sender_address)
);

create table if not exists public.communication_templates (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.customer_organizations(id) on delete cascade,
  channel text not null default 'whatsapp' check (channel = 'whatsapp'),
  template_name text not null,
  content_sid text not null,
  category text not null check (category in ('utility','marketing','authentication','service')),
  language_code text not null default 'ar',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (organization_id, template_name)
);

create table if not exists public.communication_contacts (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.customer_organizations(id) on delete cascade,
  phone text not null check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  display_name text,
  whatsapp_opt_in boolean not null default false,
  consent_source text,
  consented_at timestamptz,
  opted_out_at timestamptz,
  last_inbound_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, phone)
);

create table if not exists public.communication_campaigns (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.customer_organizations(id) on delete cascade,
  created_by uuid references auth.users(id) on delete set null,
  campaign_name text not null,
  channel text not null default 'whatsapp' check (channel = 'whatsapp'),
  campaign_type text not null default 'notification' check (campaign_type in ('notification','bulk')),
  template_id uuid references public.communication_templates(id) on delete set null,
  status text not null default 'processing' check (status in ('queued','processing','completed','partial','failed')),
  total_recipients integer not null default 0 check (total_recipients >= 0),
  sent_count integer not null default 0 check (sent_count >= 0),
  failed_count integer not null default 0 check (failed_count >= 0),
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

create table if not exists public.communication_messages (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.customer_organizations(id) on delete cascade,
  campaign_id uuid references public.communication_campaigns(id) on delete set null,
  contact_id uuid references public.communication_contacts(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  direction text not null check (direction in ('inbound','outbound')),
  channel text not null default 'whatsapp' check (channel = 'whatsapp'),
  sender_address text not null,
  recipient_address text not null,
  message_body text,
  template_id uuid references public.communication_templates(id) on delete set null,
  provider_message_sid text unique,
  status text not null default 'queued'
    check (status in ('queued','accepted','sending','sent','delivered','read','failed','undelivered','received')),
  error_code text,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  sent_at timestamptz,
  delivered_at timestamptz,
  read_at timestamptz,
  received_at timestamptz
);

create index if not exists communication_channels_org_active_idx on public.communication_channels (organization_id, is_active);
create index if not exists communication_contacts_org_phone_idx on public.communication_contacts (organization_id, phone);
create index if not exists communication_messages_org_created_idx on public.communication_messages (organization_id, created_at desc);
create index if not exists communication_messages_campaign_idx on public.communication_messages (campaign_id);
create index if not exists communication_messages_status_idx on public.communication_messages (status);

alter table public.communication_channels enable row level security;
alter table public.communication_templates enable row level security;
alter table public.communication_contacts enable row level security;
alter table public.communication_campaigns enable row level security;
alter table public.communication_messages enable row level security;

revoke all on public.communication_channels from anon, authenticated;
revoke all on public.communication_templates from anon, authenticated;
revoke all on public.communication_contacts from anon, authenticated;
revoke all on public.communication_campaigns from anon, authenticated;
revoke all on public.communication_messages from anon, authenticated;

grant select on public.communication_channels to authenticated;
grant select on public.communication_templates to authenticated;
grant select on public.communication_contacts to authenticated;
grant select on public.communication_campaigns to authenticated;
grant select on public.communication_messages to authenticated;

drop policy if exists communication_channels_admin_read on public.communication_channels;
create policy communication_channels_admin_read on public.communication_channels
for select to authenticated using ((select app_private.is_organization_admin(organization_id)));

drop policy if exists communication_templates_admin_read on public.communication_templates;
create policy communication_templates_admin_read on public.communication_templates
for select to authenticated using ((select app_private.is_organization_admin(organization_id)));

drop policy if exists communication_contacts_admin_read on public.communication_contacts;
create policy communication_contacts_admin_read on public.communication_contacts
for select to authenticated using ((select app_private.is_organization_admin(organization_id)));

drop policy if exists communication_campaigns_admin_read on public.communication_campaigns;
create policy communication_campaigns_admin_read on public.communication_campaigns
for select to authenticated using ((select app_private.is_organization_admin(organization_id)));

drop policy if exists communication_messages_admin_read on public.communication_messages;
create policy communication_messages_admin_read on public.communication_messages
for select to authenticated using ((select app_private.is_organization_admin(organization_id)));
