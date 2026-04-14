-- Enable Supabase Realtime for the tables the iOS app subscribes to.
--
-- REPLICA IDENTITY FULL: broadcasts full row data on every change (not just the PK).
-- Without this, onPostgresChange gets the row ID but no column values.
--
-- Run this once via Supabase Dashboard → SQL Editor if not already applied.

ALTER TABLE raw_events     REPLICA IDENTITY FULL;
ALTER TABLE parsed_events  REPLICA IDENTITY FULL;
ALTER TABLE cos_decisions  REPLICA IDENTITY FULL;

-- Add tables to the supabase_realtime publication.
-- If already added via Dashboard, these are safe to run again (ADD is idempotent in PG 16+,
-- but wrap in a DO block for safety on older versions).
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'raw_events'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE raw_events;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'parsed_events'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE parsed_events;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'cos_decisions'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE cos_decisions;
  END IF;
END $$;
