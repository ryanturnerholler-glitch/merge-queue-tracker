#!/bin/sh
# Starts or finishes a task without moving the checkout off main.
#
#   sh scripts/worktree.sh <folder>/<topic>
#     A worktree under .claude/worktrees/ on a new branch from origin/main, with
#     the gitignored files a task may need (vault, .env, data/, .venv,
#     node_modules, at the root or one folder down) linked in from the checkout.
#     The links go in .git/info/exclude, since a pattern like `data/` matches a
#     directory but not a symlink to one.
#
#   sh scripts/worktree.sh done <folder>/<topic>
#     After the PR merges: drop the links, remove the worktree, delete the
#     branch, and fast-forward main. Refuses a worktree with uncommitted work.
set -eu
case "${1:-}" in
  done) branch=${2:?usage: sh scripts/worktree.sh done <folder>/<topic>} ;;
  "") echo "usage: sh scripts/worktree.sh [done] <folder>/<topic>" >&2; exit 2 ;;
  *) branch=$1 ;;
esac
common=$(cd "$(git rev-parse --git-common-dir)" && pwd)
root=$(cd "$common/.." && pwd)
dir="$root/.claude/worktrees/$(printf %s "$branch" | tr / +)"

if [ "$1" = done ]; then
  for lnk in "$dir"/vault "$dir"/.env "$dir"/data "$dir"/.venv "$dir"/node_modules \
             "$dir"/*/.env "$dir"/*/data "$dir"/*/.venv "$dir"/*/node_modules; do
    if [ -L "$lnk" ]; then rm "$lnk"; fi
  done
  git -C "$root" worktree remove "$dir"
  # A squash merge leaves the branch "not fully merged" in git's eyes, so ask
  # GitHub; without a merged PR, only an empty branch may go.
  if [ "$(gh pr view "$branch" --json state -q .state 2>/dev/null)" = MERGED ]; then
    git -C "$root" branch -D "$branch"
  else
    git -C "$root" branch -d "$branch"
  fi
  git -C "$root" pull -q --ff-only
  exit 0
fi

git -C "$root" fetch -q origin
git -C "$root" worktree add -q -b "$branch" "$dir" origin/main
for src in "$root"/vault "$root"/.env "$root"/data "$root"/.venv "$root"/node_modules \
           "$root"/*/.env "$root"/*/data "$root"/*/.venv "$root"/*/node_modules; do
  rel=${src#"$root"/}
  if [ -e "$src" ] && [ ! -e "$dir/$rel" ]; then
    ln -s "$src" "$dir/$rel"
    grep -qxF "/$rel" "$common/info/exclude" 2>/dev/null || echo "/$rel" >> "$common/info/exclude"
  fi
done
echo "$dir"
