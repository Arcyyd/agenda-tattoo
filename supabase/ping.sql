-- Appelée par la tâche planifiée GitHub (migration ping).
create function public.ping() returns timestamptz language sql stable set search_path = '' as $$ select now() $$;
revoke all on function public.ping() from public;
grant execute on function public.ping() to anon;
