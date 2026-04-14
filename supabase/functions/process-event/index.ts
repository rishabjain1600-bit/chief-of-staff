// process-event — single execution context for the full pipeline
// parse → dedup → conflict-check → CoS Agent → push notification
//
// Called by ingest-event. Uses service role key — bypasses RLS.

import { createClient } from "npm:@supabase/supabase-js@2";
import { createHash } from "node:crypto";
import { corsHeaders, handleCors } from "../_shared/cors.ts";
import {
  runCalendarAgent,
  runChiefOfStaffAgent,
  PARSER_MODEL,
  PROMPT_VERSION,
  type ParsedEvent,
} from "../_shared/claude.ts";
import {
  getValidAccessToken,
  getEventsInWindow,
  addEventToCalendar,
} from "../_shared/google-calendar.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const { raw_event_id } = await req.json();
    if (!raw_event_id) return error("raw_event_id required", 400);

    // Jitter: spread concurrent invocations to avoid Anthropic rate limit bursts
    await new Promise((r) => setTimeout(r, Math.random() * 3000));

    // ── 1. Fetch raw event ──────────────────────────────────────────────────
    const { data: rawEvent, error: fetchErr } = await supabase
      .from("raw_events")
      .select("*, profiles(timezone, google_calendar_id, trust_mode)")
      .eq("id", raw_event_id)
      .single();

    if (fetchErr || !rawEvent) return error("Raw event not found", 404);

    const userId = rawEvent.user_id;
    const timezone = rawEvent.profiles?.timezone ?? "UTC";
    const calendarId = rawEvent.profiles?.google_calendar_id ?? "primary";
    const todayDate = new Date().toISOString().split("T")[0];

    // Mark as parsing
    await supabase
      .from("raw_events")
      .update({ status: "parsing" })
      .eq("id", raw_event_id);

    // ── 2. Calendar Agent — parse ───────────────────────────────────────────
    const utcOffset = getUtcOffsetStr(timezone, new Date());
    let parseResult;
    try {
      parseResult = await runCalendarAgent(
        rawEvent.raw_content,
        rawEvent.source,
        todayDate,
        timezone,
        utcOffset,
      );
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      console.error("Calendar Agent error:", msg);
      await markRawError(raw_event_id, `Parse error: ${msg}`);
      return error(`Parse failed: ${msg}`, 500);
    }

    if (!parseResult.has_event) {
      await supabase
        .from("raw_events")
        .update({ status: "no_event" })
        .eq("id", raw_event_id);
      return ok({ status: "no_event" });
    }

    // ── 3. Process each parsed event ───────────────────────────────────────
    for (const event of parseResult.events) {
      await processEvent(event, rawEvent, userId, calendarId, timezone);
    }

    await supabase
      .from("raw_events")
      .update({ status: "parsed" })
      .eq("id", raw_event_id);

    return ok({ status: "processed", events: parseResult.events.length });
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e);
    console.error("process-event top-level error:", msg);
    return error(msg, 500);
  }
});

// ─── Process a single parsed event ─────────────────────────────────────────

async function processEvent(
  event: ParsedEvent,
  rawEvent: Record<string, unknown>,
  userId: string,
  calendarId: string,
  timezone: string,
) {
  const fingerprint = computeFingerprint(
    event.title,
    event.date_start,
    event.organizer_email,
  );

  // ── 3a. Insert parsed_event ──────────────────────────────────────────────
  const { data: parsedEvent, error: insertErr } = await supabase
    .from("parsed_events")
    .insert({
      user_id: userId,
      raw_event_id: rawEvent.id,
      title: event.title,
      date_start: event.date_start,
      date_end: event.date_end,
      location: event.location,
      description: event.description,
      confidence: event.confidence,
      event_fingerprint: fingerprint,
      ical_uid: event.ical_uid,
      prompt_version: PROMPT_VERSION,
      parser_model: PARSER_MODEL,
      status: "pending_review",
    })
    .select()
    .single();

  if (insertErr || !parsedEvent) throw new Error(`Insert parsed_event failed: ${insertErr?.message}`);

  // ── 3c. Fetch nearby calendar events ────────────────────────────────────
  let nearbyCalEvents: Array<{ title: string; start: string; end: string | null; is_all_day: boolean }> = [];
  let rawCalEvents: Awaited<ReturnType<typeof getEventsInWindow>> = [];

  try {
    const accessToken = await getValidAccessToken(supabase, userId);
    // Widen window: 24h before to 48h after to catch multi-day events and travel blocks
    const windowStart = new Date(
      new Date(event.date_start).getTime() - 24 * 60 * 60 * 1000,
    ).toISOString();
    const windowEnd = new Date(
      new Date(event.date_end ?? event.date_start).getTime() + 48 * 60 * 60 * 1000,
    ).toISOString();

    rawCalEvents = await getEventsInWindow(accessToken, calendarId, windowStart, windowEnd);
    nearbyCalEvents = rawCalEvents
      .filter((e) => e.id !== parsedEvent.calendar_event_id)
      .map((e) => ({
        title: e.summary ?? "Untitled",
        // Convert to local time strings — CoS reasons in human time, not UTC
        start: toLocalTimeStr(e.start.dateTime ?? e.start.date ?? "", timezone),
        end: e.end?.dateTime
          ? toLocalTimeStr(e.end.dateTime, timezone)
          : e.end?.date ?? null,
        is_all_day: !e.start.dateTime,
        is_recurring: !!e.recurringEventId,
      }));
  } catch (e) {
    console.error("Calendar API error (non-fatal):", e instanceof Error ? e.message : String(e));
    // Continue without nearby events — CoS will see empty list and default to notify_only
  }

  // ── 3d. Chief of Staff Agent ─────────────────────────────────────────────
  const signal = {
    signal_type: "new_event" as const,
    user_timezone: timezone,
    incoming_event: {
      title: event.title,
      date_start: toLocalTimeStr(event.date_start, timezone),
      date_end: event.date_end ? toLocalTimeStr(event.date_end, timezone) : null,
      source: rawEvent.source as string,
      confidence: event.confidence,
      location: event.location,
    },
    nearby_calendar_events: nearbyCalEvents,
    context: `New event "${event.title}" detected with confidence ${event.confidence}. ${nearbyCalEvents.length} calendar event(s) found in the surrounding time window.`,
  };

  const cosResult = await runChiefOfStaffAgent(signal);

  // ── 3e. Apply CoS decision to parsed_event status ───────────────────────
  // Any recommendation other than notify_only means the user needs more than a simple add prompt.
  const needsConflictUI = cosResult.has_conflict ||
    cosResult.recommendation === "suggest_reschedule" ||
    cosResult.recommendation === "needs_attention";

  if (cosResult.has_conflict && cosResult.conflicting_event_title) {
    // Named conflict — insert into conflicts table for detail view
    const matchedCal = rawCalEvents.find(
      (e) => (e.summary ?? "").toLowerCase() === cosResult.conflicting_event_title!.toLowerCase(),
    ) ?? rawCalEvents.find(
      (e) => (e.summary ?? "").toLowerCase().includes(cosResult.conflicting_event_title!.toLowerCase()) ||
             cosResult.conflicting_event_title!.toLowerCase().includes((e.summary ?? "").toLowerCase()),
    );

    await supabase.from("conflicts").insert({
      user_id: userId,
      parsed_event_id: parsedEvent.id,
      conflicting_calendar_event_id: matchedCal?.id ?? null,
      conflicting_event_title: cosResult.conflicting_event_title,
      conflicting_event_start: matchedCal?.start.dateTime ?? matchedCal?.start.date ?? null,
      conflicting_event_end: matchedCal?.end?.dateTime ?? matchedCal?.end?.date ?? null,
    });
  }

  // ── 3e-bis. Auto-add if trust mode is on and no issue ───────────────────
  const shouldAutoAdd =
    rawEvent.profiles?.trust_mode === true &&
    !cosResult.is_duplicate &&
    !cosResult.has_conflict &&
    cosResult.recommendation === "notify_only";

  if (shouldAutoAdd) {
    try {
      const accessToken = await getValidAccessToken(supabase, userId);
      const calEventId = await addEventToCalendar(accessToken, calendarId, {
        summary: event.title,
        start: event.date_start,
        end: event.date_end,
        location: event.location,
        description: event.description,
      });
      await supabase
        .from("parsed_events")
        .update({ status: "added", calendar_event_id: calEventId })
        .eq("id", parsedEvent.id);
    } catch (e) {
      console.error("Auto-add failed (non-fatal, leaving as pending_review):", e instanceof Error ? e.message : String(e));
    }
  } else if (cosResult.is_duplicate) {
    await supabase
      .from("parsed_events")
      .update({ status: "duplicate" })
      .eq("id", parsedEvent.id);
  } else if (needsConflictUI) {
    await supabase
      .from("parsed_events")
      .update({ status: "conflict" })
      .eq("id", parsedEvent.id);
  }

  // ── 3f. Log decision (always before notifying) ───────────────────────────
  const signalType = cosResult.is_duplicate ? "duplicate"
    : cosResult.has_conflict ? "calendar_conflict"
    : cosResult.recommendation === "needs_attention" ? "needs_attention"
    : "new_event";
  const { error: cosInsertErr } = await supabase.from("cos_decisions").insert({
    user_id: userId,
    signal_type: signalType,
    source_entity_type: "parsed_event",
    source_entity_id: parsedEvent.id,
    recommendation: cosResult.recommendation,
    reasoning: cosResult.reasoning,
    notification_message: cosResult.notification_message,
    ...(shouldAutoAdd ? { user_action: "auto_added", user_acted_at: new Date().toISOString() } : {}),
  });
  if (cosInsertErr) throw new Error(`cos_decisions insert failed: ${cosInsertErr.message}`);

  // ── 3g. Send push notification ───────────────────────────────────────────
  // TODO: APNs integration (Phase 4)
  // await sendAPNs(userId, cosResult.notification_message);
  console.log(`[CoS] ${signalType} → ${cosResult.recommendation}: ${cosResult.notification_message}`);
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

// Returns the UTC offset for a timezone on a given date, e.g. "UTC-04:00".
// Uses Intl to compute the correct DST-aware offset rather than a fixed value.
function getUtcOffsetStr(timezone: string, date: Date = new Date()): string {
  try {
    // Extract offset from a formatted date string like "GMT-4" or "GMT+5:30"
    const formatted = new Intl.DateTimeFormat("en-US", {
      timeZone: timezone,
      timeZoneName: "shortOffset",
    }).formatToParts(date).find((p) => p.type === "timeZoneName")?.value ?? "";
    // formatted is like "GMT-4" or "GMT+5:30" — reformat to UTC±HH:MM
    const match = formatted.match(/GMT([+-])(\d{1,2})(?::(\d{2}))?/);
    if (!match) return "UTC+00:00";
    const sign = match[1];
    const hours = String(parseInt(match[2])).padStart(2, "0");
    const mins = String(parseInt(match[3] ?? "0")).padStart(2, "0");
    return `UTC${sign}${hours}:${mins}`;
  } catch {
    return "UTC+00:00";
  }
}

function toLocalTimeStr(utcIso: string, timezone: string): string {
  if (!utcIso) return "";
  try {
    return new Date(utcIso).toLocaleString("en-US", {
      timeZone: timezone,
      weekday: "short",
      month: "short",
      day: "numeric",
      hour: "numeric",
      minute: "2-digit",
      hour12: true,
    });
  } catch {
    return utcIso;
  }
}

function computeFingerprint(
  title: string,
  dateStart: string,
  organizerEmail: string | null,
): string {
  const normalized = [
    title.toLowerCase().replace(/[^a-z0-9]/g, ""),
    dateStart.split("T")[0],
    organizerEmail?.toLowerCase() ?? "",
  ].join("|");
  return createHash("sha256").update(normalized).digest("hex").slice(0, 16);
}


async function markRawError(rawEventId: string, message: string) {
  await supabase
    .from("raw_events")
    .update({ status: "error", error_message: message, parse_attempts: supabase.rpc("parse_attempts_increment") })
    .eq("id", rawEventId);
}

function ok(data: unknown): Response {
  return new Response(JSON.stringify(data), {
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function error(message: string, status: number): Response {
  return new Response(JSON.stringify({ error: message }), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
