alter table public.quote_requests
  add column if not exists client_submission_id uuid;

alter table public.contact_messages
  add column if not exists client_submission_id uuid;

create unique index if not exists quote_requests_client_submission_id_uidx
  on public.quote_requests (client_submission_id)
  where client_submission_id is not null;

create unique index if not exists contact_messages_client_submission_id_uidx
  on public.contact_messages (client_submission_id)
  where client_submission_id is not null;

revoke execute on function public.submit_quote_request(jsonb)
  from public, anon, authenticated;
revoke execute on function public.submit_contact_message(jsonb)
  from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'notifications'
     )
  then
    alter publication supabase_realtime add table public.notifications;
  end if;
end
$$;
