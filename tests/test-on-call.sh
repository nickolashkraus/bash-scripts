#!/usr/bin/env bash
set -euo pipefail
state="${HOME}/.local/state/on-call"
mkdir -p "${HOME}/nickolashkraus/agent-os/master/domains/function/projects/on-call/shifts" "${state}"
cat >bin/security <<'STUB'
#!/usr/bin/env bash
echo fake
STUB
cat >bin/claude <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "${HOME}/agent-calls"
STUB
cat >bin/date <<'STUB'
#!/usr/bin/env bash
# Supply the BSD date forms the production macOS script uses.
case "${!#}" in
  '+%s') echo 1796400000 ;;
  '+%u') echo 5 ;;
  '+%F') echo 2026-12-04 ;;
  '+%FT%TZ') echo 2026-12-04T00:00:00Z ;;
  *) exit 2 ;;
esac
STUB
cat >bin/curl <<'STUB'
#!/usr/bin/env bash
set -eu
cat >/dev/null
case "${!#}" in
  *'&after='*) cat second-page ;;
  *'?'*) cat first-page ;;
  */actions/respond)
    [[ $* == *' -X POST '* ]] || exit 1
    url=${!#}
    escalation=${url%/actions/respond}
    echo "${escalation##*/}" >>responded
    echo '{}'
    ;;
  */E1 | */E3) cat single ;;
  *) exit 2 ;;
esac
printf '\n200'
STUB
chmod +x bin/*
poll() { "${BASH}" "${REPO}/on-call" --once "$@"; }
# A live empty response has page_size and omits after.
empty='{"escalations":[],"pagination_meta":{"page_size":50}}'
echo "${empty}" >first-page
poll --dry-run
[[ -s "${state}/heartbeat" ]] || exit 1
echo previous >"${state}/heartbeat"
for malformed in '{}' 'not JSON' '{"escalations":[]}' \
  '{"escalations":[{"id":"E1","title":"test","creator":{}}],"pagination_meta":{}}'; do
  echo "${malformed}" >first-page
  if poll --dry-run; then exit 1; fi
  [[ $(cat "${state}/heartbeat") == previous ]] || exit 1
done
for events in '[{}]' '[{"event":"notified_users","occurred_at":"2026-12-04T00:00:00Z","users":[{}]}]'; do
  jq -n --argjson events "${events}" '{escalations:[{id:"E1",title:"test",creator:{},events:$events}],pagination_meta:{}}' >first-page
  if poll --dry-run; then exit 1; fi
  [[ $(cat "${state}/heartbeat") == previous ]] || exit 1
done
echo '{"escalations":[],"pagination_meta":{"page_size":50,"after":"next"}}' >first-page
echo '{}' >second-page
if poll --dry-run; then exit 1; fi
[[ $(cat "${state}/heartbeat") == previous ]] || exit 1
cp first-page second-page
if poll --dry-run; then exit 1; fi
[[ $(cat "${state}/heartbeat") == previous ]] || exit 1
echo "${empty}" >second-page
poll --dry-run
[[ $(cat "${state}/heartbeat") != previous ]] || exit 1

cat >first-page <<'JSON'
{"escalations":[{"id":"E1","title":"test","creator":{"alert":{}},"events":[{"event":"notified_users","users":[{"id":"01K62P0TBPYTRRP4NHV70VA3RD"}],"occurred_at":"2026-12-04T00:00:00Z"}]}],"pagination_meta":{"page_size":50}}
JSON
for unknown in '{}' 'not JSON' '{"escalation":{"status":"snoozed"}}' '{"escalation":{"status":"triggered"}}'; do
  : >"${state}/pages.jsonl"
  echo "${unknown}" >single
  poll
  jq -es 'any(.[]; .action == "ack-failed") and all(.[]; .action != "acked")' "${state}/pages.jsonl" >/dev/null
done
for status in acked resolved; do
  : >"${state}/pages.jsonl"
  jq -n --arg status "${status}" '{escalation:{status:$status}}' >single
  poll
  jq -es --arg status "${status}" 'any(.[]; .action == "acked" and (.detail | startswith($status)))' "${state}/pages.jsonl" >/dev/null
done

# A bad item must not hide valid pages on either side of a page boundary.
: >"${state}/pages.jsonl"
: >responded
echo previous >"${state}/heartbeat"
echo '{"escalation":{"status":"acked"}}' >single
jq '.escalations[0].id = "E3"' first-page >second-page
jq '.pagination_meta.after = "next" | .escalations |= [{id:"E2"}] + .' \
  first-page >mixed-page
mv mixed-page first-page
if poll; then exit 1; fi
printf 'E1\nE3\n' | cmp - responded
jq -es '([.[] | select(.action == "acked") | .id] == ["E1","E3"])
  and all(.[]; .id == "E1" or .id == "E3")' "${state}/pages.jsonl" >/dev/null
[[ $(cat "${state}/heartbeat") == previous ]] || exit 1

# Drive the continuous poller for 15 iterations with a bounded fake clock.
echo '{}' >first-page
echo previous >"${state}/heartbeat"
cat >bin/caffeinate <<'STUB'
#!/usr/bin/env bash
exit 0
STUB
cat >bin/sleep <<'STUB'
#!/usr/bin/env bash
echo tick >> ticks
if [[ $(wc -l <ticks) -ge 15 ]]; then
  kill -TERM "${PPID}"
fi
STUB
chmod +x bin/sleep bin/caffeinate
code=0
"${BASH}" "${REPO}/on-call" --interval 1 >continuous.log || code=$?
[[ ${code} == 143 && $(cat "${state}/heartbeat") == previous ]] || exit 1
[[ $(grep -c -- '--notify' "${HOME}/agent-calls") == 1 ]] || exit 1
