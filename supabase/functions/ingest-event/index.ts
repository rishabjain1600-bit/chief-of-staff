// ingest-event — Gmail Push API (Pub/Sub) webhook receiver
//
// Google Pub/Sub POSTs here on every new Gmail message.
// Validates the push token, checks for duplicate message IDs,
// inserts a raw_events row, then kicks off process-event.

import { createClient } from "npm:@supabase/supabase-js@2";
import { corsHeaders, handleCors } from "../_shared/cors.ts";
import { getValidAccessToken } from "../_shared/google-calendar.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

// Pre-filter: skip obvious non-events before sending to Claude
const SUBJECT_PASS = /confirmation|appointment|reminder|reservation|booking|flight|hotel|boarding|invite|dinner|lunch|brunch|party|event|meeting|interview|visit|itinerary|check-in|checkin|pickup|call|webinar/i;
const SUBJECT_BLOCK = /newsletter|unsubscribe|digest|weekly|promo|receipt|order/i;
const KNOWN_SENDERS = ["@eventbrite.com", "@resy.com", "@opentable.com", "@ticketmaster.com", "@stubhub.com"];

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    // ── Validate Pub/Sub push token ──────────────────────────────────────
    const url = new URL(req.url);
    const token = url.searchParams.get("token");
    if (token !== Deno.env.get("PUBSUB_PUSH_TOKEN")) {
      return new Response("Unauthorized", { status: 401 });
    }

    // ── Decode Pub/Sub message ───────────────────────────────────────────
    const body = await req.json();
    const encoded = body?.message?.data;
    if (!encoded) return new Response("ok", { status: 200 }); // Pub/Sub ack

    const decoded = JSON.parse(atob(encoded));
    const { emailAddress, historyId } = decoded;

    if (!emailAddress || !historyId) return new Response("ok", { status: 200 });

    // ── Look up user by email ────────────────────────────────────────────
    const { data: profile } = await supabase
      .from("profiles")
      .select("id, gmail_history_id")
      .eq("email", emailAddress)
      .single();

    if (!profile) {
      console.log(`No profile for ${emailAddress} — skipping`);
      return new Response("ok", { status: 200 });
    }

    // ── Fetch new message IDs from Gmail history ─────────────────────────
    // startHistoryId = what we last processed; Pub/Sub historyId = new current state
    const startHistoryId = profile.gmail_history_id ?? historyId;
    console.log(`history.list startHistoryId=${startHistoryId} newHistoryId=${historyId}`);
    const messages = await fetchNewMessages(profile, startHistoryId);

    for (const message of messages) {
      await ingestMessage(profile.id, message);
    }

    // ── Advance stored historyId to Pub/Sub value ─────────────────────────
    await supabase
      .from("profiles")
      .update({ gmail_history_id: historyId })
      .eq("id", profile.id);

    return new Response("ok", { status: 200 });
  } catch (e) {
    console.error("ingest-event error:", e);
    // Always return 200 to Pub/Sub — non-200 triggers exponential backoff retries
    return new Response("ok", { status: 200 });
  }
});

// ─── Fetch new messages from Gmail history ──────────────────────────────────

async function fetchNewMessages(
  profile: { id: string },
  historyId: string,
): Promise<Array<{ id: string; subject: string; from: string; body: string; hasIcs: boolean }>> {
  const accessToken = await getValidAccessToken(supabase, profile.id);

  const historyRes = await fetch(
    `https://www.googleapis.com/gmail/v1/users/me/history?startHistoryId=${historyId}&historyTypes=messageAdded`,
    { headers: { Authorization: `Bearer ${accessToken}` } },
  );

  if (!historyRes.ok) return [];

  const historyData = await historyRes.json();
  const addedMessages = historyData.history?.flatMap((h: Record<string, unknown[]>) => h.messagesAdded ?? []) ?? [];

  const results = [];
  for (const entry of addedMessages) {
    const message = (entry as { message: { id: string; labelIds?: string[] } }).message;
    const msgId = message.id;

    // Skip drafts — Gmail fires messageAdded on every draft auto-save
    if (message.labelIds?.includes("DRAFT")) continue;

    // Dedup: skip if already ingested
    const { data: existing } = await supabase
      .from("raw_events")
      .select("id")
      .eq("user_id", profile.id)
      .filter("metadata->>'gmail_message_id'", "eq", msgId)
      .limit(1);

    if (existing && existing.length > 0) continue;

    const msg = await fetchMessageDetail(accessToken, msgId, profile.id);
    if (msg) results.push(msg);
  }

  return results;
}

async function fetchMessageDetail(
  accessToken: string,
  messageId: string,
  userId: string,
): Promise<{ id: string; subject: string; from: string; body: string; hasIcs: boolean } | null> {
  const res = await fetch(
    `https://www.googleapis.com/gmail/v1/users/me/messages/${messageId}?format=full`,
    { headers: { Authorization: `Bearer ${accessToken}` } },
  );

  if (!res.ok) return null;

  const msg = await res.json();
  const headers = msg.payload?.headers ?? [];
  const subject = headers.find((h: { name: string }) => h.name === "Subject")?.value ?? "";
  const from = headers.find((h: { name: string }) => h.name === "From")?.value ?? "";

  // Extract body first — needed for both body-length check and content
  const body = extractBody(msg.payload);
  const hasBody = body.trim().length > 20;

  const fromKnown = KNOWN_SENDERS.some((s) => from.includes(s));
  const hasIcs = JSON.stringify(msg.payload).includes("text/calendar");
  const passesSubject = SUBJECT_PASS.test(subject);
  const blockedBySubject = SUBJECT_BLOCK.test(subject);

  // Require body content for non-ICS emails — subject alone isn't enough to parse an event
  const blocked = !hasIcs && (!hasBody || (!fromKnown && (blockedBySubject || !passesSubject)));

  const filterReason = hasIcs ? "has_ics"
    : !hasBody ? "empty_body"
    : fromKnown ? "known_sender"
    : passesSubject ? "subject_match"
    : blockedBySubject ? "subject_blocked"
    : "no_match";

  console.log(JSON.stringify({ filter: blocked ? "blocked" : "passed", reason: filterReason, subject, from }));

  if (blocked) {
    // Log to DB so user can review filter decisions in the app
    try {
      await supabase.from("raw_events").insert({
        user_id: userId,
        source: "gmail",
        raw_content: `Subject: ${subject}\nFrom: ${from}`,
        status: "filtered",
        metadata: { gmail_message_id: messageId, subject, from, filter_reason: filterReason },
      });
    } catch (_) {} // ignore duplicate / schema errors
    return null;
  }

  return { id: messageId, subject, from, body, hasIcs };
}

// ─── Insert raw_event and kick off process-event ─────────────────────────────

async function ingestMessage(
  userId: string,
  message: { id: string; subject: string; from: string; body: string; hasIcs: boolean },
) {
  const rawContent = `Subject: ${message.subject}\nFrom: ${message.from}\n\n${message.body}`;

  const { data: rawEvent, error } = await supabase
    .from("raw_events")
    .insert({
      user_id: userId,
      source: "gmail",
      raw_content: rawContent,
      metadata: {
        gmail_message_id: message.id,
        subject: message.subject,
        from: message.from,
        has_ics: message.hasIcs,
      },
    })
    .select()
    .single();

  if (!rawEvent) {
    // code 23505 = unique_violation — duplicate message, skip silently
    if (error?.code === "23505") {
      console.log(`Duplicate gmail_message_id ${message.id} — skipped`);
    } else if (error) {
      console.error("Failed to insert raw_event:", error?.message);
    }
    return;
  }

  // Kick off the pipeline (fire-and-forget — Pub/Sub already got its 200)
  const processUrl = `${Deno.env.get("SUPABASE_URL")}/functions/v1/process-event`;
  fetch(processUrl, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")}`,
    },
    body: JSON.stringify({ raw_event_id: rawEvent.id }),
  }).catch((e) => console.error("process-event dispatch failed:", e.message));
}

// ─── Extract plain text from Gmail message payload ───────────────────────────

function extractBody(payload: Record<string, unknown>): string {
  if (!payload) return "";

  const mimeType = payload.mimeType as string;
  const body = payload.body as { data?: string };

  if (mimeType === "text/plain" && body?.data) {
    return atob(body.data.replace(/-/g, "+").replace(/_/g, "/"));
  }

  const parts = (payload.parts ?? []) as Array<Record<string, unknown>>;
  for (const part of parts) {
    const text = extractBody(part);
    if (text) return text;
  }

  return "";
}
