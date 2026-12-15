do $publication$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'itsm_change_approvals'
  ) then
    alter publication supabase_realtime add table public.itsm_change_approvals;
  end if;
end;
$publication$;
