-- Momente sehen: Alle (Standard) oder nur Freunde (Belal 12.12., Karte).
alter table public.user_settings add column if not exists moments_audience text not null default 'all' check (moments_audience in ('all','friends'));

create or replace function public.moment_visible(author uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select author = auth.uid()
      or coalesce((select s.moments_audience from public.user_settings s where s.user_id = author), 'all') = 'all'
      or public.is_friend(author);
$$;
revoke execute on function public.moment_visible(uuid) from public, anon;
grant execute on function public.moment_visible(uuid) to authenticated, service_role;

drop policy if exists moments_read on public.moments;
create policy moments_read on public.moments for select to authenticated using (
  author_id = auth.uid()
  or (expires_at > now() and not public.is_blocked(author_id) and not public.is_hidden('moment', id) and public.moment_visible(author_id))
);

drop policy if exists moments_media_read on storage.objects;
create policy moments_media_read on storage.objects for select to authenticated using (
  bucket_id = 'moments' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.moments m
               where m.media_path = storage.objects.name and m.expires_at > now()
                 and not public.is_blocked(m.author_id) and not public.is_hidden('moment', m.id) and public.moment_visible(m.author_id))
  )
);
