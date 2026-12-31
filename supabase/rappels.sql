-- Rappels par notification (migration rappels).
create extension if not exists pg_cron;
create extension if not exists pg_net;

create table public.push_subs (
  endpoint text primary key check (length(endpoint) < 1000 and
    endpoint ~ '^https://(web\.push\.apple\.com|fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|[a-z0-9-]+\.notify\.windows\.com)/'),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  sub jsonb not null check (sub->>'endpoint' = endpoint and pg_column_size(sub) < 3000)
);
alter table public.push_subs enable row level security;
revoke all on public.push_subs from anon;
create policy subs_own on public.push_subs for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Réservé au serveur : aucune règle d'accès, donc invisible depuis l'application.
create table public.push_config (
  id int primary key default 1 check (id = 1),
  public_key text,
  private_key text,
  cron_secret text not null default gen_random_uuid()::text
);
alter table public.push_config enable row level security;
revoke all on public.push_config from anon, authenticated;
insert into public.push_config default values;

create table public.push_sent (
  rdv_id uuid not null references public.rdv(id) on delete cascade,
  kind text not null,
  starts_at timestamptz not null,
  primary key (rdv_id, kind, starts_at)
);
alter table public.push_sent enable row level security;
revoke all on public.push_sent from anon, authenticated;

-- Rappels à envoyer maintenant (heures françaises). Chaque rappel n'est rendu qu'une fois.
create function public.claim_reminders(at_time timestamptz default now())
returns table (user_id uuid, starts_at timestamptz, kind text, data jsonb)
language sql set search_path = '' as $$
  with r as (
    select id, user_id, data, ((data->>'date') || ' ' || (data->>'heure'))::timestamp as local
    from public.rdv
    where data->>'date' ~ '^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$'
      and data->>'heure' ~ '^([01]\d|2[0-3]):[0-5]\d$'
      and coalesce(data->>'rappel', '') <> '' and not data ? 'deleted'
      and exists (select 1 from public.push_subs s where s.user_id = rdv.user_id)
  ), due as (
    select r.id, r.user_id, r.data, r.local at time zone 'Europe/Paris' as starts_at, k.kind
    from r cross join lateral (values
      ('veille', ((r.local::date - 1) + time '18:00') at time zone 'Europe/Paris', r.data->>'rappel' in ('veille', 'veille1h')),
      ('1h', (r.local at time zone 'Europe/Paris') - interval '1 hour', r.data->>'rappel' in ('1h', 'veille1h')),
      ('2h', (r.local at time zone 'Europe/Paris') - interval '2 hours', r.data->>'rappel' = '2h')
    ) as k(kind, fire_at, wanted)
    where k.wanted and k.fire_at <= at_time and at_time < k.fire_at + interval '30 minutes'
      and at_time < r.local at time zone 'Europe/Paris'
  ), claimed as (
    insert into public.push_sent (rdv_id, kind, starts_at)
    select due.id, due.kind, due.starts_at from due
    on conflict do nothing
    returning rdv_id, kind
  )
  select due.user_id, due.starts_at, due.kind, due.data
  from due join claimed c on c.rdv_id = due.id and c.kind = due.kind;
$$;
revoke all on function public.claim_reminders(timestamptz) from public, anon, authenticated;
grant execute on function public.claim_reminders(timestamptz) to service_role;

select cron.schedule('rappels', '*/5 * * * *', $$
  select net.http_post(
    url := 'https://innksnowxelkmmrewrxj.supabase.co/functions/v1/rappels',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron', (select cron_secret from public.push_config)),
    body := '{}'::jsonb
  );
$$);
