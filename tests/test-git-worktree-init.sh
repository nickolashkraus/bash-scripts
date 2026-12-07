#!/usr/bin/env bash
set -euo pipefail
git init --quiet --initial-branch=main origin
git -C origin -c user.name=test -c user.email=test@example.invalid \
  commit --quiet --allow-empty -m published
for checkout in unpublished published failed-query stale auxiliary named; do
  git init --quiet --initial-branch=main "${checkout}"
  git -C "${checkout}" remote add origin "$PWD/origin"
  git -C "${checkout}" fetch --quiet origin
  git -C "${checkout}" reset --quiet --hard origin/main
done

git -C unpublished switch --quiet --detach
git -C unpublished -c user.name=test -c user.email=test@example.invalid \
  commit --quiet --allow-empty -m unpublished
unpublished=$(git -C unpublished rev-parse HEAD)
if "${BASH}" "${REPO}/git-worktree-init" unpublished >refusal.log 2>&1; then exit 1; fi
grep -q 'unpublished commits; publish or save them first' refusal.log
[[ $(git -C unpublished rev-parse HEAD) == "${unpublished}" ]] || exit 1
git -C unpublished cat-file -e "${unpublished}^{commit}"

# The checked-out branch is published, but feature has a local-only commit.
git -C named switch --quiet -c feature
git -C named -c user.name=test -c user.email=test@example.invalid \
  commit --quiet --allow-empty -m unpublished-feature
feature=$(git -C named rev-parse feature)
git -C named switch --quiet main
if "${BASH}" "${REPO}/git-worktree-init" named >refusal.log 2>&1; then exit 1; fi
grep -q 'unpublished commits; publish or save them first' refusal.log
[[ $(git -C named rev-parse feature) == "${feature}" ]] || exit 1

# A stale tracking ref defeats the preflight. The fresh clone must also check
# feature before removing the only copy of its commit.
git -C named update-ref refs/remotes/origin/feature "${feature}"
if "${BASH}" "${REPO}/git-worktree-init" named; then exit 1; fi
[[ -d named/.git && $(git -C named rev-parse feature) == "${feature}" ]] || exit 1
git -C named cat-file -e "${feature}^{commit}"

git -C published switch --quiet --detach
published=$(git -C published rev-parse HEAD)
"${BASH}" "${REPO}/git-worktree-init" published
[[ $(git -C published rev-parse --is-bare-repository) == true ]] || exit 1
[[ $(git -C published/main rev-parse HEAD) == "${published}" ]] || exit 1

git -C auxiliary -c user.name=test -c user.email=test@example.invalid notes add -m 'local-only note' HEAD
notes=$(git -C auxiliary rev-parse refs/notes/commits)
git -C auxiliary update-ref refs/custom/saved "${notes}"
"${BASH}" "${REPO}/git-worktree-init" auxiliary >conversion.log 2>&1
originals=(auxiliary-worktree-tmp-*)
[[ ${#originals[@]} == 1 && -d ${originals[0]}/.git ]] || exit 1
[[ $(git -C "${originals[0]}" notes show HEAD) == 'local-only note' ]] || exit 1
[[ $(git -C "${originals[0]}" rev-parse refs/custom/saved) == "${notes}" ]] || exit 1
grep -q 'ref: refs/notes/commits' conversion.log
grep -q 'ref: refs/custom/saved' conversion.log

git -C stale switch --quiet --detach
git -C stale -c user.name=test -c user.email=test@example.invalid \
  commit --quiet --allow-empty -m removed-from-remote
stale=$(git -C stale rev-parse HEAD)
git -C stale update-ref refs/remotes/origin/main "${stale}"
if "${BASH}" "${REPO}/git-worktree-init" stale; then exit 1; fi
[[ $(git -C stale rev-parse HEAD) == "${stale}" ]] || exit 1

# A failed preflight query must stop even when every commit is published.
original=$(git -C failed-query rev-parse HEAD)
REAL_GIT=$(command -v git)
export REAL_GIT
cat >bin/git <<'STUB'
#!/usr/bin/env bash
if [[ $1 == rev-list ]]; then exit 2; fi
exec "${REAL_GIT}" "$@"
STUB
chmod +x bin/git
if "${BASH}" "${REPO}/git-worktree-init" failed-query >refusal.log 2>&1; then exit 1; fi
grep -q 'could not check for unpublished commits' refusal.log
[[ $(git -C failed-query rev-parse HEAD) == "${original}" ]] || exit 1
git -C failed-query cat-file -e "${original}^{commit}"
