#!/bin/sh
# Brings the kit's own files, and the organization's page, up to the newest published version.
# Changes only files that the kit owns. Leaves them for you to read and commit.
KIT=$(cd "$(dirname "$0")" && pwd); cd "$KIT/../.." || exit 1
. "$KIT/lib.sh"
[ -z "$(git status --porcelain -- .workflow .claude/commands/close.md)" ] || { echo "STOP: the kit's files have changes that are not committed."; exit 1; }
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
  # Fetched from inside the project, so that git signs in the way it does for this project (a private repo works).
  if git fetch -q "$org" HEAD 2>/dev/null && sha=$(git rev-parse -q --verify FETCH_HEAD); then
    page=$(conf org_page PAGE.md)
    if git cat-file -e "$sha:$page" 2>/dev/null; then
      { echo "<!-- A copy of $page from this organization's rules repo. Change it there, not here. -->"; git show "$sha:$page"; } > .workflow/rules/org.md
      echo "$sha" > "$KIT/ORG_VERSION"; echo "Organization page is up to date."
      if [ -f CLAUDE.md ] && ! grep -qx '@.workflow/rules/org.md' CLAUDE.md; then printf '\n@.workflow/rules/org.md\n' >> CLAUDE.md; fi
    else echo "NOTE: the organization's rules repo has no $page."; fi
  else echo "NOTE: you cannot read the organization's rules repo, so its page stays as it is."; fi
fi
git status --short -- .workflow .claude AGENTS.md CLAUDE.md
