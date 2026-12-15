create or replace function app_private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.profiles (id, display_name, phone, locale)
  values (
    new.id,
    nullif(coalesce(
      new.raw_user_meta_data ->> 'full_name',
      new.raw_user_meta_data ->> 'name',
      new.raw_user_meta_data ->> 'display_name'
    ), ''),
    nullif(coalesce(new.phone, new.raw_user_meta_data ->> 'phone'), ''),
    case
      when new.raw_user_meta_data ->> 'locale' = 'en' then 'en'
      else 'ar'
    end
  )
  on conflict (id) do nothing;
  return new;
end;
$function$;
