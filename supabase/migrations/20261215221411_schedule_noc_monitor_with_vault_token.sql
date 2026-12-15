-- Schedule the NOC monitor through pg_cron + pg_net.
-- The job credential is a random 256-bit Vault secret and is never exposed
-- through SQL results or the Edge Function response.

create schema if not exists noc_private;
revoke all on schema noc_private from public;
grant usage on schema noc_private to anon, authenticated;

do $$
begin
  if not exists (
    select 1 from vault.secrets where name = 'noc-monitor-scheduler-token'
  ) then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'noc-monitor-scheduler-token',
      'Private 256-bit credential used only by the scheduled NOC monitor.'
    );
  end if;

  if not exists (
    select 1 from vault.secrets where name = 'noc-monitor-project-url'
  ) then
    raise exception 'Missing Vault configuration: noc-monitor-project-url';
  end if;

  if not exists (
    select 1 from vault.secrets where name = 'noc-monitor-publishable-key'
  ) then
    raise exception 'Missing Vault configuration: noc-monitor-publishable-key';
  end if;
end;
$$;

create or replace function noc_private.verify_noc_scheduler_token(p_token text)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog
as $function$
  select
    p_token is not null
    and pg_catalog.length(p_token) = 64
    and exists (
      select 1
      from vault.decrypted_secrets s
      where s.name = 'noc-monitor-scheduler-token'
        and s.decrypted_secret = p_token
    );
$function$;

revoke all on function noc_private.verify_noc_scheduler_token(text) from public;
grant execute on function noc_private.verify_noc_scheduler_token(text) to anon, authenticated;

create or replace function public.verify_noc_scheduler_token(p_token text)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select noc_private.verify_noc_scheduler_token(p_token);
$function$;

revoke all on function public.verify_noc_scheduler_token(text) from public;
grant execute on function public.verify_noc_scheduler_token(text) to anon, authenticated;

comment on function public.verify_noc_scheduler_token(text) is
  'Validates the private scheduler credential; returns a boolean and never exposes the Vault secret.';

do $$
begin
  if not exists (
    select 1 from cron.job where jobname = 'holool-noc-monitor-every-minute'
  ) then
    perform cron.schedule(
      'holool-noc-monitor-every-minute',
      '* * * * *',
      $job$
        select net.http_post(
          url := (
            select decrypted_secret
            from vault.decrypted_secrets
            where name = 'noc-monitor-project-url'
          ) || '/functions/v1/noc-monitor',
          headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'apikey', (
              select decrypted_secret
              from vault.decrypted_secrets
              where name = 'noc-monitor-publishable-key'
            ),
            'Authorization', 'Bearer ' || (
              select decrypted_secret
              from vault.decrypted_secrets
              where name = 'noc-monitor-publishable-key'
            ),
            'x-noc-scheduler-token', (
              select decrypted_secret
              from vault.decrypted_secrets
              where name = 'noc-monitor-scheduler-token'
            )
          ),
          body := jsonb_build_object('limit', 3),
          timeout_milliseconds := 60000
        ) as request_id;
      $job$
    );
  end if;
end;
$$;
