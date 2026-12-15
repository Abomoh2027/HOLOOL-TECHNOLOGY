-- Keep the minimum per-check interval aligned with the one-minute scheduler.
-- The cron worker runs once per minute and processes at most three due checks
-- per invocation, so shorter configured intervals cannot be guaranteed.

alter table public.monitoring_checks
  drop constraint if exists monitoring_checks_interval_seconds_check;

alter table public.monitoring_checks
  add constraint monitoring_checks_interval_seconds_check
  check (interval_seconds >= 60 and interval_seconds <= 86400);
