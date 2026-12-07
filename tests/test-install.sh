#!/usr/bin/env bash
set -euo pipefail
mkdir -p repo "${HOME}/bin"
cp "${REPO}/install" repo/install
for name in free file folder link; do
  touch "repo/${name}"
  chmod +x "repo/${name}"
done
printf 'keep this\n' >"${HOME}/bin/file"
mkdir "${HOME}/bin/folder"
ln -s file "${HOME}/bin/link"
for _ in 1 2; do
  failures=0
  "${BASH}" repo/install || failures=$?
  [[ ${failures} == 3 ]] || exit 1
  [[ $(cat "${HOME}/bin/file") == 'keep this' ]] || exit 1
  [[ -z $(ls -A "${HOME}/bin/folder") ]] || exit 1
  [[ $(readlink "${HOME}/bin/link") == file ]] || exit 1
  [[ -L "${HOME}/bin/free" && "${HOME}/bin/free" -ef repo/free ]] || exit 1
done
