-- E-Mail über Resend (Domain daleapp.de, 15.12.):
-- 1) Eingehende Mails an @daleapp.de landen in support_inbox (Edge Function mail-inbound,
--    Resend-Webhook email.received). Lesen/bearbeiten nur Admins (Dashboard).
-- 2) Neue Meldungen (reports) und Feedback schicken eine Mail ans Team (Edge Function mail-notify).

create table if not exists public.support_inbox (
  id uuid primary key default gen_random_uuid(),
  resend_id text unique not null,
  from_addr text not null,
  to_addrs text[] not null default '{}',
  cc_addrs text[] not null default '{}',
  subject text,
  body_text text,
  body_html text,
  attachments jsonb not null default '[]',
  message_id text,
  received_at timestamptz not null default now(),
  status text not null default 'neu' check (status in ('neu', 'erledigt', 'spam')),
  handled_by uuid references auth.users(id) on delete set null,
  handled_at timestamptz,
  note text
);
create index if not exists support_inbox_status_idx on public.support_inbox (status, received_at desc);

alter table public.support_inbox enable row level security;
drop policy if exists support_inbox_admin_read on public.support_inbox;
create policy support_inbox_admin_read on public.support_inbox for select to authenticated
  using (exists (select 1 from public.app_admins a where a.user_id = (select auth.uid())));
drop policy if exists support_inbox_admin_update on public.support_inbox;
create policy support_inbox_admin_update on public.support_inbox for update to authenticated
  using (exists (select 1 from public.app_admins a where a.user_id = (select auth.uid())))
  with check (exists (select 1 from public.app_admins a where a.user_id = (select auth.uid())));
revoke all on public.support_inbox from anon;
grant select, update (status, handled_by, handled_at, note) on public.support_inbox to authenticated;

-- Trigger-Funktion: wie push_enqueue, nur an mail-notify. Darf nie ein Insert verhindern.
create or replace function public.mail_enqueue()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'vault', 'net'
as $$
declare sec text;
begin
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_hook_secret';
  perform net.http_post(
    url := 'https://udawplxnzxhichyrjtii.supabase.co/functions/v1/mail-notify',
    body := jsonb_build_object('type', TG_TABLE_NAME, 'record', to_jsonb(new)),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', sec),
    timeout_milliseconds := 5000
  );
  return new;
exception when others then
  return new;
end $$;
revoke all on function public.mail_enqueue() from public, anon, authenticated;

drop trigger if exists mail_reports on public.reports;
create trigger mail_reports after insert on public.reports
  for each row execute function public.mail_enqueue();
drop trigger if exists mail_feedback on public.feedback;
create trigger mail_feedback after insert on public.feedback
  for each row execute function public.mail_enqueue();
