#!/bin/sh
# Checks, pushes and confirms what is committed. Stops with one plain sentence when it cannot go on.
#   close.sh              the normal way
#   close.sh --approved   the operator said yes to what the last run named
#   close.sh --dry-run    everything except the push
KIT=$(cd "$(dirname "$0")" && pwd); cd "$KIT/../.." || exit 1
. "$KIT/lib.sh"
APPROVED=''; DRY=''
for a in "$@"; do case "$a" in --approved) APPROVED=1;; --dry-run) DRY=1;; *) echo "Unknown option: $a"; exit 2;; esac; done
stop() { echo "STOP: $*"; exit 1; }

branch=$(git symbolic-ref -q --short HEAD) || stop "not on a branch. Make one first: git switch -c <name>"
[ -z "$(git status --porcelain --untracked-files=no)" ] || { git status --short --untracked-files=no; stop "these changes are not committed."; }
new=$(git status --porcelain | sed -n 's/^?? /  /p'); [ -n "$new" ] && { echo "Not in git, so not part of this push:"; echo "$new" | head -n 10; }
[ ! -f docs/STATUS.md ] || [ "$(wc -l < docs/STATUS.md)" -le 60 ] || stop "docs/STATUS.md is longer than 60 lines. Rewrite it shorter."
git remote get-url origin >/dev/null 2>&1 || stop "this repository has no remote called origin."
git fetch -q origin || stop "could not reach the remote."

main=$(conf branch main)
if [ "$(conf close push)" = pr ] && [ "$branch" = "$main" ]; then stop "this project takes changes through pull requests. Move your commits to a branch: git switch -c <name>"; fi
if git rev-parse -q --verify "origin/$branch" >/dev/null; then
  git rebase -q "origin/$branch" >/dev/null 2>&1 || { git rebase --abort 2>/dev/null; stop "your commits conflict with what is on origin/$branch. Pull and solve that first."; }
  base="origin/$branch"
elif git rev-parse -q --verify "origin/$main" >/dev/null; then base=$(git merge-base HEAD "origin/$main") || base=$(git hash-object -t tree /dev/null)
else base=$(git hash-object -t tree /dev/null); fi   # first push: compare with an empty tree
if [ "$base" = "origin/$branch" ] && [ "$(git rev-parse HEAD)" = "$(git rev-parse "$base")" ]; then echo "Nothing to push."; exit 0; fi

files=$(git diff --name-only "$base" HEAD)
# --- never, whoever says yes
printf '%s\n' "$files" | grep -E '(^|/)\.env($|\.)' | grep -vE '\.(example|sample|template)$' | while read -r f; do [ -f "$f" ] && echo "$f"; done | grep . && stop "a file with secrets is in this push. Take it out of the commits."
if git diff "$base" HEAD | grep -qE '^\+.*-----BEGIN [A-Z ]*PRIVATE KEY-----'; then stop "a private key is in this push. Take it out of the commits."; fi

# --- needs the operator's yes
ask=''
hold=$(conf hold)
if [ -n "$hold" ]; then
  set -f
  for f in $(printf '%s\n' "$files" | tr ' ' '?'); do for p in $hold; do case "$f" in $p) ask="$ask
  $f (on this project's hold list)"; break;; esac; done; done
  set +f
fi
del=$(git diff "$base" HEAD -- '*.sql' | grep -iE '^\+[^+-]*(drop[[:space:]]+(table|column|schema|database|type)|delete[[:space:]]+from|truncate[[:space:]])' | head -n 5)
[ -n "$del" ] && ask="$ask
  SQL that removes data:
$del"
if [ -n "$ask" ] && [ -z "$APPROVED" ]; then
  echo "NEEDS THE OPERATOR'S YES before it is pushed:$ask"
  echo "Ask, and only after a yes run: sh .claude/kit/close.sh --approved"; exit 3
fi

# --- the project's own check; not for text alone
check=$(conf check)
if printf '%s\n' "$files" | grep -qvE '\.(md|txt)$'; then
  if [ -n "$check" ]; then echo "Check: $check"; sh -c "$check" || stop "the check is red. Nothing was pushed."
  else echo "NOTE: this project has no check command (check= in .claude/kit/kit.conf)."; fi
  [ -z "$(git status --porcelain --untracked-files=no)" ] || { git status --short --untracked-files=no; stop "the check changed these files. Commit them and run this again."; }
else echo "Only text changed, so the check is skipped."; fi

sha=$(git rev-parse HEAD)
[ -n "$DRY" ] && { echo "DRY RUN: would push $(git rev-parse --short HEAD) to $branch."; exit 0; }
git push -q -u origin "$branch" || stop "the push was refused. Nothing is live."
echo "Pushed $(git rev-parse --short HEAD) to $branch."
if [ "$branch" != "$main" ]; then echo "Next: open a pull request for $branch. Nothing is live until it is merged."; exit 0; fi

live=$(conf live)
if [ -n "$live" ]; then
  live=$(printf '%s\n' "$live" | sed "s/{sha}/$sha/g"); echo "Live check: $live"
  sh -c "$live" || stop "it is pushed, but not confirmed live. Find out why now."
  echo "LIVE: $(git rev-parse --short HEAD)"
else echo "Pushed. This project has no live check (live= in .claude/kit/kit.conf), so confirm it yourself."; fi
