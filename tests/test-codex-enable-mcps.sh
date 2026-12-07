#!/usr/bin/env bash
set -euo pipefail
REAL_CODEX=$(command -v codex)
export REAL_CODEX
# Keep the real CLI's parser and concurrent config writer. Point all MCP
# probes at a closed local port, and translate the URLs back when listing.
cat >bin/codex <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
case "$1 $2" in
  'mcp list')
    if [[ -f list-failure ]]; then echo '[]'; exit 1; fi
    if [[ -f invalid-list ]]; then echo '{}'; exit 0; fi
    "${REAL_CODEX}" "$@" | jq 'map(if .transport.url then
      .transport.url |= sub("^http://127.0.0.1:1/"; "https://") else . end)'
    ;;
  'mcp add')
    [[ $4 == --url && $5 == https://* ]] || exit 1
    "${REAL_CODEX}" mcp add "$3" --url "http://127.0.0.1:1/${5#https://}"
    ;;
  *) exit 2 ;;
esac
STUB
chmod +x bin/codex
mkdir -p "${HOME}/.codex" "${HOME}/.codex-fh"
profile="${HOME}/.codex/config.toml"
echo 'model = "fixture"' >"${profile}"
"${BASH}" "${REPO}/codex-enable-mcps" personal >first.log &
first=$!
"${BASH}" "${REPO}/codex-enable-mcps" personal >second.log &
second=$!
wait "${first}"
wait "${second}"
CODEX_HOME="${HOME}/.codex" codex mcp list --json | jq -e '
  length == 6 and ([.[].name] | unique | length == 6)
  and any(.[]; .name == "monarch" and .transport.url == "https://api.monarch.com/mcp")
' >/dev/null
grep -q '^model = "fixture"' "${profile}"
cp "${profile}" before
"${BASH}" "${REPO}/codex-enable-mcps" personal
cmp before "${profile}"
"${BASH}" "${REPO}/codex-enable-mcps" fh >work.log
CODEX_HOME="${HOME}/.codex-fh" codex mcp list --json | jq -e '
  length == 5 and all(.[]; .name != "monarch")
' >/dev/null

printf '[mcp_servers.monarch]\nurl = "http://127.0.0.1:1/conflict"\n' >"${profile}"
cp "${profile}" before
for failure in conflict list-failure invalid-list; do
  touch "${failure}"
  if "${BASH}" "${REPO}/codex-enable-mcps" personal; then exit 1; fi
  cmp before "${profile}"
  rm "${failure}"
done
