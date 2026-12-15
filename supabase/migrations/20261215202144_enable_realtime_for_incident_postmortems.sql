do $publication$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'itsm_incident_postmortems'
  ) then
    alter publication supabase_realtime add table public.itsm_incident_postmortems;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'itsm_postmortem_actions'
  ) then
    alter publication supabase_realtime add table public.itsm_postmortem_actions;
  end if;
end;
$publication$;
