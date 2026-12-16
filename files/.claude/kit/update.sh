#!/bin/sh
# Brings the kit's own files, and the organization's page, up to the newest published version.
# Changes only files that the kit owns. Leaves them for you to read and commit.
KIT=$(cd "$(dirname "$0")" && pwd); cd "$KIT/../.." || exit 1
. "$KIT/lib.sh"
[ -z "$(git status --porcelain -- .claude/kit .claude/rules .claude/commands/close.md)" ] || { echo "STOP: the kit's files have changes that are not committed."; exit 1; }
TMP=$(mktemp -d "${TMPDIR:-/tmp}/kit.XXXXXX") || exit 1; trap 'rm -rf "$TMP"' EXIT
export GIT_TERMINAL_PROMPT=0
url=$(conf kit); have=$(cat "$KIT/VERSION" 2>/dev/null); latest=$(newest_tag "$url")
if [ -z "$latest" ] || [ "$latest" = v ]; then echo "The kit at $url cannot be reached. Nothing changed; this project works with what it has."
elif [ "${latest#v}" -gt "${have#v}" ] 2>/dev/null; then
  git clone -q --depth 1 --branch "$latest" "$url" "$TMP/kit" 2>/dev/null || { echo "STOP: could not fetch kit $latest."; exit 1; }
  sh "$TMP/kit/setup.sh" --files-only "$PWD" "$latest" || exit 1
  echo "Kit $have -> $latest."
else echo "The kit is up to date ($have)."; fi

org=$(conf org_rules)
if [ -n "$org" ]; then
  if git clone -q --depth 1 "$org" "$TMP/org" 2>/dev/null; then
    page=$(conf org_page PAGE.md)
    if [ -f "$TMP/org/$page" ]; then
      { echo "<!-- A copy of $page from this organization's rules repo. Change it there, not here. -->"; cat "$TMP/org/$page"; } > .claude/rules/org.md
      git -C "$TMP/org" rev-parse HEAD > "$KIT/ORG_VERSION"; echo "Organization page is up to date."
    else echo "NOTE: the organization's rules repo has no $page."; fi
  else echo "NOTE: you cannot read the organization's rules repo, so its page stays as it is."; fi
fi
git status --short -- .claude
