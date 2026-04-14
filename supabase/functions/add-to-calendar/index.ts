// add-to-calendar — called by iOS on explicit user tap
// JWT-authenticated. user_id extracted from JWT claims only.

import { createClient } from "npm:@supabase/supabase-js@2";
import { corsHeaders, handleCors } from "../_shared/cors.ts";
import { getValidAccessToken, addEventToCalendar } from "../_shared/google-calendar.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    // ── Auth: extract user_id from JWT — never from request body ────────
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) {
      return error("Missing authorization", 401);
    }

    const { data: { user }, error: authErr } = await createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
    ).auth.getUser(authHeader.replace("Bearer ", ""));

    if (authErr || !user) return error("Invalid token", 401);
    const userId = user.id;

    // ── Request body ─────────────────────────────────────────────────────
    const { parsed_event_id } = await req.json();
    if (!parsed_event_id) return error("parsed_event_id required", 400);

    // ── Fetch parsed event — scoped to this user ─────────────────────────
    const { data: parsedEvent, error: fetchErr } = await supabase
      .from("parsed_events")
      .select("*")
      .eq("id", parsed_event_id)
      .eq("user_id", userId)          // RLS second layer
      .is("deleted_at", null)
      .single();

    if (fetchErr || !parsedEvent) return error("Event not found", 404);
    if (parsedEvent.status === "added") return error("Already added", 409);

    // ── Fetch user profile for calendar ID ───────────────────────────────
    const { data: profile } = await supabase
      .from("profiles")
      .select("google_calendar_id")
      .eq("id", userId)
      .single();

    const calendarId = profile?.google_calendar_id ?? "primary";

    // ── Get valid access token (refreshes if needed) ─────────────────────
    const accessToken = await getValidAccessToken(supabase, userId);

    // ── Add to Google Calendar ───────────────────────────────────────────
    const calendarEventId = await addEventToCalendar(accessToken, calendarId, {
      summary: parsedEvent.title,
      start: parsedEvent.date_start,
      end: parsedEvent.date_end,
      location: parsedEvent.location,
      description: parsedEvent.description,
    });

    // ── Update parsed_event status and store calendar_event_id ───────────
    await supabase
      .from("parsed_events")
      .update({ status: "added", calendar_event_id: calendarEventId })
      .eq("id", parsed_event_id);

    // ── Record user action in cos_decisions ──────────────────────────────
    await supabase
      .from("cos_decisions")
      .update({ user_action: "added", user_acted_at: new Date().toISOString() })
      .eq("source_entity_id", parsed_event_id)
      .eq("user_id", userId)
      .is("user_action", null);

    return new Response(
      JSON.stringify({ success: true, calendar_event_id: calendarEventId }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (e) {
    console.error("add-to-calendar error:", e);
    return error(e.message, 500);
  }
});

function error(message: string, status: number): Response {
  return new Response(JSON.stringify({ error: message }), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
