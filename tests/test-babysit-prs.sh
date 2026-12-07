#!/usr/bin/env bash
set -euo pipefail
cat >bin/gh <<'STUB'
#!/usr/bin/env bash
set -eu
case "$1 $2" in
  'api user') echo reviewer ;;
  'pr list')
    printf '%s\n' "$@" > list-args
    printf '7\tfalse\tfalse\n'
    ;;
  'api graphql')
    [[ "$*" == *'pageInfo { hasNextPage }'* ]] || exit 1
    jq -r "${!#}" response.json
    ;;
  'pr review') echo approved >> approvals ;;
  *) exit 2 ;;
esac
STUB
chmod +x bin/gh

threads() {
  jq -n --argjson more "$1" --argjson count "$2" --argjson resolved "$3" \
    '{data: {repository: {pullRequest: {reviewThreads:
      {pageInfo: {hasNextPage: $more}, nodes: [range($count) | {isResolved: $resolved}]}
    }}}}' >response.json
}
# A 101st, unresolved thread is outside this response. Skip the PR.
threads true 100 true
"${BASH}" "${REPO}/babysit-prs" org/repo
[[ ! -e approvals ]] || exit 1
if grep -q -- --author list-args; then exit 1; fi
threads false 1 false
"${BASH}" "${REPO}/babysit-prs" org/repo author
[[ ! -e approvals ]] || exit 1
grep -qx -- --author list-args
grep -qx author list-args
echo '{}' >response.json
if "${BASH}" "${REPO}/babysit-prs" org/repo; then exit 1; fi
[[ ! -e approvals ]] || exit 1
threads false 2 true
"${BASH}" "${REPO}/babysit-prs" org/repo
[[ $(cat approvals) == approved ]] || exit 1
