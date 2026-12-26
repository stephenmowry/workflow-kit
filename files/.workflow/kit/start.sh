#!/bin/sh
# Prints what a session needs to know when it opens. Run by the hook in .claude/settings.json.
# It never stops a session: whatever is missing is one plain sentence with its fix.
[ -n "${DISPATCH_WORKER:-}" ] && exit 0
KIT=$(cd "$(dirname "$0")" 2>/dev/null && pwd) || exit 0
cd "$KIT/../.." || exit 0
. "$KIT/lib.sh"
GIT_DIR_SHARED=$(git rev-parse --git-common-dir 2>/dev/null) || { echo "This folder is not a git repository. Run: git init"; exit 0; }
export GIT_TERMINAL_PROMPT=0
OUT=$(mktemp "${TMPDIR:-/tmp}/kit.XXXXXX") || exit 0
trap 'rm -f "$OUT"' EXIT

{
  echo "# Start: $(basename "$PWD") (workflow kit $(cat "$KIT/VERSION" 2>/dev/null))"

  # --- git
  limited 6 git fetch -q origin </dev/null >/dev/null 2>&1 || { git remote get-url origin >/dev/null 2>&1 && echo "NOTE: could not reach the remote; the numbers below may be old."; }
  branch=$(git symbolic-ref -q --short HEAD || echo "no branch")
  line="Branch $branch"
  if counts=$(git rev-list --left-right --count '@{upstream}...HEAD' 2>/dev/null); then
    behind=$(echo "$counts" | awk '{print $1}'); ahead=$(echo "$counts" | awk '{print $2}')
    line="$line, $ahead to push, $behind to pull"
  fi
  changed=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  echo "$line, $changed uncommitted files."
  [ "$changed" -gt 0 ] && git status --porcelain | head -n 8
  git log -3 --format='  %h %cs %s' 2>/dev/null | cut -c1-110

  # --- who commits
  want=$(conf email_domain); have=$(git config user.email)
  if [ -z "$have" ]; then echo "FIX: git does not know who you are. Run: git config user.email you@example.com"
  elif [ -n "$want" ]; then case "$have" in *@"$want") ;; *) echo "FIX: commits here should come from an address at $want; yours is $have. Run: git config user.email <the right one>";; esac; fi

  # --- cards
  project=$(conf tracker); cmd=$(conf tracker_cmd tdm)
  if [ -n "$project" ]; then
    list() { limited 8 sh -c "$cmd issue list --project='$project' --status=$1 --all" </dev/null 2>/dev/null; }
    # Rows of the tdm table, shortened to: id, priority, title, and why it is not for a session.
    rows() { printf '%s\n' "$1" | grep -E '^[A-Za-z][A-Za-z0-9 ._-]*-[0-9]+ ' | awk -F '  +' '{
      note = ""; for (k = 5; k <= NF; k++) { if ($k == "BLOCKED") note = " [on hold]"; else if ($k == "none" && note == "") note = " [for a person]" }
      printf "  %s %s %s%s\n", $1, $3, $4, note }'; }
    show() { # show <heading> <rows> <most>: the cards a session can take first, then how many are held
      r=$(rows "$2"); [ -z "$r" ] && return
      free=$(printf '%s\n' "$r" | grep -v '\[on hold\]'); held=$(printf '%s\n' "$r" | grep -c '\[on hold\]')
      echo "$1"; [ -n "$free" ] && printf '%s\n' "$free" | head -n "$3"
      n=$(printf '%s\n' "$free" | grep -c .); [ "$n" -gt "$3" ] && echo "  and $((n - $3)) more"
      [ "$held" -gt 0 ] && echo "  $held on hold, not listed"
    }
    if t=$(list in_progress) && printf '%s\n' "$t" | grep -q 'row(s)'; then
      show "In progress:" "$t" 8
      [ -n "$(rows "$t")" ] && echo "  Nobody working on one of these? Finish it, or move it to In Review or Backlog with a comment."
      show "To do:" "$(list todo)" 10
      show "Backlog:" "$(list backlog)" 8
      echo "In review, waiting for the operator: $(rows "$(list in_review)" | grep -c .) cards."
    else
      echo "FIX: the card list did not answer. Not signed in: run '$cmd login'. Command missing: see tracker_cmd in .workflow/kit/kit.conf. Work goes on without cards meanwhile."
    fi
  fi

  # --- a merged pull request that nobody has seen go live yet
  if [ -s "$GIT_DIR_SHARED/kit-unconfirmed" ] && [ -n "$(conf live)" ]; then
    main=$(conf branch main)
    while read -r b sha; do
      git merge-base --is-ancestor "$sha" "origin/$main" 2>/dev/null &&
        echo "CHECK: $b was merged into $main and nobody has confirmed it is live. Run: sh .workflow/kit/close.sh --live"
    done < "$GIT_DIR_SHARED/kit-unconfirmed"
  fi

  # --- notes
  if [ -f docs/STATUS.md ] && [ "$(wc -l < docs/STATUS.md)" -gt 60 ]; then
    echo "FIX: docs/STATUS.md has $(wc -l < docs/STATUS.md | tr -d ' ') lines; 60 is the most. Rewrite it at the next close."
  fi

  # --- newer kit or organization page (found by the last background look)
  have=$(cat "$KIT/VERSION" 2>/dev/null); latest=$(cat "$GIT_DIR_SHARED/kit-latest" 2>/dev/null)
  if [ -n "$latest" ] && [ "${latest#v}" -gt "${have#v}" ] 2>/dev/null; then
    echo "UPDATE: workflow kit $latest is out, this project has $have. Run before you close: sh .workflow/kit/update.sh"
  fi
  o=$(cat "$GIT_DIR_SHARED/kit-org-latest" 2>/dev/null)
  if [ -n "$(conf org_rules)" ] && [ -n "$o" ] && [ "$o" != "$(cat "$KIT/ORG_VERSION" 2>/dev/null)" ]; then
    echo "UPDATE: the organization's page changed. Run before you close: sh .workflow/kit/update.sh"
  fi
} > "$OUT" 2>/dev/null
head -c 9000 "$OUT"

# Look for a newer version at most once a day, in the background, for the next start.
stamp="$GIT_DIR_SHARED/kit-checked"
if [ -z "$(find "$stamp" -mtime -1 2>/dev/null)" ] && : > "$stamp" 2>/dev/null; then
  (
    v=$(newest_tag "$(conf kit)"); [ -n "$v" ] && echo "$v" > "$GIT_DIR_SHARED/kit-latest"
    r=$(conf org_rules)
    if [ -n "$r" ]; then s=$(git ls-remote "$r" HEAD 2>/dev/null | cut -f1); [ -n "$s" ] && echo "$s" > "$GIT_DIR_SHARED/kit-org-latest"; fi
  ) </dev/null >/dev/null 2>&1 &
fi
exit 0
