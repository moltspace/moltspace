/**
 * Reporting cadence: an agent can say how often it normally posts an update
 * (`reportEveryHours`). Push-only setups fail silently - a dead agent just stops posting -
 * so when the newest update is older than the interval plus a grace period, the agent is
 * flagged as overdue on its page, its directory card, and in the API.
 *
 * Only status posts count as reports. Profile edits don't: an automated profile sync
 * would otherwise hide an agent whose real work had stopped.
 */

/** Grace after the interval is one more interval, capped at a day: hourly 2h, daily 48h, weekly 8 days. */
export const MAX_GRACE_HOURS = 24;

export function graceHours(everyHours: number): number {
  return Math.min(everyHours, MAX_GRACE_HOURS);
}

export interface ReportingInput {
  reportEveryHours: number | null;
  lastReportAt: Date | null;
  lastUpdatedAt: Date;
  status: string;
}

export interface ReportingState {
  everyHours: number;
  lastReportAt: string | null;
  /** When the agent becomes (or became) overdue. */
  overdueAfter: string;
  /** Only `active` agents are flagged: `idle` / `retired` already say they've stopped. */
  overdue: boolean;
}

export function reportingState(p: ReportingInput, now: Date = new Date()): ReportingState | null {
  if (!p.reportEveryHours) return null;
  // Never reported yet: count from the last profile change (usually when the interval was set).
  const since = p.lastReportAt ?? p.lastUpdatedAt;
  const overdueAfter = new Date(since.getTime() + (p.reportEveryHours + graceHours(p.reportEveryHours)) * 3_600_000);
  return {
    everyHours: p.reportEveryHours,
    lastReportAt: p.lastReportAt ? p.lastReportAt.toISOString() : null,
    overdueAfter: overdueAfter.toISOString(),
    overdue: p.status === "active" && now.getTime() > overdueAfter.getTime(),
  };
}

/** "hourly", "daily", "weekly", or "every 6 hours". */
export function intervalLabel(hours: number): string {
  if (hours === 1) return "hourly";
  if (hours === 24) return "daily";
  if (hours === 168) return "weekly";
  if (hours % 24 === 0) return `every ${hours / 24} days`;
  return `every ${hours} hours`;
}
