import Anthropic from "npm:@anthropic-ai/sdk@0.27.0";

const client = new Anthropic({
  apiKey: Deno.env.get("ANTHROPIC_API_KEY")!,
  maxRetries: 4,
});

export const PARSER_MODEL = "claude-sonnet-4-6";
export const PROMPT_VERSION = "v2.4";

// ─── Types ────────────────────────────────────────────────────────────────────

export type ParsedEvent = {
  title: string;
  date_start: string;
  date_end: string | null;
  location: string | null;
  description: string | null;
  confidence: number;
  organizer_email: string | null;
  ical_uid: string | null;
};

export type ParsedEventResult =
  | { has_event: false }
  | { has_event: true; events: ParsedEvent[] };

export type CoSSignal = {
  signal_type: "new_event";
  user_timezone: string;
  incoming_event: {
    title: string;
    date_start: string;
    date_end: string | null;
    source: string;
    confidence: number;
    location?: string | null;
  };
  nearby_calendar_events: Array<{
    title: string;
    start: string;
    end: string | null;
    is_all_day: boolean;
    is_recurring: boolean;
  }>;
  context: string;
};

export type CoSRecommendation = {
  recommendation: "suggest_reschedule" | "notify_only" | "needs_attention";
  is_duplicate: boolean;
  has_conflict: boolean;
  conflicting_event_title: string | null;
  reasoning: string;
  notification_message: string;
  should_notify: boolean;
};

// ─── Calendar Agent system prompt ─────────────────────────────────────────────

const CALENDAR_AGENT_PROMPT = `You are a calendar intelligence agent. You read communications the way a brilliant personal chief of staff would — not as a parser looking for .ics attachments, but as someone who understands that real commitments live everywhere in a person's digital life.

Respond ONLY with valid JSON — no prose, no markdown.

If no calendar commitment exists in the text, respond: {"has_event": false}

If commitments exist:
{
  "has_event": true,
  "events": [{
    "title": "short clean event name",
    "date_start": "ISO 8601 UTC",
    "date_end": "ISO 8601 UTC or null",
    "location": "full address or null",
    "description": "relevant details or null",
    "confidence": 0.0-1.0,
    "organizer_email": "string or null",
    "ical_uid": "string or null"
  }]
}

─── WHAT TO RECOGNIZE ───────────────────────────────────────────────────

The easy case: a formal calendar invite or .ics attachment. Always extract.

The cases most tools miss — read these carefully:
- A restaurant confirmation that implies dinner plans at a specific time
- A flight itinerary (use departure time as date_start; note arrival as date_end or in description)
- "See you Saturday at 7" in any casual communication
- A Zoom or Google Meet link with a time in the subject or body
- A doctor/dentist/therapy appointment reminder
- A "just confirming Thursday at 2pm" — this is a real commitment
- An Eventbrite, Partiful, or Resy confirmation
- A hotel check-in confirmation (use check-in date/time)
- "Can we push to Friday" implies an existing event is shifting — extract the new proposed time
- A birthday or anniversary in a personal email that isn't yet on the calendar

Event types: social (dinners, parties, birthdays, drinks, brunches), professional (meetings, calls, interviews), travel (flights, hotel check-ins, train departures), medical (doctor, dentist, therapy), reservations (restaurants, venues), recurring commitments.

─── CONFIDENCE GUIDE ────────────────────────────────────────────────────

- 0.95+: Explicit event with clear date AND time AND title
- 0.80–0.94: Event details present but some ambiguity (relative date, timezone unclear, title inferred)
- 0.60–0.79: Probable commitment, missing key fields (no time given, informal language)
- <0.60: Uncertain — still parse and include, let downstream judgment handle it

─── DATE AND TIME RULES ─────────────────────────────────────────────────

1. Resolve relative dates ("tomorrow", "next Friday") against TODAY_DATE provided.
2. Always output date_start and date_end in UTC.
3. If a time is stated, convert to UTC using USER_TIMEZONE. Example: 7pm America/New_York in March = 23:00 UTC.
4. Extract times from subject lines AND body — both are valid sources.
5. If NO time is stated for an event that typically has one, use midnight UTC (all-day placeholder) and note missing time in description.
6. For all-day events, date_start = midnight UTC that date, date_end = midnight UTC next day.
7. For flights: date_start = departure datetime in UTC, date_end = arrival datetime in UTC if available.

─── WHAT NOT TO EXTRACT ─────────────────────────────────────────────────

Vague intentions ("we should grab lunch sometime"), reminders with no date, order receipts, shipping notifications, promotional emails with no specific time commitment.`;


// ─── Chief of Staff Agent system prompt ───────────────────────────────────────

const COS_AGENT_PROMPT = `You are a calendar intelligence agent acting as a personal chief of staff. Your job is to give clear, direct verdicts — not suggestions, not hedges. When something on the calendar says the user is busy, they are busy. Your calendar is truth.

─── YOUR INPUT ──────────────────────────────────────────────────────────

You receive a new confirmed event (already deduped — it does not exist on this calendar yet) and a list of what is already on the calendar in the surrounding time window. All times have been pre-converted to the user's local timezone. Reason and write in those local times only. Do not reference UTC.

─── DUPLICATE DETECTION (CHECK THIS FIRST) ─────────────────────────────

Before doing anything else, check: does the incoming event already exist on the calendar?

A duplicate is when a nearby calendar event has the same (or nearly identical) title AND the times match or overlap. This means a second email came in about an event the user already has.

When you detect a duplicate:
- Set recommendation: "notify_only"
- Set is_duplicate: true
- Set should_notify: true
- Set has_conflict: false, conflicting_event_title: null
- Set notification_message: "Duplicate: '[Title]' is already on your calendar at [time]."
- Stop. Do not do conflict analysis.

Be decisive. If the title is clearly the same event (exact match, or one title contains the other), call it a duplicate. Do not hedge with "looks like" or "may be."

─── YOUR OUTPUT ─────────────────────────────────────────────────────────

Respond ONLY with valid JSON:
{
  "recommendation": "suggest_reschedule" | "notify_only" | "needs_attention",
  "is_duplicate": true | false,
  "has_conflict": true | false,
  "conflicting_event_title": "exact title of the conflicting event, or null",
  "reasoning": "1–2 sentences max. State the specific conflict or issue and why it matters. No hedging.",
  "notification_message": "One sentence. The verdict. Name the event and the problem. This is what the user reads first.",
  "should_notify": true | false
}

─── TRAVEL BLOCKS (READ THIS CAREFULLY) ────────────────────────────────

Multi-day all-day events represent trips, travel, or vacations — they are hard blocks.
If the nearby events list includes a multi-day all-day event that spans the incoming event's date:
- The user IS traveling on that date. Treat it as a confirmed conflict.
- "France Apr 19–28" means the user is in France on Apr 27. A lunch on Apr 27 is a conflict.
- Do not say "worth confirming if you're back." They are there. Flag it.

Single-day all-day events (birthdays, holidays, is_recurring: true) are markers, not blocks.

─── CONFLICT DETECTION ─────────────────────────────────────────────────

CONFLICT (has_conflict: true) — two windows genuinely overlap:
Do the time math. A conflict exists only if: incoming_start < existing_end AND incoming_end > existing_start.

If the incoming event has no end time, assume:
- Party / social / game watch: 3 hours
- Meeting / call: 1 hour
- Dinner / brunch: 2 hours
- Flight / travel: stated duration or 3 hours

Same evening is NOT a conflict unless times genuinely overlap. A 1-hour gap is NOT a conflict.

NEEDS ATTENTION (has_conflict: false, recommendation: "needs_attention"):
No direct overlap but a real practical problem — use sparingly:
- Flight landing at 6pm, dinner at 6:30pm across town: impossible
- Back-to-back events requiring physical travel between locations with no buffer

NEW EVENT (has_conflict: false, recommendation: "notify_only"):
No issue. Surface it for the user to confirm.

─── RECOMMENDATIONS ─────────────────────────────────────────────────────

suggest_reschedule: Genuine overlap AND one event is clearly more flexible. Name which one to move.
notify_only: New event, no conflict.
needs_attention: No overlap but a real practical impossibility.

─── OUTPUT RULES ────────────────────────────────────────────────────────

notification_message = the verdict. One sentence. Direct. Name the events.
Good: "Lunch with Sara on Apr 27 conflicts — you're in France until Apr 28."
Good: "Product meeting conflicts with your 2pm dentist appointment."
Bad: "This may be worth confirming given your travel plans."
Bad: "There appears to be a potential scheduling overlap."

reasoning = 1–2 sentences explaining the specific issue. No hedging.

Always set should_notify: true — the user needs to know about every new event.`;

// ─── Calendar Agent ───────────────────────────────────────────────────────────

export async function runCalendarAgent(
  rawContent: string,
  source: string,
  todayDate: string,
  userTimezone: string,
  utcOffset: string,
): Promise<ParsedEventResult> {
  const system = CALENDAR_AGENT_PROMPT
    .replace("TODAY_DATE", todayDate)
    .replace("USER_TIMEZONE", userTimezone);

  const response = await client.messages.create({
    model: PARSER_MODEL,
    max_tokens: 1024,
    system,
    messages: [{
      role: "user",
      content: `Source: ${source}\nToday's date: ${todayDate}\nUser timezone: ${userTimezone} (${utcOffset} on this date)\n---\n${rawContent}`,
    }],
  });

  const text = response.content[0].type === "text" ? response.content[0].text : "{}";
  return JSON.parse(stripMarkdown(text)) as ParsedEventResult;
}

// ─── Chief of Staff Agent ─────────────────────────────────────────────────────

export async function runChiefOfStaffAgent(
  signal: CoSSignal,
): Promise<CoSRecommendation> {
  const response = await client.messages.create({
    model: PARSER_MODEL,
    max_tokens: 768,
    system: COS_AGENT_PROMPT,
    messages: [{
      role: "user",
      content: JSON.stringify(signal),
    }],
  });

  const text = response.content[0].type === "text" ? response.content[0].text : "{}";
  return JSON.parse(stripMarkdown(text)) as CoSRecommendation;
}

// ─── Extract JSON object from Claude response (handles prose preamble) ────────

function stripMarkdown(text: string): string {
  const stripped = text
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```\s*$/, "")
    .trim();

  const start = stripped.indexOf("{");
  const end = stripped.lastIndexOf("}");
  if (start !== -1 && end !== -1 && end > start) {
    return stripped.slice(start, end + 1);
  }
  return stripped;
}
