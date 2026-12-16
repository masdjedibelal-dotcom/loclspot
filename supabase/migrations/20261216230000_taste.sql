-- Geschmack (Belal 16.12.): abgewählte Event-Arten, Küchen und Interessen aus
-- den Lieblingsspots. Gehört dem Nutzer (RLS von user_settings: nur selbst).
alter table public.user_settings add column if not exists taste jsonb not null default '{}'::jsonb;
