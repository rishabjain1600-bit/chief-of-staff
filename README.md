# Chief of Staff

A proactive personal assistant that monitors your Gmail, extracts calendar events using AI, checks them against your Google Calendar for conflicts, and surfaces them on your iPhone for one-tap approval.

Nothing is ever added to your calendar without your explicit tap. The AI proposes. You decide.

---

## The Vision

A modular, agent-based operating system for a person's life. Today: calendar intelligence. Tomorrow: a Chief of Staff that orchestrates specialist agents across every domain — email, commute, travel, health, finance — and synthesizes them into a single proactive layer that knows you better every day.

**The architecture was designed for this from day one.** The two-agent pattern, the agent-agnostic decision log, the polymorphic signal format — all of it points toward a system where new agents are additive, not structural rewrites.

---

## What We Built

### The Pipeline

```
Gmail inbox
    ↓  (Google Pub/Sub push — ~5 second delivery)
ingest-event  →  pre-filter (skip drafts, newsletters, receipts)
    ↓
process-event  →  Calendar Agent (Claude)  →  parse event from email
    ↓
                   deduplication (iCal UID → fingerprint → fuzzy title)
    ↓
                   CoS Agent (Claude)  →  conflict check + verdict
    ↓
                   cos_decisions log  →  iOS realtime update
    ↓
iPhone: CONFLICTS / DETECTED / FILTERED  →  tap Add or Skip
```

Two Claude agents. One shared execution context. Every decision logged before the user is notified.

### Calendar Agent

Reads email the way a smart person would. Not looking for `.ics` attachments — reading for real commitments: restaurant confirmations, "see you Thursday at 7", flight itineraries, Zoom links with times. Returns structured JSON: title, start/end (UTC), location, confidence score.

DST-aware: computes the exact UTC offset for the user's timezone on the email's date using `Intl.DateTimeFormat`. The model never guesses EST vs EDT.

### Chief of Staff Agent

Receives the parsed event plus everything on the user's calendar in a ±48 hour window. Gives a direct verdict — no hedging. Knows that multi-day all-day events are travel blocks (if you're "in France Apr 19–28", a lunch on Apr 27 is a conflict). Outputs a one-sentence notification message and 1–2 sentence reasoning.

Three outcomes: `notify_only` (new event, no issue), `suggest_reschedule` (genuine overlap, one is more flexible), `needs_attention` (no overlap but a real practical problem — flight landing at 6pm, dinner at 6:30pm across town).

### Trust Mode

User-toggleable. When on, events with no conflict and no duplicate are auto-added to Google Calendar by the pipeline. Conflicts and duplicates always require manual review. All auto-adds are logged to the decision table with `user_action = "auto_added"`.

### iOS App (SwiftUI)

- Real-time home screen via Supabase Realtime (WebSocket) — events appear without refreshing
- Three sections: CONFLICTS, DETECTED, FILTERED
- Conflict detail view: CoS reasoning card + both events side by side
- Decision Log: full audit trail of everything the system saw and decided
- Settings: connection health screen (Gmail, Google Calendar) with reconnect
- Dark, minimal design system — near-black background, amber accent, monospaced labels

### Backend (Supabase Edge Functions — Deno/TypeScript)

| Function | Purpose |
|---|---|
| `ingest-event` | Gmail Pub/Sub webhook receiver. Pre-filters, dedupes by message ID, kicks off pipeline. |
| `process-event` | Full pipeline: parse → dedup → conflict → CoS → log. Single execution context. |
| `add-to-calendar` | JWT-authenticated. Called by iOS on user tap. Writes to Google Calendar. |
| `resolve-conflict` | JWT-authenticated. Called by iOS on "Skip for now". Marks dismissed. |
| `setup-gmail-watch` | Called after sign-in. Starts Gmail Pub/Sub `watch()` for this user. |
| `renew-gmail-watch` | Called by pg_cron every 6 days. Renews watch for all users. |

### Database (Postgres via Supabase)

| Table | What it stores |
|---|---|
| `profiles` | User auth, Google tokens, timezone, trust_mode |
| `raw_events` | Every incoming email before processing |
| `parsed_events` | Events extracted by Calendar Agent, with status |
| `conflicts` | Details of what the detected event conflicts with |
| `cos_decisions` | Full audit log — polymorphic, works for any future agent |

RLS on every table. Service role key for edge functions only. `user_id` always from JWT claims, never from the request body.

---

## Stack

- **Backend:** Supabase (Postgres, Edge Functions, Realtime, Auth)
- **AI:** Anthropic Claude (`claude-sonnet-4-6`) via `@anthropic-ai/sdk`
- **Email:** Gmail Push API (Google Pub/Sub) — real-time, no polling
- **Calendar:** Google Calendar API (read for conflict check, write on user approval)
- **iOS:** SwiftUI, iOS 17+, Supabase Swift SDK
- **Runtime:** Deno (edge functions)

---

## Setup

### Prerequisites

- Supabase project
- Google Cloud project with Gmail API + Calendar API enabled and OAuth credentials
- Google Cloud Pub/Sub topic with Supabase function URL as the push endpoint
- Anthropic API key

### Environment Variables (Supabase secrets)

```
ANTHROPIC_API_KEY        — Anthropic API key
GOOGLE_CLIENT_ID         — Google OAuth client ID
GOOGLE_CLIENT_SECRET     — Google OAuth client secret
GMAIL_PUBSUB_TOPIC       — Full Pub/Sub topic name (projects/YOUR_PROJECT/topics/YOUR_TOPIC)
PUBSUB_PUSH_TOKEN        — A secret token you generate; passed as ?token= on the ingest-event URL
```

Supabase injects `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, and `SUPABASE_ANON_KEY` automatically.

### Database

Run the migrations in order:

```bash
supabase db push
```

Or apply manually in the Supabase SQL Editor:
1. `supabase/migrations/001_initial_schema.sql`
2. `supabase/migrations/002_realtime_publication.sql`
3. `supabase/migrations/003_trust_mode.sql`

### Deploy Edge Functions

```bash
# No-JWT functions (called by Pub/Sub or cron — not by users)
supabase functions deploy ingest-event --project-ref YOUR_PROJECT_REF --no-verify-jwt
supabase functions deploy process-event --project-ref YOUR_PROJECT_REF --no-verify-jwt
supabase functions deploy setup-gmail-watch --project-ref YOUR_PROJECT_REF --no-verify-jwt
supabase functions deploy renew-gmail-watch --project-ref YOUR_PROJECT_REF --no-verify-jwt

# JWT functions (called by iOS with user token)
supabase functions deploy add-to-calendar --project-ref YOUR_PROJECT_REF
supabase functions deploy resolve-conflict --project-ref YOUR_PROJECT_REF
```

### iOS

1. Open `ios/ChiefOfStaff.xcodeproj` in Xcode
2. In `ios/ChiefOfStaff/Auth/AuthManager.swift`, replace `YOUR_SUPABASE_URL` and `YOUR_SUPABASE_ANON_KEY` with your project values
3. Configure Google Sign-In OAuth in Supabase Auth settings
4. Build and run on a device or simulator (iOS 17+)

### Test the Pipeline

After setup, send a test email to your connected Gmail account, then:

```bash
./scripts/test-pipeline.sh
```

The script polls the database in real time and shows each stage — ingest, parse, CoS decision — as it completes.

---

## Architecture Notes

**Why two agents?** The Calendar Agent has one job: read text and extract events. The CoS Agent has one job: reason about a new event against the existing calendar. Separation of concerns means better outputs from each (focused prompts outperform general ones), and the architecture already supports adding future agents (Email Agent, Commute Agent, Travel Agent) without a rewrite. The CoS edge function is already a router — new signal types are new cases, not structural changes.

**Why single execution context for process-event?** Chained async edge function invocations have no shared error boundary, multiply cold starts, and swallow failures silently. parse → dedup → conflict → CoS all run in one `Deno.serve` handler.

**Why log before notify?** The `cos_decisions` row is written before any notification goes out. The log is the audit trail. If something showed up wrong, you can see exactly what the AI saw and what it decided. No notification without a record.

**The dedup stack:** iCal UID (exact match) → SHA-256 fingerprint of normalized title + date + organizer → fuzzy title match (word overlap within 6 hours). Three layers catches duplicates from multiple sends of the same invite.

---

## What's Not Built Yet

- Push notifications (APNs) — the CoS verdict is ready; delivery to the device isn't wired
- Confirmation step before calendar write — the review-before-write screen is designed but not built
- Swipe gestures — Add and Skip are tappable; swipe isn't wired
- iMessage — manual Share Extension only; no automatic monitoring
- Memory Layer — no cross-session user profiling yet (MVP+1)
- CoS as conversational router — currently receives only structured signals (MVP+1)

---

## File Map

```
├── ARCHITECTURE.md              — Plain-English system architecture walkthrough
├── ROADMAP.md                   — Full implementation plan with phase tracking
├── CLAUDE.md                    — Architectural rules and decisions (Claude Code context)
├── agents/
│   ├── calendar/CLAUDE.md       — Calendar Agent system prompt + spec
│   └── chief-of-staff/CLAUDE.md — CoS Agent system prompt + spec
├── supabase/
│   ├── functions/
│   │   ├── _shared/
│   │   │   ├── claude.ts        — Both agent prompts + Anthropic client
│   │   │   ├── google-calendar.ts — Calendar API + OAuth token refresh
│   │   │   └── cors.ts
│   │   ├── ingest-event/        — Gmail Pub/Sub receiver
│   │   ├── process-event/       — Full pipeline (parse → dedup → CoS → log)
│   │   ├── add-to-calendar/     — User-triggered calendar write
│   │   ├── resolve-conflict/    — User-triggered dismiss
│   │   ├── setup-gmail-watch/   — Start Gmail push subscription
│   │   └── renew-gmail-watch/   — Renew push subscription (cron)
│   └── migrations/
│       ├── 001_initial_schema.sql
│       ├── 002_realtime_publication.sql
│       └── 003_trust_mode.sql
├── ios/
│   └── ChiefOfStaff/            — SwiftUI iOS app
│       ├── Auth/AuthManager.swift
│       ├── Models/
│       ├── ViewModels/
│       ├── Views/
│       └── Components/
├── scripts/
│   └── test-pipeline.sh         — End-to-end pipeline tracer
└── chief_of_staff_market_research.md — Competitive landscape research
```
