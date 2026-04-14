-- Add trust_mode to profiles
-- When true, new events with no conflict and no duplicate are auto-added to Google Calendar.
-- Conflicts and duplicates always require manual review regardless of this setting.

alter table public.profiles
  add column if not exists trust_mode boolean not null default false;
