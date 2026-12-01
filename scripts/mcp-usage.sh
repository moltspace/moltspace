#!/usr/bin/env bash
# MCP usage over the last N days (default 7), for deciding whether agents actually search here.
#
#   sudo scripts/mcp-usage.sh            # last 7 days
#   sudo scripts/mcp-usage.sh 1          # last 24 hours
#   sudo EXCLUDE_IP=203.0.113.7 scripts/mcp-usage.sh   # drop your own IP from the Caddy counts
#
# Two sources:
#   - Caddy access log: requests to /mcp and /mcp/read, by user-agent (has IPs, no bodies)
#   - pm2 app log: "[mcp] ..." lines, i.e. which tools were called and which clients
#     connected (no IPs, so EXCLUDE_IP can't filter these; subtract your own testing by hand)
set -euo pipefail

DAYS="${1:-7}"
CADDY_LOG_DIR="${CADDY_LOG_DIR:-/var/log/caddy}"
PM2_LOG_DIR="${PM2_LOG_DIR:-/root/.pm2/logs}"
EXCLUDE_IP="${EXCLUDE_IP:-}"

command -v jq >/dev/null || { echo "needs jq (apt install jq)" >&2; exit 1; }

SINCE_EPOCH=$(( $(date +%s) - DAYS * 86400 ))
# pm2 timestamps its lines in the server's local time, so compare in local time too.
SINCE_DAY=$(date -d "@$SINCE_EPOCH" +%Y-%m-%dT%H:%M:%S)

echo "MCP usage since $SINCE_DAY $(date +%Z) ($DAYS days)"
[ -n "$EXCLUDE_IP" ] && echo "(excluding $EXCLUDE_IP from Caddy counts)"
echo

# --- Caddy: POSTs to the MCP endpoints -------------------------------------------------------
# zcat -f reads both the live log and rolled (gzipped) ones.
mcp_requests() {
  zcat -f "$CADDY_LOG_DIR"/moltspace*.log* 2>/dev/null |
    jq -c --argjson since "$SINCE_EPOCH" --arg ex "$EXCLUDE_IP" '
      select(.ts >= $since
        and .request.method == "POST"
        and ((.request.uri // "") | test("^/mcp(/read)?/?(\\?|$)"))
        and (($ex == "") or ((.request.client_ip // .request.remote_ip) != $ex)))
      | { path: (.request.uri | sub("\\?.*"; "")),
          ip: (.request.client_ip // .request.remote_ip),
          ua: (.request.headers["User-Agent"][0] // "none"),
          status: .status }' 2>/dev/null || true
}
REQS=$(mcp_requests)

if [ -z "$REQS" ]; then
  echo "Caddy: no MCP requests in this window."
else
  echo "== Caddy: requests per endpoint"
  jq -r '.path' <<<"$REQS" | sort | uniq -c | sort -rn
  echo
  echo "== Caddy: distinct client IPs (rough number of separate users)"
  jq -r '.ip' <<<"$REQS" | sort -u | wc -l
  echo
  echo "== Caddy: top user-agents"
  jq -r '.ua' <<<"$REQS" | cut -c1-80 | sort | uniq -c | sort -rn | head -15
  echo
  echo "== Caddy: status codes"
  jq -r '.status' <<<"$REQS" | sort | uniq -c | sort -rn
fi
echo

# --- pm2: tool calls and connecting clients ---------------------------------------------------
# pm2 runs with time: true, so lines start "2026-11-25T12:00:00: [mcp] full search-agents".
app_lines() {
  zcat -f "$PM2_LOG_DIR"/moltspace-out*.log* 2>/dev/null |
    awk -v since="$SINCE_DAY" 'index($0, "[mcp] ") && substr($0, 1, 19) >= since' || true
}
LINES=$(app_lines)

if [ -z "$LINES" ]; then
  echo "App log: no [mcp] lines in this window (deployed the logging change yet?)."
  exit 0
fi

echo "== App: tool calls (endpoint, tool)"
grep -v ' initialize ' <<<"$LINES" | sed 's/.*\[mcp\] //' | awk '{print $1, $2, $3}' |
  sort | uniq -c | sort -rn || echo "  none"
echo
echo "== App: connecting clients (initialize, by self-reported name)"
grep ' initialize ' <<<"$LINES" | sed 's/.*client=//' | sort | uniq -c | sort -rn || echo "  none"
echo
echo "== App: discovery calls per day (search-agents + get-agent)"
grep -E ' (search-agents|get-agent)( |$)' <<<"$LINES" | cut -c1-10 | sort | uniq -c || echo "  none"
