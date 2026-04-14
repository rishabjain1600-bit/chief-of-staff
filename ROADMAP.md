# Chief of Staff — Phase 0 → Phase 1: Mockups + Calendar Organizer Agent

> **Persistent copy:** This plan lives at `ROADMAP.md` — the source of truth across all sessions. Update it as phases complete or new phases are added.

---

## The Vision (North Star — do not build toward this in the MVP, but honor it in every design decision)

A persistent, proactive operating system for a person's life. The user talks to it like a person. The chief of staff interprets intent, dispatches to the right specialist agent, executes, and learns more about the user every time. Day 1 it's a calendar assistant. A year in, it runs your life.

**The core loop:** user expresses a need → Chief of Staff interprets intent → dispatches to specialist agent → agent executes → result returned → memory layer records the preference or pattern → system is smarter next time.

**Three Layers:**
1. **Chief of Staff (Orchestrator):** Never executes directly. Parses intent, routes to agents, holds master memory profile, proactively synthesizes signals across all agents.
2. **Specialist Agents:** Stateless domain experts. Receive a brief, execute, return structured output. Calendar is Agent #1. Future: Email, Commute, Doctor, Restaurant, Finance, Goals, Travel.
3. **Memory Layer:** The moat. Persistent, growing model of who the user is. Explicit prefs, inferred patterns, life context, agent history. Every interaction writes to it.

**MVP+1 — Chief of Staff Comes Online:**
- CoS becomes top-level router for all user input
- Memory Layer v1: structured user profile persists across sessions, readable by all agents
- Email Agent ships alongside Calendar
- Conversational agent creation: user describes what they want → CoS configures and launches the agent
- Cross-agent daily briefing: calendar + email synthesized into one morning message

**Design constraints (honor in every decision):**
- Proactive, not reactive — surface before asked
- Confirm before act — propose, never execute unilaterally
- Memory is the moat — every interaction makes the system smarter about this person
- Zero setup — a non-technical person describes what they want and gets a working agent
- Build toward the unified life layer — don't build calendar features for calendar's sake; build them so every future agent reads from the same user model

---

## Pressure Test Findings — Incorporated

Three parallel reviews (PM, Designer, Technical Architect) surfaced the following changes. Each has been applied to the plan below.

**Architecture changes:**
- **Drop Zapier, use Gmail Push API** — Both PM and Tech Arch flagged Zapier polling (15 min free / 2 min paid) as a trust-killing latency problem. Gmail's `watch()` push endpoint delivers in seconds, is free, and removes Zapier as a third-party dependency. This also removes the Zapier learning goal — replacing it with Gmail Push Notifications API, which is more technically interesting.
- **Single \****`process-event`**\*\* function** — Chained async edge function invocations have no shared error boundary, multiply cold starts, and swallow failures silently. Build as one function from day one.
- **Two-agent architecture stays** — PM suggested collapsing Calendar Agent + CoS into one Claude call. Rejected: the two-agent split is the core architectural pattern of the vision. The cost is two Claude calls; the value is a clean separation that scales to the full agent fleet. For MVP this is acceptable.
- **OAuth race condition fix** — Add `google_access_token` + `google_token_expires_at` to profiles. Use Postgres advisory lock to serialize refresh calls.
- **Polymorphic signal reference in cos\_decisions** — Replace `parsed_event_id` FK with `source_entity_type` + `source_entity_id` pair. Future agents don't have `parsed_events` rows.

**Schema additions:**
- `updated_at` trigger on all processing tables
- `deleted_at` (soft delete) on all tables
- `prompt_version` + `parser_model` on `parsed_events`
- `event_fingerprint` (hash of normalized title + date_start + organizer) on `parsed_events` for dedup
- `notification_preferences jsonb default '{}'` on `profiles`
- `revert_metadata jsonb` replacing `reverted boolean` on `cos_decisions`
- `parse_attempts int default 0` on `raw_events` for bounded retries

**MVP scope trims:**
- **Revert is cut** — Decision Log is read-only in MVP. User controls every write action; nothing to undo. Add revert only if users ask for it.
- **iMessage reframed** — Not "monitoring iMessage." It's "manual add from iMessage via Share Extension." The plan and all copy will reflect this honestly.

**UX changes (incorporated into mockups):**
- Empty state on Home: status line "Monitoring Gmail · last checked 3 min ago" with subtle liveness animation
- Confidence score (0.97) removed from cards — replaced with color dot (green/yellow/red)
- "Dismiss" renamed "Skip for now" + undo snackbar persists 5 seconds
- CoS reasoning card defaults to compact summary; tapping expands full reasoning (quick vs detail mode)
- Conflict Detail gets orienting sentence above CoS card: "This new event overlaps with something already on your calendar"
- Editable confirmation step before adding to calendar (catches wrong year/timezone/location before calendar write)
- Settings screen redesigned as connection health screen with last-sync timestamps and reconnect buttons
- Duplicates surfaced in Decision Log ("Found Sara's Birthday — already on your calendar. Skipped.")
- Gmail polling latency surfaced in Settings: "Checks every ~15 sec · last checked 4 min ago" (with Gmail Push, this becomes "Watching for new emails · live")

**Success metrics (define before writing code):**
- Add-rate: % of surfaced events the user taps Add on (precision proxy — target >70%)
- 7-day notification opt-out rate (trust proxy — alert if >20%)
- 30-day weekly active use rate (retention proxy)

---

## Forward-Compatible Design Decisions (cheap to do now, expensive to retrofit later)

These decisions cost nothing extra in the MVP but unlock the vision without a rewrite:

1. **`profiles`**** table is generic** — don't add calendar-specific columns. Keep it: `id, email, timezone, google_calendar_id, google_refresh_token`. Future agents write their own config to a `agent_config` JSONB column or a separate table. The user model is the user model — not the calendar user model.

2. **Agent signal format is standardized** — the JSON envelope from Calendar Agent → CoS already uses `signal_type`. Future agents use the same envelope. The CoS edge function is a router; adding a new agent means adding a new `signal_type` case.

3. **`cos_decisions`**** log is agent-agnostic** — `signal_type` field handles any future agent. Don't add calendar-specific columns to this table.

4. **Agent CLAUDE.md files follow a standard template** — each has: Purpose, Input format, Output format, Decision rules, Memory reads, Memory writes. Following this pattern now means adding the Email Agent later is additive, not structural.

5. **User ID scoping is universal** — already done. Every table scopes to `user_id`. Every edge function validates it. This is the multi-user foundation.

6. **CoS edge function is already a router** — in the MVP it only handles `calendar_conflict` and `new_event` signal types. Don't hardcode calendar logic into the router. Use a `switch(signal_type)` pattern so new signal types from future agents are just new cases.

**What NOT to build for the MVP (resist the temptation):**
- Memory Layer v1 (no user profile beyond calendar auth)
- CoS as top-level chat router (CoS currently only receives structured signals from Calendar Agent)
- Email Agent
- Conversational agent creation
- Daily briefing synthesis
- Any agent beyond the Calendar Agent

---

## Context
Building a personal Chief of Staff iOS app. The system has two agents:
- **Chief of Staff Agent** — top-level orchestrator. Receives signals from sub-agents, decides what is worth notifying the user about, and handles prioritization (e.g. reschedule lower-priority event vs. just alert).
- **Calendar Agent** — monitors Gmail, Partiful, and iMessage for events, parses them with Claude, deduplicates, and detects conflicts. Reports conflicts up to the Chief of Staff rather than surfacing them directly to the user.

**Phase 0** (new): Build mockups of every key screen before writing any code. Get design feedback first.
**Phase 1**: Implement the backend pipeline and iOS app based on approved mockups.

**Learning goals:** Zapier integrations, iOS/SwiftUI development, premium dark UI design.

**Stack:** iOS (SwiftUI) + Supabase (backend/auth/realtime) + Claude API (sonnet-4-6) + Zapier + Google Calendar API.

---

## Architecture

```
Gmail ──→ Zapier ──→ ingest-event
iMessage ──→ Share Ext → raw_events table
(Partiful: out of scope Phase 1)
                              ↓
                       Calendar Agent (Claude)
                       parse → dedup → conflict-check
                                              ↓
                              signal to Chief of Staff Agent
                                              ↓
                                     ┌────────────────────┐
                                     │  Chief of Staff     │ ← logs decision first
                                     │  Agent (Claude)     │
                                     └────────────────────┘
                                              ↓
                                    cos_decisions log entry
                                              ↓
                                     push notification to user
                                     with CoS reasoning
                                              ↓
                                         USER DECIDES
                                       ↙            ↘
                               [Add Event]      [Dismiss]
                               (user taps)      (user taps)

Note: CoS never takes action. No auto-adds. No auto-reschedule.
      Every recommendation is logged before being surfaced.
      User can review full decision log and reverse any entry.
```

## Two-Agent Design

### Chief of Staff Agent — Core Philosophy
**The CoS never takes action on its own. It thinks, recommends, explains, and surfaces. The user always closes the loop.**

This is Phase 1. Autonomous actions are a future state earned through demonstrated trust. Every decision the CoS makes is logged to a permanent decision log so the user can review and reverse.

Has its own `CLAUDE.md` at `/chief of staff/agents/chief-of-staff/CLAUDE.md` defining:
- **Notification philosophy:** What is worth surfacing to the user vs. quietly logging (e.g. a duplicate event is logged, not surfaced; a genuine conflict always surfaces)
- **Priority framework:** How to rank events against each other (configurable — default: work > social > errands)
- **Conflict reasoning:** Explain in plain language why one event should take priority, what the tradeoffs are, and what the user should consider
- **Tone:** Direct, concise, no filler. Like a smart assistant, not a chatbot.
- **Decision log rule:** Every signal received and recommendation made must be written to the `cos_decisions` log before the notification is sent

The Chief of Staff receives a structured signal from the Calendar Agent:
```json
{
  "signal_type": "calendar_conflict",
  "incoming_event": { "title", "date_start", "date_end", "source", "confidence" },
  "conflicting_event": { "title", "date_start", "date_end", "calendar_source" },
  "context": "Incoming event from Partiful (friend's birthday). Conflicting event is a dentist appointment."
}
```

The Chief of Staff responds with a **recommendation only** — never an action:
```json
{
  "recommendation": "suggest_reschedule" | "notify_only",
  "reasoning": "Sara's birthday (social, from a close contact) conflicts with a dentist appointment that appears routine. The dentist appointment is easier to reschedule. Recommend keeping the birthday and rescheduling the dentist.",
  "notification_message": "Sara's birthday party (Mar 28, 7pm) conflicts with your dentist appt at 7:30pm. I'd suggest rescheduling the dentist — it's easier to move. You handle it.",
  "logged": true
}
```

The user sees the reasoning, decides, and takes action manually (or taps an action button that triggers one specific thing — adding the event, never rescheduling).

### Calendar Agent
Has its own `CLAUDE.md` at `/chief of staff/agents/calendar/CLAUDE.md` defining:
- What streams it monitors (Gmail, Partiful, iMessage)
- How it parses events (prompt instructions)
- Dedup rules (fuzzy title match + ±2hr window)
- What constitutes a conflict (time overlap)
- How it formats signals for the Chief of Staff
- Rule: **never skip the Chief of Staff.** All surfacing goes through CoS, never directly to the user.

---

## Phase 0: Mockups (build before writing any code)

Design all key screens as ASCII mockups for feedback. Dark, premium, minimal — Superhuman/Linear aesthetic.

### Screens to mock

**1. Home Screen** — the main daily view
```
┌─────────────────────────────────┐
│  Tuesday, March 24          ⚙️  │
│  📧 Watching · checked 2m ago   │  ← liveness indicator (day 1 empty state)
│                                 │
│  TODAY                          │
│  ─────────────────────          │
│  • 9:00  Standup                │
│  • 12:30 Lunch w/ Alex          │
│  ● 7:00  Sara's Bday Party  ⚠️  │  ← conflict badge
│                                 │
│  INCOMING  ──────────────  (3)  │
│  ┌───────────────────────────┐  │
│  │ 📧 Gmail              🟢  │  │  ← color dot (green), no score number
│  │ Sara's Birthday Party     │  │
│  │ Sat Mar 28 · 7:00 PM      │  │
│  │ The Rusty Knot, NYC       │  │
│  └───────────────────────────┘  │
│  ┌───────────────────────────┐  │
│  │ 📧 Gmail              🟡  │  │  ← yellow = moderate confidence
│  │ Will's Rooftop Hang       │  │
│  │ Fri Apr 4 · 6:00 PM       │  │
│  └───────────────────────────┘  │
└─────────────────────────────────┘
```
Empty state when queue is empty: "No new events detected · Monitoring your Gmail"

**2. Conflict Decision Screen** — Chief of Staff surfaces conflict with reasoning
```
┌─────────────────────────────────┐
│  ←  Scheduling Conflict         │
│                                 │
│  This new event overlaps with   │  ← orienting sentence (Designer feedback)
│  something already on your cal. │
│                                 │
│  🤵 Chief of Staff              │
│  ┌───────────────────────────┐  │
│  │ Sara's birthday (social,  │  │  ← compact summary by default
│  │ close contact) vs dentist.│  │
│  │ Dentist easier to move.   │  │
│  │ You handle it.    ↓ more  │  │  ← tap to expand full reasoning
│  └───────────────────────────┘  │
│                                 │
│  ┌───────────────────────────┐  │
│  │ INCOMING · Gmail      🟢  │  │
│  │ Sara's Birthday Party     │  │
│  │ Sat Mar 28 · 7:00–10 PM   │  │
│  │ 📍 The Rusty Knot, NYC    │  │
│  └───────────────────────────┘  │
│  ╌╌╌╌╌ conflicts with ╌╌╌╌╌╌   │
│  ┌───────────────────────────┐  │
│  │ EXISTING · Google Cal     │  │
│  │ Dentist Appointment       │  │
│  │ Sat Mar 28 · 7:30 PM      │  │
│  └───────────────────────────┘  │
│                                 │
│  [    Add Sara's Party    ]     │  ← goes to confirmation step before writing
│  [      Skip for now      ]     │  ← shows undo snackbar for 5 sec
└─────────────────────────────────┘
```

**2b. Confirmation step** — shown after tapping "Add" (catches bad parsing before calendar write)
```
┌─────────────────────────────────┐
│  ←  Confirm Event               │
│                                 │
│  Sara's Birthday Party    ✏️    │  ← tap to edit any field
│  Sat, Mar 28 · 7:00–10:00 PM   │
│  📍 The Rusty Knot, NYC        │
│                                 │
│  [   Add to Calendar   ]        │
└─────────────────────────────────┘
```

**5. Decision Log Screen** — full history of every CoS decision
```
┌─────────────────────────────────┐
│  ←  Decision Log                │
│                                 │
│  Mar 24                         │
│  ────────────────────           │
│  ✓ Sara's Birthday Party        │
│    Added · 2h ago               │
│    "Dentist easier to reschedule│
│     — you handled it"           │
│                                 │
│  ○ Will's Rooftop Hang          │
│    Pending · 4h ago             │
│    "No conflict found"          │
│                                 │
│  — Dentist email (duplicate)    │
│    Silently logged · 5h ago     │
│    "Same event already exists"  │
│                                 │
│  Mar 23                         │
│  ────────────────────           │
│  ✓ Team Standup                 │
│    Added · yesterday            │
└─────────────────────────────────┘
```

**3. Event Card (swipe actions)**
```
  ← dismiss          approve →

  ┌───────────────────────────────┐
  │ 📧 Gmail              ● 0.97 │
  │                              │
  │ Sara's Birthday Party        │
  │ Sat, Mar 28 · 7:00–10:00 PM  │
  │ 📍 The Rusty Knot, NYC       │
  └───────────────────────────────┘
```

**4. Settings / Connections Health Screen**
```
┌─────────────────────────────────┐
│  ← Settings                     │
│                                 │
│  CONNECTIONS                    │
│  ──────────────────────         │
│  📧  Gmail                      │
│      ● Watching for emails      │
│      Last event: 4 min ago      │
│                                 │
│  📅  Google Calendar            │
│      ● Connected                │
│      Last sync: 4 min ago       │
│                                 │
│  💬  iMessage                   │
│      ○ Not set up               │
│      Tap to learn how →         │
│                                 │
│  ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─  │
│                                 │
│  CHIEF OF STAFF                 │
│  ──────────────────────         │
│  Notifications         On  ›    │
└─────────────────────────────────┘
```
Note: Gmail and Google Calendar are shown as separate connections because they require separate OAuth scopes. A token expiry on Calendar only should not show Gmail as broken. Each connection has its own reconnect flow and last-sync timestamp. Auth expiry triggers a push notification AND a banner on the Home screen — never silent failure.

**6. Chief of Staff Notification (push notification)**
```
┌─────────────────────────────────┐
│ 🤵 Chief of Staff          now  │
│ Sara's Birthday (Mar 28, 7pm)   │
│ conflicts with Dentist (7:30pm).│
│ Dentist looks easier to move.   │
│ [Add Party]  [Later]            │
└─────────────────────────────────┘
```
Note: "Add Party" adds the event. Rescheduling dentist is always the user's job.

### Deliverable for Phase 0
- Render these mockups in the actual SwiftUI app as static/hardcoded previews (no real data)
- User reviews and gives feedback on layout, information hierarchy, tone of Chief of Staff messaging
- Only proceed to Phase 1 after mockups are approved

---

## Phase 1: Supabase Setup

### DDL (run in Supabase SQL Editor)
```sql
create extension if not exists "uuid-ossp";
create extension if not exists "pg_trgm";

create table public.profiles (
  id uuid references auth.users(id) on delete cascade primary key,
  email text,
  google_calendar_id text,
  google_refresh_token text,         -- store via Supabase Vault, not plain text
  google_access_token text,          -- cached access token (Vault encrypted)
  google_token_expires_at timestamptz, -- used to decide when to refresh
  timezone text default 'UTC',
  notification_preferences jsonb default '{}', -- future: quiet hours, frequency caps, etc.
  onboarded_at timestamptz,
  last_active_at timestamptz,
  created_at timestamptz default now()
);

create table public.raw_events (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references public.profiles(id) on delete cascade not null,
  source text not null check (source in ('gmail', 'imessage', 'sms')),
  raw_content text not null,
  metadata jsonb default '{}',  -- subject, sender, gmail_message_id, ical_uid, etc.
  status text not null default 'pending'
    check (status in ('pending', 'parsing', 'parsed', 'no_event', 'error')),
  parse_attempts int default 0,        -- bounded retries
  error_message text,
  deleted_at timestamptz,              -- soft delete
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table public.parsed_events (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references public.profiles(id) on delete cascade not null,
  raw_event_id uuid references public.raw_events(id) on delete cascade,
  title text not null,
  date_start timestamptz not null,
  date_end timestamptz,
  location text,
  description text,
  confidence float not null,
  event_fingerprint text,              -- hash(normalize(title) + date_start + organizer_email) for dedup
  ical_uid text,                       -- iCal UID from .ics attachments — primary dedup key when present
  calendar_event_id text,              -- Google Calendar event ID after adding
  prompt_version text,                 -- e.g. 'v1.2' — lets you re-parse old events after prompt changes
  parser_model text,                   -- e.g. 'claude-sonnet-4-6' — for comparison and audit
  status text not null default 'pending_review'
    check (status in ('pending_review', 'conflict', 'added', 'duplicate', 'dismissed', 'no_event')),
  deleted_at timestamptz,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table public.conflicts (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references public.profiles(id) on delete cascade not null,
  parsed_event_id uuid references public.parsed_events(id) on delete cascade not null,
  conflicting_calendar_event_id text not null,
  conflicting_event_title text,
  conflicting_event_start timestamptz,
  conflicting_event_end timestamptz,
  resolution text default 'pending'
    check (resolution in ('pending', 'accepted', 'dismissed')),
  resolved_at timestamptz,
  created_at timestamptz default now()
);

-- Chief of Staff decision log — every CoS recommendation is written here before notifying user
-- Polymorphic source reference — works for any future agent, not just Calendar Agent
create table public.cos_decisions (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references public.profiles(id) on delete cascade not null,
  signal_type text not null,           -- 'calendar_conflict', 'new_event', 'duplicate', future: 'email_action', etc.
  source_entity_type text,             -- 'parsed_event', future: 'email', 'task', etc.
  source_entity_id uuid,               -- ID of the source entity (polymorphic — no direct FK)
  recommendation text not null,        -- 'suggest_reschedule' | 'notify_only'
  reasoning text not null,             -- CoS plain-language explanation shown to user
  notification_message text not null,  -- exact text sent in push notification
  user_action text,                    -- 'added' | 'dismissed' | 'ignored'
  user_acted_at timestamptz,
  revert_metadata jsonb,               -- replaces reverted boolean; { reverted_at, reason } if reverted
  deleted_at timestamptz,              -- soft delete
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- Indexes
create index on public.raw_events(user_id, status);
create index on public.parsed_events(user_id, status);
create index on public.parsed_events(date_start);
create index on public.conflicts(user_id, resolution);
create index on public.parsed_events using gin (title gin_trgm_ops);
create index on public.cos_decisions(user_id, created_at desc);

-- RLS
alter table public.profiles enable row level security;
alter table public.raw_events enable row level security;
alter table public.parsed_events enable row level security;
alter table public.conflicts enable row level security;

create policy "own profile" on public.profiles for all using (auth.uid() = id);
create policy "own raw_events" on public.raw_events for all using (auth.uid() = user_id);
create policy "own parsed_events" on public.parsed_events for all using (auth.uid() = user_id);
create policy "own conflicts" on public.conflicts for all using (auth.uid() = user_id);
```

---

## Phase 2: Supabase Edge Functions

### Folder structure
```
supabase/functions/
  _shared/
    claude.ts              -- Claude API client
    google-calendar.ts     -- Google Calendar API wrapper (shared by all fns)
    cors.ts
  ingest-event/index.ts    -- Zapier webhook receiver
  parse-event/index.ts     -- Calendar Agent (Claude) parsing + kicks off dedup
  dedup-check/index.ts     -- pg_trgm fuzzy match + Google Calendar check
  conflict-check/index.ts  -- Google Calendar time overlap check → signals CoS
  chief-of-staff/index.ts  -- Chief of Staff Agent (Claude): writes cos_decisions log, sends notification
  add-to-calendar/index.ts -- called only by iOS app on explicit user tap
  resolve-conflict/index.ts -- called by iOS app on Dismiss tap
```

### Pipeline — single `process-event` function

Chained async invocations have no shared error boundary, multiply cold starts, and swallow failures silently. Build as one function from day one.

```
ingest-event  →  process-event (single execution context)
                    ├── Calendar Agent (Claude): parse raw content
                    ├── dedup-check: event_fingerprint + pg_trgm (similarity > 0.85) + ±6hr window
                    ├── conflict-check: Google Calendar API time overlap
                    └── Chief of Staff Agent (Claude): writes cos_decisions, sends APNs push

add-to-calendar  ← called only by iOS on explicit user tap
resolve-conflict  ← called only by iOS on "Skip for now" tap
```

**Function responsibilities:**

1. **ingest-event**: validates Pub/Sub push token, runs pre-filter, inserts `raw_events` row, calls `process-event` synchronously, returns 200 to Pub/Sub immediately (async handoff via Supabase background task or queue row)

2. **process-event** (single function, all steps inline):
  - Calendar Agent Claude call → parse event or return `has_event: false`
  - If `has_event: false`: update `raw_events.status = 'no_event'`, stop
  - Compute `event_fingerprint` (hash of normalized title + date_start + organizer)
  - Dedup: check fingerprint exact match, then pg_trgm similarity > 0.85 in ±6hr window, then iCal UID if present
  - If duplicate: write to `cos_decisions` (signal_type = 'duplicate', no notification), stop
  - Conflict check: Google Calendar API `events.list()` in time window (refresh access token with advisory lock if needed)
  - CoS Agent Claude call: receives structured signal, returns recommendation + reasoning + notification message
  - Write `cos_decisions` row (always before sending notification)
  - Send APNs push notification
  - Update `parsed_events.status = 'pending_review'`

3. **add-to-calendar**: iOS triggers via JWT-authenticated POST. Exchange refresh_token → access_token (with advisory lock). POST to Google Calendar. Store `calendar_event_id`. Update `cos_decisions.user_action = 'added'`.

4. **resolve-conflict**: iOS triggers on "Skip for now". Update `parsed_events.status = 'dismissed'`. Update `cos_decisions.user_action = 'dismissed'`.

> **Auth for iOS-triggered functions**: Use Supabase JWT from `Authorization: Bearer` header. Extract `user_id` from JWT claims — never from request body. RLS enforces user scoping as second layer.

> **No auto-approve, no auto-add, no auto-reschedule.** Confidence score influences CoS reasoning tone only.

### Claude prompt (parse-event)
```
System:
You are an event extraction assistant. Respond ONLY with valid JSON — no prose, no markdown.

If no calendar event exists in the text, respond: {"has_event": false}

If events exist:
{
  "has_event": true,
  "events": [{
    "title": "short clean event name",
    "date_start": "ISO 8601 UTC",
    "date_end": "ISO 8601 UTC or null",
    "location": "full address or null",
    "description": "relevant details or null",
    "confidence": 0.0–1.0
  }]
}

Event types to recognize:
- Social: dinners, parties, birthdays, drinks, brunches, celebrations
- Professional: meetings, calls, interviews, consultations, sessions
- Travel: flights (use departure time as date_start), hotel check-ins, train departures
- Medical: doctor, dentist, therapy, any healthcare appointment
- Reservations: restaurant bookings (use reservation time), venue bookings
- Calendar invites (.ics): always extract — the structured fields contain the data directly

Confidence guide:
- 0.95+: Explicit event with clear date, time, and title (all .ics files qualify)
- 0.80–0.94: Event details present but some ambiguity (relative date, missing time)
- 0.60–0.79: Probable event, missing key fields or very informal
- <0.60: Uncertain — still parse and include; the Chief of Staff decides whether to surface it

Always resolve relative dates ("next Friday", "tomorrow") against today: {TODAY_DATE}
User timezone: {USER_TIMEZONE} — assume it if not stated. Output UTC.

User message:
Source: {SOURCE}
---
{RAW_CONTENT}
```

**Critical:** Inject `TODAY_DATE` on every call. Claude has no real-time date access.
**Note:** The Gmail filter is intentionally broad. Many emails will return `has_event: false` — that is expected and correct. Do not tune the filter to compensate for Claude false negatives; tune the prompt instead.

---

## Phase 3: Gmail Integration (Push API — replaces Zapier)

**Zapier dropped.** PM and Tech Arch both flagged polling latency as a trust problem. Gmail Push API delivers in seconds, is free, and removes a third-party dependency entirely. This is still a real integration learning: Gmail API OAuth, Google Cloud Pub/Sub, and watch renewal.

### How Gmail Push Works
1. Create a Google Cloud Pub/Sub topic
2. Call Gmail API `users.watch()` — Google subscribes the Pub/Sub topic to the user's inbox
3. On every new email, Google publishes a notification to Pub/Sub within ~5 seconds
4. Pub/Sub delivers HTTP POST to `ingest-event` Supabase edge function
5. Notification contains only `historyId` — call `users.history.list()` to fetch new message IDs, then `users.messages.get()` per message
6. `watch()` expires every 7 days — Supabase `pg_cron` job calls `watch()` every 6 days to renew

### Pre-filter in edge function (before sending to Claude)
Process email only if it passes at least one:
- Has `.ics` attachment (always an event — skip Claude, parse directly from iCal fields)
- From known senders: `@eventbrite.com`, `@resy.com`, `@opentable.com`, `@ticketmaster.com`, `@stubhub.com`
- Subject matches: `confirmation|appointment|reminder|reservation|booking|flight|hotel|boarding|invite|dinner|lunch|brunch|party|event|meeting|interview`
- Reject if matches: `newsletter|unsubscribe|digest|weekly|promo`

Claude's `has_event: false` path handles remaining false positives. Tune pre-filter weekly using `no_event` entries in the Decision Log.

### Dedup on ingest
Check `raw_events` for existing row with `metadata->>'gmail_message_id' = incoming_id` before inserting. Prevents duplicate processing from Gmail history overlap.

### Partiful — Out of scope for Phase 1
No email integration available. Future: official API (if released), iOS Share Extension for Partiful event links.

### iMessage — Manual Add via Share Extension (Phase 1)
**Not monitoring.** The user manually shares a message from the Messages app → Share Extension POSTs to `ingest-event`. Framed honestly in UI as "Add from iMessage" — not "iMessage monitoring."
- Requires shared Keychain group between main app and Share Extension targets
- Full automation is a future phase

---

## Phase 4: iOS App

### File structure
```
ChiefOfStaff/
  App/
    ChiefOfStaffApp.swift
    AppState.swift
  Config/
    Config.swift              -- keys from .xcconfig (never hardcoded)
  Supabase/
    SupabaseClient.swift
    AuthManager.swift         -- Google OAuth + calendar scope
    RealtimeManager.swift     -- real-time subscriptions
  Models/
    ParsedEvent.swift         -- Codable, central model used everywhere
    RawEvent.swift
    Conflict.swift
    COSDecision.swift         -- Codable struct for cos_decisions log entries
    EventStatus.swift         -- enums
  ViewModels/
    HomeViewModel.swift
    ConflictViewModel.swift
    DecisionLogViewModel.swift
    SettingsViewModel.swift
  Views/
    Auth/
      SignInView.swift
      OnboardingView.swift    -- connect Gmail, grant permissions
    Home/
      HomeView.swift          -- main screen: today agenda + queue
      AgendaSection.swift
      EventQueueSection.swift
    Events/
      EventCardView.swift     -- swipe right=approve, left=dismiss
      EventDetailView.swift
    Conflicts/
      ConflictDetailView.swift -- CoS reasoning + two event cards + Add/Dismiss (no auto-reschedule)
    DecisionLog/
      DecisionLogView.swift   -- full history of CoS decisions, user can mark reverted
      DecisionRowView.swift
    Settings/
      SettingsView.swift
      IntegrationRowView.swift
    Components/
      PillBadge.swift
      SourceIconView.swift
      TimelineRow.swift
      COSReasoningCard.swift  -- reusable card showing CoS plain-language reasoning
  Extensions/
    Color+Theme.swift
    View+CardStyle.swift
    Date+Formatting.swift
  Notifications/
    NotificationManager.swift
  ShareExtension/
    ShareViewController.swift
```

### Design system — dark, premium, minimal
```swift
// Color+Theme.swift
extension Color {
    static let appBackground  = Color(hex: "0A0A0A")
    static let cardBackground = Color(hex: "141414")
    static let cardBorder     = Color(hex: "222222")
    static let primaryText    = Color.white
    static let secondaryText  = Color(hex: "888888")
    static let accentBlue     = Color(hex: "4F8EF7")
    static let accentGreen    = Color(hex: "34C759")
    static let accentOrange   = Color(hex: "FF9500")  // conflicts
    static let accentRed      = Color(hex: "FF3B30")  // dismiss
}

// View+CardStyle.swift
extension View {
    func cardStyle() -> some View {
        self.background(Color.cardBackground)
            .cornerRadius(16)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.cardBorder, lineWidth: 1))
    }
}
```
Typography: SF Pro, `.fontDesign(.rounded)` on headings.

### Key views
- **HomeView**: `ScrollView` with `AgendaSection` (today's Google Calendar events as timeline) + `EventQueueSection` (real-time incoming events)
- **EventCardView**: source icon, confidence badge (green/yellow/red), title, date/time, location, CONFLICT badge if status == conflict. Swipe gestures for approve/dismiss.
- **ConflictDetailView**: "Scheduling Conflict" header → new event card → "conflicts with" divider → existing event card → "Add Anyway" / "Dismiss" buttons

### Google OAuth (tricky part)
- Supabase Auth handles Google sign-in (basic profile scope)
- After sign-in, trigger additional OAuth via `ASWebAuthenticationSession` requesting `https://www.googleapis.com/auth/calendar`
- Store `refresh_token` in `profiles.google_refresh_token` via Supabase Vault (not plain text)
- Register `chiefofstaff://` URL scheme in Google Cloud Console as authorized redirect URI

### Real-time subscriptions
```swift
// RealtimeManager.swift — subscribe to parsed_events for this user
// On insert where status in ['pending_review', 'conflict']: add to @Published array
// On update: update existing item
// On scenePhase change to .active: re-subscribe + fetch missed events
// On conflict arrival: fire local UNUserNotificationCenter notification
```

---

## Roadmap

Format: `- [ ]` = not started, `- [x]` = complete. Update ROADMAP.md as work progresses.

### Phase 0 — Design & Agent Definitions
- [x] Write `agents/chief-of-staff/CLAUDE.md` — notification philosophy, priority framework, reasoning tone
- [x] Write `agents/calendar/CLAUDE.md` — parsing rules, dedup logic, conflict signal format
- [x] Build static SwiftUI mockups of all 6 screens (no real data)
- [x] Get design feedback, iterate until approved (2026-03-25)

### Phase 1 — Backend
- [x] Supabase project setup, DDL run, Google OAuth provider enabled (2026-03-26)
- [x] `supabase/migrations/001_initial_schema.sql` — run successfully (2026-03-26)
- [x] `ingest-event` edge function — deployed (2026-03-26)
- [x] `process-event` — deployed and tested: email → Calendar Agent → CoS Agent → cos_decisions log (2026-03-26)
- [x] `add-to-calendar` — deployed (2026-03-26)
- [x] `resolve-conflict` — deployed (2026-03-26)
- [x] Connect Google OAuth — users sign in with Google + grant Calendar scope (2026-03-26)
- [x] Wire `ingest-event` to Gmail Push API (Pub/Sub) (2026-03-28)
- [x] Test with real Gmail email end-to-end (2026-03-28)

### Phase 2 — Gmail Push Integration
- [x] Google Cloud project setup — enable Gmail API, create Pub/Sub topic (2026-03-28)
- [x] Implement `users.watch()` call + store `historyId` in profiles
- [x] Supabase pg_cron job to renew watch every 6 days
- [x] `ingest-event` receives Pub/Sub push, calls `users.history.list()` + `messages.get()` (2026-03-28)
- [x] Pre-filter in edge function (attachment + subject heuristics) (2026-03-28)
- [ ] Tune pre-filter based on first week of `no_event` Decision Log entries
- [x] End-to-end test: real Gmail email → Calendar (2026-03-28)

### Phase 3 — iOS App
- [x] Xcode project scaffold, Supabase Swift SDK, Google Sign In (2026-03-28)
- [x] Google OAuth + additional calendar scope (`ASWebAuthenticationSession`) (2026-03-28)
- [x] HomeView — real events from Supabase, add/dismiss wired (2026-03-28)
- [x] HomeView — real-time subscription with WebSocket reconnect + 20s polling fallback (2026-03-30)
- [x] ConflictDetailView — CoS reasoning card (notificationMessage as summary, reasoning on expand) + Add/Skip (2026-03-30)
- [x] AddEventDetailView — detected event detail with CoS reasoning wired from DB (2026-03-30)
- [x] DecisionLogView — full history grouped by date (revert not implemented — cut per scope decision)
- [x] SettingsView — basic connection health screen (2026-03-28)
- [x] Profile timezone used end-to-end: fetched on load, applied to all DateFormatters in app (2026-03-30)
- [ ] EventCardView — swipe approve/dismiss
- [ ] Push notifications (APNs + local)
- [ ] Share Extension for iMessage
- [ ] Onboarding flow (connect Gmail, grant permissions)
- [ ] Design polish pass

### Phase 3.5 — Agent Reliability & Real-World Testing (2026-03-30)

This phase emerged from live testing with real emails. Goal: make the two-agent pipeline behave correctly across real-world edge cases before any further feature work.

**Calendar Agent hardening:**
- [x] DST-aware UTC offset injected into Calendar Agent user message — compute actual offset via `Intl.DateTimeFormat` with `shortOffset`, send as "UTC-04:00 on this date" so model doesn't guess EST vs EDT (2026-03-30)
- [x] Calendar Agent prompt rewritten to v2.1 — broader event recognition (casual language, restaurant confirmations, informal "see you Saturday"), explicit confidence guide, clear date/time rules (2026-03-30)
- [x] Draft email filtering in `ingest-event` — Gmail Pub/Sub fires on every draft auto-save; filter `DRAFT` label before processing (2026-03-30)
- [x] PROMPT_VERSION bumped to v2.1 on all prompt changes for audit trail (2026-03-30)

**CoS Agent hardening:**
- [x] CoS prompt rewritten to be decisive — "your calendar is truth, do not hedge" (2026-03-30)
- [x] Multi-day all-day events = travel/trip hard blocks — explicit rule: if incoming event falls within date range, it IS a conflict. Removed incorrect filter that blocked France trip detection (2026-03-30)
- [x] `notification_message` = verdict sentence only. `reasoning` = 1–2 sentence explanation. No more verbose analysis in the user-facing field (2026-03-30)
- [x] `suggest_reschedule` and `needs_attention` recommendations now correctly map to conflict UI (were silently showing as plain "Add" events) (2026-03-30)

**Pipeline reliability:**
- [x] 0–3s random jitter on Anthropic calls in `process-event` — prevents rate limit bursts from concurrent invocations (2026-03-30)
- [x] `maxRetries: 4` on Anthropic client (2026-03-30)
- [x] `cos_decisions` insert error is now thrown and surfaced — was silently failing before (2026-03-30)
- [x] Three-layer dedup: iCal UID exact match → SHA-256 fingerprint → Jaccard fuzzy title match within ±6hr window (2026-03-30)
- [x] Supabase Realtime enabled: `REPLICA IDENTITY FULL` + publication membership for `parsed_events`, `raw_events`, `cos_decisions` (migration 002) (2026-03-30)
- [x] `--no-verify-jwt` deploy flags documented in CLAUDE.md — `ingest-event`, `process-event`, `setup-gmail-watch`, `renew-gmail-watch` all require this (2026-03-30)

**Observability:**
- [x] `scripts/test-pipeline.sh` — end-to-end tracer: polls raw_events → process-event status → parsed_events → cos_decisions, color-coded output, 20s retry for CoS decision, looks back 3min for already-arrived events (2026-03-30)

**Known remaining issues to address next session:**
- [ ] Tune pre-filter in `ingest-event` based on `no_event` / low-confidence Decision Log entries from first week of real data
- [ ] Validate France trip conflict end-to-end with real email (multi-day all-day filter reverted but untested with live data)
- [ ] Confirmation step before calendar write (UX rule: show editable event preview before any Google Calendar write — currently skipped)
- [ ] `conflicts` table: `conflicting_calendar_event_id` is NOT NULL in schema but `matchedCal` can be null — this will cause insert failures for `needs_attention` cases. Fix: make column nullable or always provide a value

### Phase 4 — Testing & Hardening
- [ ] Full end-to-end test checklist (see below)
- [ ] Edge case handling (token revocation, cold starts, duplicate threads)
- [ ] Performance: real-time connection lifecycle, background/foreground

### MVP+1 — Chief of Staff Comes Online (not scoped yet)
- [ ] Memory Layer v1 — structured user profile, readable/writable by all agents
- [ ] CoS becomes top-level router for natural language user input
- [ ] Email Agent — inbox triage, draft for approval, commitment extraction
- [ ] Conversational agent creation — user describes need, CoS configures and launches
- [ ] Cross-agent daily briefing — calendar + email synthesized into one morning message

### Future Agents (not scoped)
- [ ] Commute/Transit Agent
- [ ] Doctor/Health Agent
- [ ] Restaurant Agent
- [ ] Finance Agent
- [ ] Goals Agent
- [ ] Travel Agent

### Calendar Agent Backlog
- [ ] Partiful integration (pending official API or alternative)
- [ ] Automated iMessage parsing (Mac bridge or Shortcuts)
- [ ] CoS autonomous actions (add with call-out log) — earn trust first

---

## Subagents to Use (from awesome-claude-code-subagents)

Source: https://github.com/VoltAgent/awesome-claude-code-subagents

| Subagent | When to use |
| --- | --- |
| `swift-expert` | All SwiftUI code — HomeView, EventCardView, ConflictDetailView, Share Extension, OAuth flow |
| `ui-designer` | Design system refinement, dark theme, mockup iteration |
| `typescript-pro` | All Supabase edge functions (Deno/TypeScript) |
| `sql-pro` | Schema design, pg_trgm fuzzy match queries, RLS policies |
| `prompt-engineer` | Calendar Agent and Chief of Staff Agent prompt iteration |
| `llm-architect` | Multi-agent orchestration design (CoS → Calendar Agent signal format) |
| `security-auditor` | Review OAuth token storage, webhook secret handling, RLS policies |
| `code-reviewer` | Before marking any phase complete |

---

## Critical Files
- `chief of staff/agents/chief-of-staff/CLAUDE.md` — defines the CoS agent's notification philosophy, priority framework, reasoning style. Loaded as system prompt into the `chief-of-staff` edge function. **This is the brain of the product.**
- `chief of staff/agents/calendar/CLAUDE.md` — defines the Calendar Agent's parsing rules, dedup logic, signal format. Loaded as system prompt into `parse-event`.
- `supabase/functions/chief-of-staff/index.ts` — writes `cos_decisions` log entry, sends push notification. **Never writes to Google Calendar. Never reschedules.**
- `supabase/functions/parse-event/index.ts` — Calendar Agent Claude call; pipeline trigger; get the prompt right before building anything downstream
- `supabase/functions/_shared/google-calendar.ts` — shared OAuth token refresh + Calendar API; centralizing prevents duplication
- `ChiefOfStaff/Supabase/RealtimeManager.swift` — drives all live UI updates
- `ChiefOfStaff/Models/COSDecision.swift` — the decision log model; used by DecisionLogView and ConflictDetailView
- `ChiefOfStaff/Views/Home/HomeView.swift` — entry point for UX; sets visual tone
- `ChiefOfStaff/Views/Conflicts/ConflictDetailView.swift` — shows CoS reasoning + Add/Dismiss. No reschedule button.
- `ChiefOfStaff/Views/DecisionLog/DecisionLogView.swift` — full log of every CoS decision; user can mark entries as reverted

---

## Key Gotchas
- **Always inject \****`TODAY_DATE`**\*\* into Claude prompts** — without it, relative dates hallucinate
- **Deduplicate on \****`gmail_message_id`** in metadata — threaded replies resend same email
- **Handle Google refresh token revocation** — catch 401 from Calendar API, clear token, notify user to reconnect
- **Supabase realtime drops in background** — re-subscribe on `scenePhase == .active`
- **Edge function cold starts** — consider merging parse→dedup→conflict into one `process-event` fn
- **Share Extension needs shared Keychain group** with main app target to access auth token
- **SERVICE\_ROLE\_KEY bypasses RLS** — always validate `user_id` explicitly in every edge function

---

## Success Metrics (define before writing code)

| Metric | What it measures | Alert threshold |
| --- | --- | --- |
| Add-rate | % of surfaced events the user taps Add on | <70% = trust/precision problem |
| 7-day notification opt-out | % of users who disable push within 7 days | >20% = too noisy |
| 30-day WAU | Weekly active use at day 30 | <50% = retention problem |
| Duplicate rate | % of surfaced events that are already on calendar | >15% = dedup logic failing |
| Parse error rate | % of `raw_events` that end in `error` status | >5% = prompt or pipeline problem |

Track these in the Decision Log — the data is already there.

---

## End-to-End Test Checklist
- [ ] DDL runs clean, RLS blocks cross-user reads
- [ ] `ingest-event` responds to curl with correct webhook secret
- [ ] `parse-event` creates `parsed_events` row from known email
- [ ] Non-event email (receipt) → `has_event: false` → raw_event status = `no_event`
- [ ] Duplicate event → marked `duplicate`, not added to Calendar
- [ ] Conflict event → `conflicts` row created, iOS notification fires
- [ ] Zapier Gmail Zap → full pipeline → event in Google Calendar
- [ ] iOS real-time subscription receives new event within 15s
- [ ] Swipe approve in iOS → event added to Calendar
- [ ] Conflict detail: Accept → added, Dismiss → dismissed
- [ ] Share Extension: share iMessage text → appears in queue
