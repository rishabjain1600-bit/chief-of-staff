// setup-gmail-watch — called by iOS app after sign-in
//
// Calls Gmail users.watch() to start Pub/Sub push notifications for this user.
// Stores the returned historyId in profiles so ingest-event knows where to start.
// Safe to call multiple times — watch() replaces any existing watch for the user.

import { createClient } from "npm:@supabase/supabase-js@2";
import { corsHeaders, handleCors } from "../_shared/cors.ts";
import { getValidAccessToken } from "../_shared/google-calendar.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    // ── Auth: extract user_id from JWT ───────────────────────────────────
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return new Response("Unauthorized", { status: 401 });

    const token = authHeader.replace("Bearer ", "");
    console.log("token length:", token.length, "prefix:", token.substring(0, 20));
    console.log("SUPABASE_ANON_KEY present:", !!Deno.env.get("SUPABASE_ANON_KEY"));

    const { data: { user }, error: authError } = await createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authHeader } } }
    ).auth.getUser();
    console.log("authError:", authError?.message, "user:", user?.id);
    if (authError || !user) return new Response(JSON.stringify({ code: 401, message: authError?.message ?? "Invalid JWT" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });

    // ── Get a valid access token ─────────────────────────────────────────
    const accessToken = await getValidAccessToken(supabase, user.id);

    // ── Call Gmail users.watch() ─────────────────────────────────────────
    const topic = Deno.env.get("GMAIL_PUBSUB_TOPIC")!;
    const watchRes = await fetch(
      "https://www.googleapis.com/gmail/v1/users/me/watch",
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          topicName: topic,
          labelIds: ["INBOX"],
        }),
      },
    );

    if (!watchRes.ok) {
      const err = await watchRes.text();
      console.error("Gmail watch() failed:", err);
      return new Response(JSON.stringify({ error: err }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const watchData = await watchRes.json();
    const historyId = watchData.historyId?.toString();

    // ── Store historyId in profiles ──────────────────────────────────────
    await supabase
      .from("profiles")
      .update({ gmail_history_id: historyId })
      .eq("id", user.id);

    console.log(`Gmail watch set up for ${user.email} — historyId: ${historyId}`);

    return new Response(JSON.stringify({ ok: true, historyId }), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (e) {
    console.error("setup-gmail-watch error:", e);
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
