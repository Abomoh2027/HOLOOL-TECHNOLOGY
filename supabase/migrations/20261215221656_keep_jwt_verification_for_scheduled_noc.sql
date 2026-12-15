-- Keep the Supabase Edge gateway JWT verification enabled for scheduled NOC calls.
-- The public anon JWT satisfies the gateway check; the separate random Vault
-- token remains the actual scheduler authorization checked by the function.

do $$
begin
  if not exists (
    select 1 from vault.secrets where name = 'noc-monitor-anon-jwt'
  ) then
    raise exception 'Missing Vault configuration: noc-monitor-anon-jwt';
  end if;

  if exists (
    select 1 from cron.job where jobname = 'holool-noc-monitor-every-minute'
  ) then
    perform cron.unschedule('holool-noc-monitor-every-minute');
  end if;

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
            where name = 'noc-monitor-anon-jwt'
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
end;
$$;
