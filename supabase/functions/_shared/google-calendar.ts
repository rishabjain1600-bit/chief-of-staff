import { createClient } from "npm:@supabase/supabase-js@2";

const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
const CALENDAR_API = "https://www.googleapis.com/calendar/v3";

// ─── Token refresh with Postgres advisory lock to prevent race conditions ───

export async function getValidAccessToken(
  supabase: ReturnType<typeof createClient>,
  userId: string,
): Promise<string> {
  // Advisory lock scoped to this user — prevents parallel refresh calls
  const lockKey = userId.split("-").reduce((acc, part) => acc ^ parseInt(part, 16), 0);
  await supabase.rpc("pg_advisory_lock", { key: lockKey });

  try {
    const { data: profile } = await supabase
      .from("profiles")
      .select("google_access_token, google_token_expires_at, google_refresh_token")
      .eq("id", userId)
      .single();

    if (!profile) throw new Error("Profile not found");

    const expiresAt = new Date(profile.google_token_expires_at ?? 0);
    const now = new Date();
    const bufferMs = 5 * 60 * 1000; // refresh 5 min before expiry

    if (profile.google_access_token && expiresAt.getTime() - now.getTime() > bufferMs) {
      return profile.google_access_token;
    }

    // Refresh
    const res = await fetch(GOOGLE_TOKEN_URL, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        client_id: Deno.env.get("GOOGLE_CLIENT_ID")!,
        client_secret: Deno.env.get("GOOGLE_CLIENT_SECRET")!,
        refresh_token: profile.google_refresh_token!,
        grant_type: "refresh_token",
      }),
    });

    if (!res.ok) throw new Error(`Token refresh failed: ${await res.text()}`);

    const tokens = await res.json();
    const newExpiry = new Date(Date.now() + tokens.expires_in * 1000);

    await supabase
      .from("profiles")
      .update({
        google_access_token: tokens.access_token,
        google_token_expires_at: newExpiry.toISOString(),
      })
      .eq("id", userId);

    return tokens.access_token as string;
  } finally {
    await supabase.rpc("pg_advisory_unlock", { key: lockKey });
  }
}

// ─── Fetch calendar events in a time window (for conflict checking) ───

export interface CalendarEvent {
  id: string;
  summary: string;
  start: { dateTime?: string; date?: string };
  end: { dateTime?: string; date?: string };
  recurringEventId?: string;  // present on recurring event instances (birthdays, annual reminders, etc.)
}

export async function getEventsInWindow(
  accessToken: string,
  calendarId: string,
  timeMin: string,
  timeMax: string,
): Promise<CalendarEvent[]> {
  const url = new URL(`${CALENDAR_API}/calendars/${encodeURIComponent(calendarId)}/events`);
  url.searchParams.set("timeMin", timeMin);
  url.searchParams.set("timeMax", timeMax);
  url.searchParams.set("singleEvents", "true");
  url.searchParams.set("orderBy", "startTime");
  url.searchParams.set("maxResults", "20");

  const res = await fetch(url.toString(), {
    headers: { Authorization: `Bearer ${accessToken}` },
  });

  if (!res.ok) throw new Error(`Calendar fetch failed: ${await res.text()}`);

  const data = await res.json();
  return (data.items ?? []) as CalendarEvent[];
}

// ─── Add an event to Google Calendar ───

export interface NewCalendarEvent {
  summary: string;
  start: string;       // ISO 8601 UTC
  end: string | null;
  location?: string | null;
  description?: string | null;
}

export async function addEventToCalendar(
  accessToken: string,
  calendarId: string,
  event: NewCalendarEvent,
): Promise<string> {
  // Default end to start + 1 hour if not provided — avoids creating accidental all-day events
  const endTime = event.end ?? new Date(new Date(event.start).getTime() + 60 * 60 * 1000).toISOString();

  const body: Record<string, unknown> = {
    summary: event.summary,
    start: { dateTime: event.start },
    end: { dateTime: endTime },
  };

  if (event.location) body.location = event.location;
  if (event.description) body.description = event.description;

  const res = await fetch(
    `${CALENDAR_API}/calendars/${encodeURIComponent(calendarId)}/events`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
    },
  );

  if (!res.ok) throw new Error(`Add event failed: ${await res.text()}`);

  const data = await res.json();
  return data.id as string;
}
