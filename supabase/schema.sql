-- Déjà appliqué au projet Supabase « agenda-tattoo » (migration agenda_init).
create table public.rdv (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  data jsonb not null check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 100000),
  updated_at timestamptz not null default now()
);
create index rdv_user_idx on public.rdv (user_id);
alter table public.rdv enable row level security;
revoke all on public.rdv from anon;
create policy rdv_own on public.rdv for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create table public.prefs (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  last_backup timestamptz
);
alter table public.prefs enable row level security;
revoke all on public.prefs from anon;
create policy prefs_own on public.prefs for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 5242880, array['image/jpeg']);
create policy photos_read on storage.objects for select to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy photos_add on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy photos_del on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
