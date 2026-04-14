# Chief of Staff — How It Works
*A plain-English guide to the system architecture for non-technical readers.*

---

## What problem are we solving?

Calendar events don't just live in calendar invites. They live in a restaurant confirmation email, a casual "see you Thursday at 7" text, a Zoom link buried in the middle of a paragraph. Most people miss them, copy them wrong, or add them to the wrong day.

Chief of Staff monitors where you communicate and does the work of noticing, parsing, and surfacing these moments — so nothing falls through the cracks. It never acts without you. It just makes sure you always know what you might be missing.

---

## The big picture

```
Your Gmail inbox
      ↓
  [ Chief of Staff backend sees new email ]
      ↓
  AI Agent #1: "Is there a calendar event in here?"
      ↓
  AI Agent #2: "Does this conflict with anything already on your calendar?"
      ↓
  Your iPhone: "Here's what I found. What do you want to do?"
      ↓
  You decide. You tap Add or Skip. Nothing happens without you.
```

That's the whole loop. Two AI agents, one decision, always yours to make.

---

## Step by step: what happens when you get an email

### 1. Gmail sees the email — instantly

We use Gmail's official push notification system (Google Pub/Sub). The moment an email arrives in your inbox, Google pings our backend within about 5 seconds. No polling, no waiting, no Zapier running every 15 minutes.

**What doesn't happen:** we don't read your whole inbox. We receive a notification that says "a new email arrived," then fetch only that specific email.

---

### 2. Quick pre-filter: is this worth looking at?

Before spending anything on AI, the system does a fast check:

- Does the subject line contain words like "confirmation," "appointment," "reservation," "dinner," "flight," "interview"?
- Is it from a known event sender (Resy, OpenTable, Eventbrite, etc.)?
- Does it have a calendar attachment (.ics file)?
- Is it clearly junk (newsletter, promo, unsubscribe)?

If it passes, it goes to the AI. If it's junk, it's quietly logged as "filtered" and you can see it in the Decision Log. Nothing is silently discarded — it's just not worth your attention.

One important filter: Gmail fires a notification every time you auto-save a draft. We check for the DRAFT label and skip it before anything else runs. Without this, one composed email would generate 5–10 duplicate entries.

---

### 3. AI Agent #1: The Calendar Agent

This is a Claude AI model with one job: read the email and decide if there's a real commitment in it.

It's not looking for calendar attachments. It's reading the way a smart person would:
- A restaurant confirmation implies dinner plans at a specific time
- "Just confirming Thursday at 2pm" is a real commitment
- A flight itinerary has a departure time
- "See you Saturday at 7" is a real event

If it finds an event, it extracts: title, date, start time, end time (if given), location, and a confidence score (how certain it is about the details).

**The confidence score** is never shown to you as a number. It drives a color dot on the card: green means high confidence, yellow means some ambiguity, red means the AI is guessing. You decide whether to add it regardless of the color.

**Timezone handling:** Time zones are tricky, especially in summer vs. winter (DST). We compute the exact UTC offset for your timezone on the date the email was sent and pass it explicitly to the AI. This is why "12pm EST" doesn't accidentally become "12pm EDT" — a mistake that would put your lunch an hour off.

---

### 4. Deduplication: have we seen this before?

Before doing anything else, the system checks: is this already on your calendar or already in our system?

We check three ways, in order:
1. **iCal UID** — calendar invites have a unique ID baked in. If we've seen that ID before, it's a duplicate.
2. **Fingerprint** — we hash (scramble) the combination of title + date + organizer email into a short code. Same code = same event.
3. **Fuzzy title match** — if two events have similar-enough titles within 6 hours of each other, they're likely the same event sent from two different emails. We use a word-overlap score to catch these.

If it's a duplicate, we log it to the Decision Log so you can see it was found and skipped. Nothing is silently dropped.

---

### 5. AI Agent #2: The Chief of Staff Agent

This agent gets the parsed event plus a list of everything already on your calendar in the surrounding time window. Its job: give you a clear verdict.

It knows:
- Which events are all-day markers (birthdays, holidays) vs. real time blocks
- That multi-day all-day events are travel or trips — if you're "in France Apr 19–28" on your calendar, that is ground truth. A lunch on Apr 27 is a conflict.
- That a 5pm event and a 9:15pm event on the same night are NOT a conflict — they're just two things in an evening.
- How to reason about travel time: a flight landing at 6pm with a dinner at 6:30pm across town is a practical conflict even if the times don't technically overlap.

**What it outputs:**
- `notification_message` — the verdict. One sentence. "Lunch with Sara on Apr 27 conflicts — you're in France until Apr 28." This is what you see first.
- `reasoning` — a brief explanation. "Your calendar shows a France trip Apr 19–28. This event falls within that window." Tap to expand.
- A recommendation: `notify_only` (no conflict, just letting you know), `suggest_reschedule` (conflict, one is more flexible), or `needs_attention` (no technical overlap, but a real practical problem).

**The rule:** the AI never hedges. Your calendar is truth. If something is on your calendar, it is happening. The CoS doesn't say "worth confirming if you're back" — it says "you're in France, this is a conflict."

---

### 6. Everything is logged before you're notified

Before anything reaches your phone, a row is written to the Decision Log (`cos_decisions` table). This is a non-negotiable rule in the system.

Every event the system sees — whether it resulted in a notification, was a duplicate, was filtered as junk, or couldn't be parsed — has a record. The Decision Log in the app is a direct view into this table.

This is the audit trail. If something showed up wrong, you can see exactly what the AI saw and what it decided.

---

### 7. Your iPhone gets updated — in real time

The iOS app maintains a live connection to the backend (Supabase Realtime via WebSocket). When a new event is processed and ready to show you, it appears on your home screen without you having to refresh.

As a fallback, if the live connection goes quiet (network hiccup, app backgrounded), the app polls the backend every 20 seconds to catch anything it missed. You should never have to pull-to-refresh.

---

### 8. You decide

Every event lands in one of three buckets on the home screen:

- **CONFLICTS** — something that needs your attention, has a real conflict or scheduling concern
- **DETECTED** — new events with no conflicts, ready to add
- **FILTERED** — things that came in but didn't look like events (for transparency)

Tap a conflict → see the CoS reasoning and both events side by side → Add or Skip.
Tap a detected event → see the details → Add or Skip.

**Nothing happens to your calendar until you tap Add.** Even then, we're planning a confirmation step where you can review and edit the event details before it writes to Google Calendar. (This is in the roadmap but not yet built.)

---

## The two databases at play

**Supabase (our backend database):**
- `raw_events` — every email that came in, before any processing
- `parsed_events` — events the Calendar Agent extracted, with status (pending, conflict, added, dismissed)
- `conflicts` — details of what the detected event conflicts with
- `cos_decisions` — the full Decision Log: every AI recommendation, verdict, and what you did with it

**Google Calendar:**
- Read-only during event detection (the AI checks what's already there)
- Written to only when you explicitly tap "Add to Calendar"

---

## The rules we don't break

These are in the code as hard constraints:

| Rule | Why |
|------|-----|
| CoS never adds to your calendar automatically | Trust is earned, not assumed. Phase 1: you close every loop. |
| Every decision is logged before you're notified | No notification without an audit trail. |
| `user_id` always comes from your auth token, never from the request | Security — can't spoof another user's data. |
| All-day multi-day calendar events = hard travel blocks | If it's on your calendar, it's happening. The AI treats it as truth. |
| DRAFT emails are skipped immediately | Gmail fires on every draft save. Without this, one email = 5 raw events. |

---

## What's not built yet

- **Push notifications** — the CoS reasoning and verdict are ready; APNs delivery to your phone isn't wired up yet
- **Confirmation step before calendar write** — you tap Add, it writes immediately. The review-before-write screen is planned but not built
- **Swipe gestures** — Add and Skip are tappable; swipe-to-approve isn't wired yet
- **iMessage** — manual Share Extension only; not monitoring iMessage automatically

---

## Why two AI agents instead of one?

The short answer: separation of concerns, and it's the foundation for the bigger vision.

Agent #1 (Calendar Agent) has one job: read text and extract events. It doesn't know anything about your calendar.

Agent #2 (Chief of Staff) has one job: given a new event and your existing calendar, make a judgment call. It doesn't read emails at all.

Keeping them separate means:
- Better outputs from each (focused prompts outperform general ones)
- You can improve one without touching the other
- Future agents (Email Agent, Travel Agent, etc.) all feed into the same Chief of Staff — the architecture already supports this without any rewrite

The Chief of Staff is designed to be a router. Today it receives signals from the Calendar Agent. Tomorrow it could receive signals from an Email Agent, a Commute Agent, or a Health Agent — and the CoS reasons across all of them.
