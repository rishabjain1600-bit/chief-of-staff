#!/usr/bin/env bash
# test-pipeline.sh — traces a single event end-to-end through the CoS pipeline
#
# Usage: ./scripts/test-pipeline.sh
# 1. Run this script
# 2. Send the test email from Gmail
# 3. Watch the pipeline run in real time
# 4. Confirm the CoS decision was correct

set -euo pipefail

# ── Credentials ───────────────────────────────────────────────────────────────

# Set these to your own Supabase project values.
# Find them in Supabase dashboard → Project Settings → API.
SUPABASE_URL="YOUR_SUPABASE_URL"
SERVICE_ROLE_KEY="YOUR_SERVICE_ROLE_KEY"
TIMEOUT_SECS=120
POLL_INTERVAL=2

# ── Helpers ───────────────────────────────────────────────────────────────────

api() {
  local path="$1"
  curl -sf \
    -H "apikey: $SERVICE_ROLE_KEY" \
    -H "Authorization: Bearer $SERVICE_ROLE_KEY" \
    -H "Accept: application/json" \
    "${SUPABASE_URL}/rest/v1/${path}"
}

bold()    { printf "\033[1m%s\033[0m" "$*"; }
green()   { printf "\033[32m%s\033[0m" "$*"; }
yellow()  { printf "\033[33m%s\033[0m" "$*"; }
red()     { printf "\033[31m%s\033[0m" "$*"; }
cyan()    { printf "\033[36m%s\033[0m" "$*"; }
dim()     { printf "\033[2m%s\033[0m" "$*"; }
nl()      { echo ""; }

divider() { dim "────────────────────────────────────────────"; nl; }

# ── Main ──────────────────────────────────────────────────────────────────────

clear
bold "CoS Pipeline Tracer"; nl
dim "project: ${SUPABASE_URL}"; nl
nl

# Look back 3 minutes so events that already arrived are caught
START_TS=$(date -u -v-3M +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u --date="3 minutes ago" +"%Y-%m-%dT%H:%M:%SZ")
dim "Scanning for raw_events since $START_TS (last 3 min)"; nl
nl

echo "$(bold "→") Send your test email now (or it may already be in flight)..."; nl

# ── Stage 1: Wait for raw_event ───────────────────────────────────────────────

RAW_EVENT=""
ELAPSED=0

while [ -z "$RAW_EVENT" ] || [ "$RAW_EVENT" = "[]" ] || [ "$RAW_EVENT" = "null" ]; do
  sleep $POLL_INTERVAL
  ELAPSED=$((ELAPSED + POLL_INTERVAL))

  if [ $ELAPSED -ge $TIMEOUT_SECS ]; then
    red "Timed out after ${TIMEOUT_SECS}s. No new raw_event received."; nl
    exit 1
  fi

  RAW_EVENT=$(api "raw_events?created_at=gte.${START_TS}&order=created_at.desc&limit=1&select=id,status,source,metadata,created_at" 2>/dev/null || echo "[]")

  # Strip to first element if array
  COUNT=$(echo "$RAW_EVENT" | jq 'length' 2>/dev/null || echo "0")
  if [ "$COUNT" = "0" ]; then
    RAW_EVENT=""
    printf "\r$(dim "  waiting... ${ELAPSED}s")"
    continue
  fi

  RAW_EVENT=$(echo "$RAW_EVENT" | jq '.[0]')
done

nl; nl
divider
bold "STAGE 1 — INGEST"; nl
divider

RAW_ID=$(echo "$RAW_EVENT" | jq -r '.id')
RAW_STATUS=$(echo "$RAW_EVENT" | jq -r '.status')
SUBJECT=$(echo "$RAW_EVENT" | jq -r '.metadata.subject // "—"')
FROM=$(echo "$RAW_EVENT" | jq -r '.metadata.from // "—"')
FILTER_REASON=$(echo "$RAW_EVENT" | jq -r '.metadata.filter_reason // "passed"')
CREATED_AT=$(echo "$RAW_EVENT" | jq -r '.created_at')

green "✓ raw_event received"; nl
dim "  id:      "; echo "$RAW_ID"
dim "  subject: "; echo "$SUBJECT"
dim "  from:    "; echo "$FROM"
dim "  status:  "; echo "$RAW_STATUS"
dim "  filter:  "; echo "$FILTER_REASON"
nl

# Early exit for filtered emails
if [ "$RAW_STATUS" = "filtered" ]; then
  yellow "⚠ Email was pre-filtered by ingest-event (did not reach Calendar Agent)"; nl
  dim "  reason: $FILTER_REASON"; nl
  nl
  bold "Result: FILTERED — not a candidate event"; nl
  exit 0
fi

# ── Stage 2: Wait for process-event to finish ─────────────────────────────────

echo "$(dim "Waiting for process-event...")"; nl

ELAPSED=0
FINAL_STATUS=""
TERMINAL_STATUSES=("parsed" "no_event" "error")

while true; do
  sleep $POLL_INTERVAL
  ELAPSED=$((ELAPSED + POLL_INTERVAL))

  if [ $ELAPSED -ge $TIMEOUT_SECS ]; then
    red "Timed out waiting for process-event to complete."; nl
    exit 1
  fi

  CURRENT=$(api "raw_events?id=eq.${RAW_ID}&select=status,error_message" 2>/dev/null || echo "[]")
  CURRENT_STATUS=$(echo "$CURRENT" | jq -r '.[0].status // "unknown"')

  printf "\r$(dim "  status: $CURRENT_STATUS — ${ELAPSED}s")"

  for terminal in "${TERMINAL_STATUSES[@]}"; do
    if [ "$CURRENT_STATUS" = "$terminal" ]; then
      FINAL_STATUS="$CURRENT_STATUS"
      ERROR_MSG=$(echo "$CURRENT" | jq -r '.[0].error_message // ""')
      break 2
    fi
  done
done

nl; nl
divider
bold "STAGE 2 — CALENDAR AGENT (process-event)"; nl
divider

case "$FINAL_STATUS" in
  no_event)
    yellow "⚠ Calendar Agent found no event in this email"; nl
    dim "  raw_event status: no_event"; nl
    nl
    bold "Result: NO EVENT — email processed but nothing to surface"; nl
    exit 0
    ;;
  error)
    red "✗ process-event failed"; nl
    dim "  error: $ERROR_MSG"; nl
    exit 1
    ;;
  parsed)
    green "✓ Calendar Agent parsed an event"; nl
    ;;
esac

# ── Stage 3: Fetch parsed_event ───────────────────────────────────────────────

PARSED_EVENTS=$(api "parsed_events?raw_event_id=eq.${RAW_ID}&select=id,title,date_start,date_end,location,confidence,status,prompt_version&order=created_at.desc" 2>/dev/null || echo "[]")
PARSED_COUNT=$(echo "$PARSED_EVENTS" | jq 'length')

nl
divider
bold "STAGE 3 — PARSED EVENT(S)"; nl
divider

if [ "$PARSED_COUNT" = "0" ]; then
  red "✗ No parsed_events found (raw_event status=parsed but no rows)"; nl
  exit 1
fi

echo "$(green "✓") $PARSED_COUNT event(s) extracted"; nl
nl

# Store parsed event IDs for CoS lookup
PARSED_IDS=()

for i in $(seq 0 $((PARSED_COUNT - 1))); do
  EVENT=$(echo "$PARSED_EVENTS" | jq ".[$i]")
  P_ID=$(echo "$EVENT" | jq -r '.id')
  P_TITLE=$(echo "$EVENT" | jq -r '.title')
  P_START=$(echo "$EVENT" | jq -r '.date_start')
  P_END=$(echo "$EVENT" | jq -r '.date_end // "—"')
  P_LOCATION=$(echo "$EVENT" | jq -r '.location // "—"')
  P_CONFIDENCE=$(echo "$EVENT" | jq -r '.confidence')
  P_STATUS=$(echo "$EVENT" | jq -r '.status')
  P_PROMPT=$(echo "$EVENT" | jq -r '.prompt_version // "—"')

  PARSED_IDS+=("$P_ID")

  bold "  Event $((i+1)): $P_TITLE"; nl
  dim "  id:         "; echo "$P_ID"
  dim "  start:      "; echo "$P_START"
  dim "  end:        "; echo "$P_END"
  dim "  location:   "; echo "$P_LOCATION"
  dim "  confidence: "

  # Color-code confidence
  CONF_INT=$(echo "$P_CONFIDENCE * 100" | bc 2>/dev/null | cut -d. -f1 || echo "0")
  if [ "${CONF_INT:-0}" -ge 85 ] 2>/dev/null; then
    green "${P_CONFIDENCE}"; nl
  elif [ "${CONF_INT:-0}" -ge 60 ] 2>/dev/null; then
    yellow "${P_CONFIDENCE}"; nl
  else
    red "${P_CONFIDENCE}"; nl
  fi

  dim "  status:     "; echo "$P_STATUS"
  dim "  prompt_ver: "; echo "$P_PROMPT"
  nl
done

# ── Stage 4: Fetch CoS decisions ──────────────────────────────────────────────

nl
divider
bold "STAGE 4 — CHIEF OF STAFF DECISION"; nl
divider

for P_ID in "${PARSED_IDS[@]}"; do
  # Retry for up to 20s — cos_decision is written after parsed_event insert
  COS="[]"; COS_COUNT=0; COS_WAIT=0
  while [ "$COS_COUNT" = "0" ] && [ $COS_WAIT -lt 20 ]; do
    sleep 2; COS_WAIT=$((COS_WAIT + 2))
    COS=$(api "cos_decisions?source_entity_id=eq.${P_ID}&order=created_at.desc&limit=1&select=signal_type,recommendation,has_conflict,conflicting_event_title,reasoning,notification_message,should_notify" 2>/dev/null || echo "[]")
    COS_COUNT=$(echo "$COS" | jq 'length')
    [ "$COS_COUNT" = "0" ] && printf "\r$(dim "  waiting for cos_decision... ${COS_WAIT}s")"
  done

  if [ "$COS_COUNT" = "0" ]; then
    yellow "⚠ No cos_decision found for parsed_event $P_ID after 20s"; nl
    continue
  fi

  COS_ROW=$(echo "$COS" | jq '.[0]')
  SIGNAL=$(echo "$COS_ROW" | jq -r '.signal_type')
  REC=$(echo "$COS_ROW" | jq -r '.recommendation')
  HAS_CONFLICT=$(echo "$COS_ROW" | jq -r '.has_conflict')
  CONFLICT_TITLE=$(echo "$COS_ROW" | jq -r '.conflicting_event_title // "none"')
  REASONING=$(echo "$COS_ROW" | jq -r '.reasoning')
  NOTIF_MSG=$(echo "$COS_ROW" | jq -r '.notification_message')
  SHOULD_NOTIFY=$(echo "$COS_ROW" | jq -r '.should_notify')

  dim "  signal_type:  "; echo "$SIGNAL"

  # Color-code recommendation
  dim "  recommendation: "
  case "$REC" in
    suggest_reschedule) yellow "$REC"; nl ;;
    needs_attention)    yellow "$REC"; nl ;;
    notify_only)        green  "$REC"; nl ;;
    silent_log)         dim    "$REC"; nl ;;
    *)                  echo   "$REC"; nl ;;
  esac

  dim "  has_conflict: "
  if [ "$HAS_CONFLICT" = "true" ]; then
    red "true — $CONFLICT_TITLE"; nl
  else
    green "false"; nl
  fi

  dim "  should_notify: "; echo "$SHOULD_NOTIFY"
  nl
  bold "  Reasoning:"; nl
  echo "$REASONING" | fold -s -w 72 | sed 's/^/  /'; nl
  nl
  bold "  Notification message:"; nl
  cyan "  \"$NOTIF_MSG\""; nl
done

# ── Final summary ─────────────────────────────────────────────────────────────

nl
divider
bold "PIPELINE COMPLETE"; nl
divider
dim "raw_event:    "; echo "$RAW_ID"
dim "subject:      "; echo "$SUBJECT"
dim "events found: "; echo "$PARSED_COUNT"
nl
bold "Does the CoS decision look correct? (y/n) "; read -r CONFIRM
nl

if [ "$CONFIRM" = "y" ] || [ "$CONFIRM" = "Y" ]; then
  green "✓ Decision confirmed. Test passed."; nl
else
  red "✗ Decision flagged for review."; nl
  bold "What was wrong? "; read -r FEEDBACK
  nl
  dim "Feedback: $FEEDBACK"; nl
  dim "(Note: adjust the CoS prompt in supabase/functions/_shared/claude.ts)"; nl
fi

nl
