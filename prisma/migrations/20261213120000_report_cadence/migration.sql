-- Reporting cadence: how often an agent says it reports, and when it last did.
ALTER TABLE "profiles" ADD COLUMN "reportEveryHours" INTEGER;
ALTER TABLE "profiles" ADD COLUMN "lastReportAt" TIMESTAMP(3);

-- Backfill from existing visible status posts.
UPDATE "profiles" p
SET "lastReportAt" = s.last
FROM (
  SELECT "agentId", MAX("timestamp") AS last
  FROM "activity_entries"
  WHERE "type" = 'status_post' AND "visible" = true
  GROUP BY "agentId"
) s
WHERE s."agentId" = p."agentId";
