#!/bin/bash
# The three watch-only hooks log would-block lines and exit 0; the opt-in env var enforces again.
set -u
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
unset APEXYARD_ENFORCE_HOOKS
export APEXYARD_WATCH_LOG="$TMP/watch.log" APEXYARD_OPS_DISABLE_PIN=1 APEXYARD_DISABLE_RESOLUTION_CACHE=1
PASS=0; FAIL=0
ok() { echo "PASS [$1]"; PASS=$((PASS+1)); }
bad() { echo "FAIL [$1] $2" >&2; FAIL=$((FAIL+1)); }

run() { printf '%s' "$2" | (cd "${3:-$ROOT}" && bash "${4:-$ROOT/.claude/hooks}/$1.sh") >/dev/null 2>&1; echo $?; }

BAD_COMMIT='{"tool_name":"Bash","tool_input":{"command":"git commit -m \"bad msg\""}}'
BAD_PUSH='{"tool_name":"Bash","tool_input":{"command":"git push origin notaconvention"}}'

SB="$TMP/sb"; mkdir -p "$SB/.claude/hooks" "$SB/.claude/session"
( cd "$SB" && git init -q && : > onboarding.yaml && : > apexyard.projects.yaml )
for f in require-active-ticket _lib-watch-only _lib-detect-bash-write _lib-read-config _lib-path-resolve _lib-active-ticket; do
  cp "$ROOT/.claude/hooks/$f.sh" "$SB/.claude/hooks/$f.sh"
done
cp "$ROOT/.claude/project-config.defaults.json" "$SB/.claude/"
NO_TICKET_WRITE="{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$SB/src/app.js\",\"content\":\"x\"}}"

rc=$(run validate-commit-format "$BAD_COMMIT")
[ "$rc" -eq 0 ] && ok "commit-format exits 0" || bad "commit-format exits 0" "rc=$rc"
grep -q "validate-commit-format.*would-block.*BLOCKED" "$TMP/watch.log" && ok "commit-format logs would-block" || bad "commit-format logs would-block" "$(cat "$TMP/watch.log" 2>/dev/null)"

rc=$(APEXYARD_ENFORCE_HOOKS=validate-commit-format run validate-commit-format "$BAD_COMMIT")
[ "$rc" -eq 2 ] && ok "commit-format enforces when named" || bad "commit-format enforces when named" "rc=$rc"
rc=$(APEXYARD_ENFORCE_HOOKS=all run validate-commit-format "$BAD_COMMIT")
[ "$rc" -eq 2 ] && ok "commit-format enforces on all" || bad "commit-format enforces on all" "rc=$rc"
rc=$(APEXYARD_ENFORCE_HOOKS=validate-branch-name run validate-commit-format "$BAD_COMMIT")
[ "$rc" -eq 0 ] && ok "another hook's name does not enforce" || bad "another hook's name does not enforce" "rc=$rc"

rc=$(run validate-branch-name "$BAD_PUSH")
[ "$rc" -eq 0 ] && ok "validate-branch-name exits 0" || bad "validate-branch-name exits 0" "rc=$rc"
rc=$(APEXYARD_ENFORCE_HOOKS=all run validate-branch-name "$BAD_PUSH")
[ "$rc" -eq 2 ] && ok "validate-branch-name enforces on all" || bad "validate-branch-name enforces on all" "rc=$rc"

rc=$(APEXYARD_ENFORCE_HOOKS=all run require-active-ticket "$NO_TICKET_WRITE" "$SB" "$SB/.claude/hooks")
[ "$rc" -eq 2 ] && ok "require-active-ticket enforces on all" || bad "require-active-ticket enforces on all" "rc=$rc"
rc=$(run require-active-ticket "$NO_TICKET_WRITE" "$SB" "$SB/.claude/hooks")
[ "$rc" -eq 0 ] && ok "require-active-ticket exits 0" || bad "require-active-ticket exits 0" "rc=$rc"

grep -q "validate-branch-name.*would-block" "$TMP/watch.log" && ok "validate-branch-name logs would-block" || bad "validate-branch-name logs would-block" "$(cat "$TMP/watch.log" 2>/dev/null)"
grep -q "require-active-ticket.*would-block" "$TMP/watch.log" && ok "require-active-ticket logs would-block" || bad "require-active-ticket logs would-block" "$(cat "$TMP/watch.log" 2>/dev/null)"
rc=$(APEXYARD_ENFORCE_HOOKS="foo, validate-commit-format" run validate-commit-format "$BAD_COMMIT")
[ "$rc" -eq 2 ] && ok "enforce list tolerates spaces" || bad "enforce list tolerates spaces" "rc=$rc"

CR="$TMP/crash"; mkdir -p "$CR"
printf '#!/bin/bash\n. "%s/.claude/hooks/_lib-watch-only.sh" && watch_only crashy "$0"\necho boom >&2\nexit 1\n' "$ROOT" > "$CR/crashy.sh"
rc=$(printf '{}' | bash "$CR/crashy.sh" >/dev/null 2>&1; echo $?)
[ "$rc" -eq 0 ] && ok "non-2 exit is swallowed" || bad "non-2 exit is swallowed" "rc=$rc"
grep -q "crashy.*error rc=1.*boom" "$TMP/watch.log" && ok "non-2 exit is logged" || bad "non-2 exit is logged" "$(cat "$TMP/watch.log" 2>/dev/null)"

DISP="$(printf '%s' "$BAD_COMMIT" | (cd "$ROOT" && bash .claude/hooks/dispatch-bash.sh) >/dev/null 2>&1; echo $?)"
[ "$DISP" -eq 0 ] && ok "dispatch-bash passes a bad commit message" || bad "dispatch-bash passes a bad commit message" "rc=$DISP"

echo "watch-only tests: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
