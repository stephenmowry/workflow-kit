#!/bin/sh
# Checks, pushes and confirms what is committed. Stops with one plain sentence when it cannot go on.
#   close.sh              the normal way
#   close.sh --approved   the operator said yes to what the last run named
#   close.sh --full      use the full project check even for a small change
#   close.sh --dry-run    everything except the push
#   close.sh --live       only confirm that what is on the main branch now is live (after a merge)
KIT=$(cd "$(dirname "$0")" && pwd); cd "$KIT/../.." || exit 1
. "$KIT/lib.sh"
APPROVED=''; DRY=''; LIVE=''; FULL=''
for a in "$@"; do case "$a" in --full) FULL=1;; --approved) APPROVED=1;; --dry-run) DRY=1;; --live) LIVE=1;; *) echo "Unknown option: $a"; exit 2;; esac; done
stop() { echo "STOP: $*"; exit 1; }
# A machine that limits heavy jobs names its command in WORKFLOW_KIT_WRAP, such as a queue that runs one at a time.
# The check and the push go through it when it is installed; elsewhere they run as they are.
wrap=${WORKFLOW_KIT_WRAP:-}; if [ -n "$wrap" ] && ! command -v "${wrap%% *}" >/dev/null 2>&1; then wrap=''; fi
GIT_DIR_SHARED=$(git rev-parse --git-common-dir)
main=$(conf branch main)
confirm_live() { # confirm_live <sha>
  live=$(conf live)
  if [ -z "$live" ]; then echo "Pushed. This project has no live check (live= in .workflow/kit/kit.conf), so confirm it yourself."; return 0; fi
  live=$(printf '%s\n' "$live" | sed "s/{sha}/$1/g"); echo "Live check: $live"
  sh -c "$live" || stop "it is pushed, but not confirmed live. Find out why now."
  # Whatever was merged up to here is now confirmed too. Before any more output, so a reader that stops early cannot skip it.
  if [ -f "$GIT_DIR_SHARED/kit-unconfirmed" ]; then
    while read -r b s; do git merge-base --is-ancestor "$s" "$1" 2>/dev/null || echo "$b $s"; done < "$GIT_DIR_SHARED/kit-unconfirmed" > "$GIT_DIR_SHARED/kit-unconfirmed.new"
    mv "$GIT_DIR_SHARED/kit-unconfirmed.new" "$GIT_DIR_SHARED/kit-unconfirmed"
  fi
  echo "LIVE: $(git rev-parse --short "$1")"
}
if [ -n "$LIVE" ]; then
  git fetch -q origin || stop "could not reach the remote."
  confirm_live "$(git rev-parse "origin/$main")"; exit 0
fi

branch=$(git symbolic-ref -q --short HEAD) || stop "not on a branch. Make one first: git switch -c <name>"
[ -z "$(git status --porcelain --untracked-files=no)" ] || { git status --short --untracked-files=no; stop "these changes are not committed."; }
new=$(git status --porcelain | sed -n 's/^?? /  /p'); [ -n "$new" ] && { echo "Not in git, so not part of this push:"; echo "$new" | head -n 10; }
[ ! -f docs/STATUS.md ] || [ "$(wc -l < docs/STATUS.md)" -le 60 ] || stop "docs/STATUS.md is longer than 60 lines. Rewrite it shorter."
git remote get-url origin >/dev/null 2>&1 || stop "this repository has no remote called origin."
git fetch -q origin || stop "could not reach the remote."

if [ "$(conf close push)" = pr ] && [ "$branch" = "$main" ]; then stop "this project takes changes through pull requests. Move your commits to a branch: git switch -c <name>"; fi
if git rev-parse -q --verify "origin/$branch" >/dev/null; then
  git rebase -q "origin/$branch" >/dev/null 2>&1 || { git rebase --abort 2>/dev/null; stop "your commits conflict with what is on origin/$branch. Pull and solve that first."; }
  base="origin/$branch"
elif git rev-parse -q --verify "origin/$main" >/dev/null; then base=$(git merge-base HEAD "origin/$main") || base=$(git hash-object -t tree /dev/null)
else base=$(git hash-object -t tree /dev/null); fi   # first push: compare with an empty tree
if [ "$base" = "origin/$branch" ] && [ "$(git rev-parse HEAD)" = "$(git rev-parse "$base")" ]; then echo "Nothing to push."; exit 0; fi

# Resolve the exact range after any rebase. Include both sides of renames.
WORKFLOW_KIT_BASE=$(git rev-parse --verify "$base") || stop "cannot determine the start of the push."
WORKFLOW_KIT_HEAD=$(git rev-parse --verify HEAD) || stop "cannot determine the end of the push."
export WORKFLOW_KIT_BASE WORKFLOW_KIT_HEAD
files=$(git diff --no-renames --name-only "$WORKFLOW_KIT_BASE" "$WORKFLOW_KIT_HEAD") || stop "cannot list the files to check."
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
  echo "Ask, and only after a yes run: sh .workflow/kit/close.sh --approved"; exit 3
fi

# --- the project's own check; not for text alone
check=$(conf check)
related=$(conf check_related)
# The project owns the mapping. Only use a selector with a real baseline and a full fallback.
if [ -z "$FULL" ] && [ -n "$check" ] && [ -n "$related" ] &&
   git cat-file -e "$WORKFLOW_KIT_BASE^{commit}" 2>/dev/null; then
  check=$related
fi
if [ -n "$FULL" ] || printf '%s\n' "$files" | grep -qvE '\.(md|txt)$'; then
  if [ -n "$check" ]; then echo "Check: $check"; $wrap sh -c "$check" || stop "the check is red. Nothing was pushed."
  else echo "NOTE: this project has no check command (check= in .workflow/kit/kit.conf)."; fi
  [ "$(git rev-parse HEAD)" = "$WORKFLOW_KIT_HEAD" ] || stop "the commit changed during verification. Run close again."
  [ -z "$(git status --porcelain --untracked-files=no)" ] || { git status --short --untracked-files=no; stop "the check changed these files. Commit them and run this again."; }
else echo "Only text changed, so the check is skipped."; fi

sha=$(git rev-parse HEAD)
[ -n "$DRY" ] && { echo "DRY RUN: would push $(git rev-parse --short HEAD) to $branch."; exit 0; }
$wrap git push -q -u origin "$branch" || stop "the push was refused. Nothing is live."
echo "Pushed $(git rev-parse --short HEAD) to $branch."
if [ "$branch" != "$main" ]; then
  echo "$branch $sha" >> "$GIT_DIR_SHARED/kit-unconfirmed"
  echo "Next: open a pull request for $branch. Nothing is live until it is merged; the next session start says when to confirm it."; exit 0
fi

confirm_live "$sha"
