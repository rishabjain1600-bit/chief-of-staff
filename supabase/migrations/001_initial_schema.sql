-- Chief of Staff — Initial Schema
-- Run in Supabase SQL Editor

create extension if not exists "uuid-ossp";
create extension if not exists "pg_trgm";

-- ─────────────────────────────────────────────
-- PROFILES
-- ─────────────────────────────────────────────
create table public.profiles (
  id                       uuid references auth.users(id) on delete cascade primary key,
  email                    text,
  google_calendar_id       text,
  google_refresh_token     text,           -- store via Supabase Vault
  google_access_token      text,           -- cached, Vault encrypted
  google_token_expires_at  timestamptz,
  timezone                 text default 'UTC',
  notification_preferences jsonb default '{}',
  onboarded_at             timestamptz,
  last_active_at           timestamptz,
  created_at               timestamptz default now()
);

-- ─────────────────────────────────────────────
-- RAW EVENTS
-- ─────────────────────────────────────────────
create table public.raw_events (
  id             uuid default uuid_generate_v4() primary key,
  user_id        uuid references public.profiles(id) on delete cascade not null,
  source         text not null check (source in ('gmail', 'imessage', 'sms')),
  raw_content    text not null,
  metadata       jsonb default '{}',   -- subject, sender, gmail_message_id, ical_uid, etc.
  status         text not null default 'pending'
                   check (status in ('pending', 'parsing', 'parsed', 'no_event', 'error')),
  parse_attempts int default 0,
  error_message  text,
  deleted_at     timestamptz,
  created_at     timestamptz default now(),
  updated_at     timestamptz default now()
);

-- ─────────────────────────────────────────────
-- PARSED EVENTS
-- ─────────────────────────────────────────────
create table public.parsed_events (
  id                  uuid default uuid_generate_v4() primary key,
  user_id             uuid references public.profiles(id) on delete cascade not null,
  raw_event_id        uuid references public.raw_events(id) on delete cascade,
  title               text not null,
  date_start          timestamptz not null,
  date_end            timestamptz,
  location            text,
  description         text,
  confidence          float not null,
  event_fingerprint   text,     -- hash(normalize(title) + date_start + organizer_email)
  ical_uid            text,     -- from .ics — primary dedup key when present
  calendar_event_id   text,     -- Google Calendar event ID after adding
  prompt_version      text,     -- e.g. 'v1.2' — for re-parsing after prompt changes
  parser_model        text,     -- e.g. 'claude-sonnet-4-6'
  status              text not null default 'pending_review'
                        check (status in ('pending_review', 'conflict', 'added', 'duplicate', 'dismissed', 'no_event')),
  deleted_at          timestamptz,
  created_at          timestamptz default now(),
  updated_at          timestamptz default now()
);

-- ─────────────────────────────────────────────
-- CONFLICTS
-- ─────────────────────────────────────────────
create table public.conflicts (
  id                           uuid default uuid_generate_v4() primary key,
  user_id                      uuid references public.profiles(id) on delete cascade not null,
  parsed_event_id              uuid references public.parsed_events(id) on delete cascade not null,
  conflicting_calendar_event_id text not null,
  conflicting_event_title      text,
  conflicting_event_start      timestamptz,
  conflicting_event_end        timestamptz,
  resolution                   text default 'pending'
                                 check (resolution in ('pending', 'accepted', 'dismissed')),
  resolved_at                  timestamptz,
  created_at                   timestamptz default now()
);

-- ─────────────────────────────────────────────
-- COS DECISIONS
-- Polymorphic — works for any future agent
-- ─────────────────────────────────────────────
create table public.cos_decisions (
  id                   uuid default uuid_generate_v4() primary key,
  user_id              uuid references public.profiles(id) on delete cascade not null,
  signal_type          text not null,   -- 'calendar_conflict' | 'new_event' | 'duplicate'
  source_entity_type   text,            -- 'parsed_event' | future: 'email', 'task'
  source_entity_id     uuid,            -- polymorphic — no direct FK
  recommendation       text not null,   -- 'suggest_reschedule' | 'notify_only'
  reasoning            text not null,   -- CoS plain-language explanation shown to user
  notification_message text not null,   -- exact text sent in push notification
  user_action          text,            -- 'added' | 'dismissed' | 'ignored'
  user_acted_at        timestamptz,
  revert_metadata      jsonb,           -- { reverted_at, reason } if ever reverted
  deleted_at           timestamptz,
  created_at           timestamptz default now(),
  updated_at           timestamptz default now()
);

-- ─────────────────────────────────────────────
-- UPDATED_AT TRIGGERS
-- ─────────────────────────────────────────────
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger raw_events_updated_at
  before update on public.raw_events
  for each row execute function public.set_updated_at();

create trigger parsed_events_updated_at
  before update on public.parsed_events
  for each row execute function public.set_updated_at();

create trigger cos_decisions_updated_at
  before update on public.cos_decisions
  for each row execute function public.set_updated_at();

-- ─────────────────────────────────────────────
-- INDEXES
-- ─────────────────────────────────────────────
create index on public.raw_events(user_id, status);
create index on public.raw_events((metadata->>'gmail_message_id'));
create index on public.parsed_events(user_id, status);
create index on public.parsed_events(date_start);
create index on public.parsed_events(event_fingerprint);
create index on public.parsed_events(ical_uid);
create index on public.conflicts(user_id, resolution);
create index on public.cos_decisions(user_id, created_at desc);
create index on public.parsed_events using gin (title gin_trgm_ops);

-- ─────────────────────────────────────────────
-- ROW LEVEL SECURITY
-- ─────────────────────────────────────────────
alter table public.profiles      enable row level security;
alter table public.raw_events    enable row level security;
alter table public.parsed_events enable row level security;
alter table public.conflicts     enable row level security;
alter table public.cos_decisions enable row level security;

create policy "own profile"       on public.profiles      for all using (auth.uid() = id);
create policy "own raw_events"    on public.raw_events    for all using (auth.uid() = user_id);
create policy "own parsed_events" on public.parsed_events for all using (auth.uid() = user_id);
create policy "own conflicts"     on public.conflicts     for all using (auth.uid() = user_id);
create policy "own cos_decisions" on public.cos_decisions for all using (auth.uid() = user_id);

-- Edge functions bypass RLS using the service role key.
-- RLS is a second-layer guard for direct client queries only.
