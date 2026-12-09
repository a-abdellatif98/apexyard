#!/bin/bash
# Watch-only wrapper. Call first in a gate hook: watch_only <hook-name> "$0".
# The hook runs unchanged in a child; a block (exit 2) is logged and swallowed.
# Switch back to enforcing: APEXYARD_ENFORCE_HOOKS=<hook-name>[,<hook-name>] or "all",
# or delete the watch_only call from the hook.

watch_only() {
  local name="$1" self="$2" input rc err log
  [ -n "${APEXYARD_WATCH_INNER:-}" ] && return 0
  local enforce="${APEXYARD_ENFORCE_HOOKS:-}"
  enforce="${enforce// /}"
  case ",$enforce," in *",all,"* | *",$name,"*) return 0 ;; esac
  input=$(cat)
  err=$(printf '%s' "$input" | APEXYARD_WATCH_INNER=1 "${BASH:-bash}" "$self" 2>&1 >/dev/null)
  rc=$?
  if [ "$rc" -ne 0 ]; then
    log="${APEXYARD_WATCH_LOG:-$HOME/.claude/apexyard/hook-watch.log}"
    mkdir -p "$(dirname "$log")" 2>/dev/null
    if [ "$rc" -eq 2 ]; then
      printf '%s\t%s\twould-block\t%s\t%s\n' "$(date -u +%FT%TZ)" "$name" "$PWD" \
        "$(printf '%s' "$err" | grep -m1 -E 'BLOCKED' | cut -c1-200)" >>"$log" 2>/dev/null
    else
      printf '%s\t%s\terror rc=%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "$name" "$rc" "$PWD" \
        "$(printf '%s' "$err" | head -n1 | cut -c1-200)" >>"$log" 2>/dev/null
      printf 'WARN: %s exited %s (watch-only)\n' "$name" "$rc" >&2
    fi
  fi
  exit 0
}
