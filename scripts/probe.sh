#!/usr/bin/env bash
# Hits the app's /status endpoint in a loop and prints one line per request.
# Run it in a second terminal while you kill containers/pods to measure recovery.
#
#   ./scripts/probe.sh http://localhost:3000
#   ./scripts/probe.sh http://<your-alb-dns-name> 0.5 | tee ecs-resiliency.log
#
# Works on macOS and Linux (needs only bash, curl, sed).

URL="${1:?usage: probe.sh <base-url> [interval-seconds]}"
INTERVAL="${2:-1}"
URL="${URL%/}"

field() { # crude JSON field extraction: field <json> <name> [nth-match]
  echo "$1" | grep -o "\"$2\":[^,}]*" | sed -n "${3:-1}p" | sed -E 's/^"[^"]+": *"?([^"]*)"?$/\1/'
}

ok=0; fail=0; fail_since=""
while true; do
  ts=$(date +%H:%M:%S)
  resp=$(curl -s -m 3 -w $'\n%{http_code}' "$URL/status")
  code=$(echo "$resp" | tail -n1)
  body=$(echo "$resp" | sed '$d')

  if [[ "$code" == "200" ]]; then
    ok=$((ok+1))
    fe=$(field "$body" hostname 1)
    be=$(field "$body" hostname 2)
    db=$(field "$body" database)
    rd=$(field "$body" redis)
    if [[ -n "$fail_since" ]]; then
      echo "$ts  ✅ RECOVERED after $(( $(date +%s) - fail_since ))s of errors"
      fail_since=""
    fi
    printf "%s  %s  frontend=%-28s backend=%-28s db=%-4s redis=%-4s\n" "$ts" "$code" "$fe" "$be" "$db" "$rd"
  else
    fail=$((fail+1))
    [[ -z "$fail_since" ]] && fail_since=$(date +%s)
    printf "%s  %s  ❌ ERROR  %s\n" "$ts" "${code:-000}" "$(echo "$body" | head -c 120)"
  fi
  sleep "$INTERVAL"
done
