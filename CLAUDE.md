# Chief of Staff — Product Brain

This file is the persistent memory for the Chief of Staff project. It stores product decisions, architectural rules, and directives that must survive across sessions.

**ROADMAP.md** contains the full implementation plan with phase tracking. Read it at the start of every session.

---

## Deconfliction Rule

**Newest rule wins.** When a new rule or decision is added that conflicts with an existing one, delete the conflicting entry and preserve only the newest. Every entry should have a date so conflicts can be resolved by recency.

---

## Architectural Rules (2026-03-24)

**[2026-04-03] Trust mode is live** — Auto-add is user-toggleable via the home screen card and persisted to `profiles.trust_mode`. When on, events with `recommendation: notify_only` (no conflict, no duplicate) are added to Google Calendar automatically by `process-event`. Conflicts and duplicates always require manual review regardless. All auto-adds are logged to `cos_decisions` with `user_action = "auto_added"` and appear in the Decision Log as "Added by agent".

**[2026-03-24] Every CoS decision is logged before notification** — The `cos_decisions` table gets a row before any APNs push is sent. No exceptions. The log is the audit trail.

**[2026-03-24] Single process-event edge function** — No chained async invocations. parse → dedup → conflict → CoS all run in one execution context with shared error boundary.

**[2026-03-24] JWT auth for iOS-triggered functions** — `add-to-calendar` and `resolve-conflict` validate Supabase JWT from Authorization header. `user_id` comes from JWT claims, never from request body.

**[2026-03-24] Polymorphic signal reference in cos\_decisions** — Use `source_entity_type` + `source_entity_id` pair, not a direct `parsed_event_id` FK. Supports future agents without schema migration.

**[2026-03-24] Gmail Push API, not Zapier** — Real-time delivery via Google Pub/Sub watch(). Renew every 6 days via pg_cron. Zapier removed from stack entirely.

**[2026-03-24] Two agents, both have CLAUDE.md** — Calendar Agent: `agents/calendar/CLAUDE.md`. Chief of Staff Agent: `agents/chief-of-staff/CLAUDE.md`. These are loaded as system prompts into their respective edge functions.

---

## UX Rules (2026-03-24)

**[2026-03-24] No confidence number shown to users** — Replaced with color dot: green (>0.85), yellow (0.60–0.85), red (<0.60).

**[2026-03-24] "Dismiss" is "Skip for now"** — Show undo snackbar for 5 seconds after tap. Decision Log is the recovery path.

**[2026-03-24] Confirmation step before calendar write** — After user taps "Add", show editable event preview (title, date, time, location). User confirms before any write to Google Calendar.

**[2026-03-24] CoS reasoning is compact by default** — Two-sentence summary in card. Tap to expand full reasoning. Track expansion rate — if nobody taps, move full reasoning to Decision Log only.

**[2026-03-24] Settings = connection health screen** — Show Gmail, Google Calendar, iMessage as separate connections with last-sync timestamps and reconnect buttons. Auth expiry shows banner on Home screen + push notification.

**[2026-03-24] Decision Log surfaces duplicates** — Silent deduplication is not silent to the user. Log every skipped duplicate: "Found Sara's Birthday — already on your calendar. Skipped."

**[2026-03-24] iMessage is manual, not monitoring** — Share Extension only. Copy everywhere says "Add from iMessage" not "iMessage monitoring."

---

## Process Rules (2026-03-24)

**[2026-03-24] Mark phases complete in ROADMAP.md** — When any task or phase is finished, immediately update the corresponding checkbox in ROADMAP.md. ROADMAP.md is the source of truth for what's done and what's next. Never let it drift from reality.

**[2026-03-25] Check ROADMAP.md checkboxes at session start** — At the start of every session, read ROADMAP.md and report which tasks are checked vs. unchecked. This is how we orient to where we are in the build. Do this before any other work.

**[2026-03-25] Never use the Agent tool** — Do not spawn subagents (swift-expert, typescript-pro, or any other). Token cost is too high. Do all work directly using Read, Edit, Write, Bash, Grep, Glob.

**[2026-03-26] Save last prompt on session end** — When the user says they are ending for the day, save a memory recording the exact next step or question I was about to ask them, so the next session can resume without losing that thread. Save it as a project memory titled "Last session handoff".

**[2026-03-30] Auto-deploy Supabase functions after changes** — After editing any file under `supabase/functions/`, immediately deploy the affected function(s) with `supabase functions deploy <name> --project-ref YOUR_PROJECT_REF`. The CLI ignores config.toml — `--no-verify-jwt` must be passed explicitly for: `ingest-event` (called by Google Pub/Sub), `process-event` (called by ingest-event), `setup-gmail-watch`, `renew-gmail-watch`. Only `add-to-calendar` and `resolve-conflict` use JWT (called by iOS with user token). Deploy all changed functions before finishing the task.

---

## Agent Rules (2026-03-30)

**[2026-03-30] Bump PROMPT\_VERSION on every agent prompt change** — `PROMPT_VERSION` lives in `supabase/functions/_shared/claude.ts` and is written to every `parsed_events` row. Increment it (v2.0 → v2.1) whenever either agent prompt changes. This is how we audit which rows were processed by which prompt and re-process old events after prompt improvements.

**[2026-03-30] CoS output format is strict** — `notification_message` = one verdict sentence, no hedging, names the events. `reasoning` = 1–2 sentences max explaining why. These map directly to what the user reads first vs. taps to expand. Never let these drift verbose.

**[2026-03-30] Multi-day all-day calendar events = hard travel blocks** — The CoS Agent must treat multi-day all-day events as confirmed trips/travel, not soft markers. If an incoming event falls within the date range of a multi-day all-day block, it is a conflict. Do not filter these out of the nearby events list — they must reach CoS. Single-day all-day events (birthdays, holidays) are markers only.

**[2026-03-30] Always inject DST-aware UTC offset into Calendar Agent** — Compute the actual offset for the user's timezone on the current date using `Intl.DateTimeFormat` with `shortOffset`. Pass it as "UTC-04:00 on this date" in the user message. Never let the model guess EST vs EDT — it will get it wrong half the year.

**[2026-03-30] Always filter DRAFT label in ingest-event** — Gmail Pub/Sub fires on every auto-save of a draft. Check `message.labelIds?.includes("DRAFT")` and skip before doing anything else. Without this, one composed email can generate 5–10 raw_events rows.

---

## Testing Flags (2026-03-26)

**[2026-03-26] Surface all confidence levels during testing** — CoS Agent notifies on all events including low confidence. Pre-filter in ingest-event only blocks obvious junk (newsletters, receipts). Tighten both after first week of real data — tune based on what's showing up in cos_decisions with `has_event: false` or low confidence.

---

## Scope Boundaries (2026-03-24)

**[2026-03-24] Partiful out of scope Phase 1** — No email integration available. Revisit when official API ships.

**[2026-03-24] No Memory Layer in MVP** — profiles table is generic but no cross-session user profiling. Memory Layer is MVP+1.

**[2026-03-24] No CoS chat interface in MVP** — CoS receives only structured signals from Calendar Agent. Natural language routing is MVP+1.

