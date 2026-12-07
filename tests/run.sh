#!/usr/bin/env bash
# Each test gets a temporary home and a clean environment.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
fixtures=$(mktemp -d)
trap 'rm -rf "${fixtures}"' EXIT
for test in "${repo}"/tests/test-*.sh; do
  name=$(basename "${test}" .sh)
  fixture="${fixtures}/${name}"
  mkdir -p "${fixture}/home" "${fixture}/bin"
  echo "running ${name} (${BASH_VERSION})"
  (
    cd "${fixture}"
    env -i HOME="${fixture}/home" PATH="${fixture}/bin:${PATH}" \
      REPO="${repo}" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
      "${BASH}" "${test}"
  )
done
