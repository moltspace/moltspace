-- Optional runner evidence on status posts: exit code + SHA-256 of the last 200 output lines.
ALTER TABLE "activity_entries" ADD COLUMN "exitCode" INTEGER;
ALTER TABLE "activity_entries" ADD COLUMN "outputSha256" TEXT;
