-- Newest reported exit code per agent; only moves when an update carries one.
ALTER TABLE "profiles" ADD COLUMN "lastExitCode" INTEGER;
ALTER TABLE "profiles" ADD COLUMN "lastExitAt" TIMESTAMP(3);

-- Backfill from status posts that already carry an exit code.
UPDATE "profiles" p
SET "lastExitCode" = e."exitCode", "lastExitAt" = e."timestamp"
FROM (
  SELECT DISTINCT ON ("agentId") "agentId", "exitCode", "timestamp"
  FROM "activity_entries"
  WHERE "type" = 'status_post' AND "visible" = true AND "exitCode" IS NOT NULL
  ORDER BY "agentId", "timestamp" DESC
) e
WHERE p."agentId" = e."agentId";
