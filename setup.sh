#!/bin/sh
# Puts the workflow kit into a project. Run by a Claude session (see SETUP.md), safe to run again.
#   setup.sh <project folder>
#   setup.sh --files-only <project folder> <version>    used by update.sh
SRC=$(cd "$(dirname "$0")" && pwd); ONLY=''
[ "${1:-}" = --files-only ] && { ONLY=1; shift; }
[ -d "${1:-}" ] || { echo "Usage: sh setup.sh <project folder>"; exit 2; }
DIR=$(cd "$1" && pwd); VERSION=${2:-$(git -C "$SRC" describe --tags --exact-match 2>/dev/null)}
[ -n "$VERSION" ] || { echo "STOP: use a published version of the kit: git clone --branch <newest v tag>."; exit 1; }
cd "$DIR" || exit 1
git rev-parse --git-dir >/dev/null 2>&1 || { echo "STOP: $DIR is not a git repository. Run: git init"; exit 1; }
[ "$(git rev-parse --show-toplevel)" = "$(pwd -P)" ] || { echo "STOP: run this on the top folder of the repository: $(git rev-parse --show-toplevel)"; exit 1; }

install_routing() (
  file=AGENTS.md
  if [ -L "$file" ] || [ -n "$(git status --porcelain -- "$file")" ]; then
    echo "STOP: $file is a symlink or has local changes. Resolve it before setup."
    exit 1
  fi
  tmp=$(mktemp ./AGENTS.md.XXXXXX) || exit 1
  trap 'rm -f "$tmp"' EXIT
  if [ -f "$file" ]; then
    cp -p "$file" "$tmp" || exit 1
    # Validate the pair before replacing anything. Keep project and generated text intact.
    awk '
      /^<!-- BEGIN:workflow-kit -->$/ { if (seen++ || inside) exit 1; inside=1; next }
      /^<!-- END:workflow-kit -->$/ { if (!inside) exit 1; inside=0; next }
      END { if (inside) exit 1 }
    ' "$file" || { echo "STOP: check workflow-kit markers in $file."; exit 1; }
  else
    chmod 644 "$tmp" || exit 1
  fi
  if [ -f "$file" ] && grep -q '^<!-- BEGIN:workflow-kit -->$' "$file"; then
    sed -e '/^<!-- BEGIN:workflow-kit -->$/r '"$SRC/templates/AGENTS.md" \
        -e '/^<!-- BEGIN:workflow-kit -->$/,/^<!-- END:workflow-kit -->$/d' "$file" > "$tmp" || exit 1
  else
    cat "$SRC/templates/AGENTS.md" > "$tmp" || exit 1
    if [ -s "$file" ]; then printf '\n' >> "$tmp" && cat "$file" >> "$tmp" || exit 1; fi
  fi
  mv "$tmp" "$file"
)

migrate() { # kit v5 and older lived in .claude/: move what the project owns, remove the kit's old copies
  if [ ! -d .claude/kit ] && [ ! -f .claude/rules/workflow.md ]; then return 0; fi
  mkdir -p .workflow/kit .workflow/rules
  for f in kit.conf ORG_VERSION; do
    if [ -f ".claude/kit/$f" ] && [ ! -f ".workflow/kit/$f" ]; then mv ".claude/kit/$f" ".workflow/kit/$f"; fi
  done
  if [ -f .claude/rules/org.md ] && [ ! -f .workflow/rules/org.md ]; then mv .claude/rules/org.md .workflow/rules/org.md; fi
  rm -f .claude/kit/lib.sh .claude/kit/start.sh .claude/kit/close.sh .claude/kit/update.sh .claude/kit/VERSION \
        .claude/rules/workflow.md .claude/rules/org.md
  rmdir .claude/kit .claude/rules 2>/dev/null
  if [ -f .claude/settings.json ] && grep -q '\.claude/kit/start\.sh' .claude/settings.json; then
    sed 's#\.claude/kit/start\.sh#.workflow/kit/start.sh#g' .claude/settings.json > .claude/settings.json.new &&
      mv .claude/settings.json.new .claude/settings.json || return 1
  fi
  echo "done   the kit moved from .claude/ to .workflow/ (its choices and the organization page came along)"
  MOVED=1
  return 0
}

claude_imports() { # Claude loads the rules through CLAUDE.md; other agents are sent to them by AGENTS.md
  [ -f CLAUDE.md ] || return 0
  for f in .workflow/rules/workflow.md .workflow/rules/org.md; do
    if [ -f "$f" ] && ! grep -qx "@$f" CLAUDE.md; then printf '\n@%s\n' "$f" >> CLAUDE.md; fi
  done
  return 0
}

owned() { # the files that belong to the kit
  install_routing || exit 1
  migrate || { echo "STOP: could not move the kit out of .claude/"; exit 1; }
  mkdir -p .workflow/rules .workflow/kit .claude/commands
  for f in .workflow/rules/workflow.md .workflow/close.md .claude/commands/close.md .workflow/kit/lib.sh .workflow/kit/start.sh .workflow/kit/close.sh .workflow/kit/update.sh; do
    cp "$SRC/files/$f" "$f.new" && mv "$f.new" "$f" || { echo "STOP: could not write $f"; exit 1; }
  done
  echo "$VERSION" > .workflow/kit/VERSION
  claude_imports
  if [ -n "${MOVED:-}" ]; then
    # Staged together, so that the commit that takes the old files away also brings the new ones.
    git add -A -- .workflow .claude AGENTS.md CLAUDE.md 2>/dev/null
    echo "NOTE: the move is staged as a whole. Commit it in one commit: git commit -m 'Workflow kit $VERSION: .workflow/'"
  fi
}
if [ -n "$ONLY" ]; then owned; exit 0; fi

[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "STOP: commit or put away your changes first, so that this can be undone in one step."; exit 1; }
if git rev-parse -q --verify HEAD >/dev/null && [ "$(git symbolic-ref -q --short HEAD)" != workflow-kit ]; then
  git switch -q -c workflow-kit || { echo "STOP: could not make the branch workflow-kit."; exit 1; }
  echo "done   branch workflow-kit (undo: switch back and delete it)"
fi
owned; echo "done   kit files $VERSION"
todo() { echo "YOURS  $*"; }

if [ ! -f .workflow/kit/kit.conf ]; then
  check=''; related=''; project=''; cmd='tdm'
  if [ -f package.json ]; then
    if grep -q '"verify:agent"' package.json; then
      check='npm run verify:agent'
      if grep -q '"verify:related"[[:space:]]*:' package.json; then related='npm run verify:related'; fi
    else for s in lint typecheck test; do grep -q "\"$s\":" package.json && check="${check:+$check && }npm run $s"; done; fi
  fi
  [ -f .dispatch.json ] && project=$(tr -d ' \n' < .dispatch.json | sed -n 's/.*"captain":{"project":"\([^"]*\)".*/\1/p')
  [ -n "$project" ] || project=$(cat CLAUDE.md AGENTS.md 2>/dev/null | sed -n 's/.*--project=\([a-z0-9][a-z0-9-]*\).*/\1/p' | head -n 1)
  [ -f scripts/tdm/tdm.mjs ] && cmd="node scripts/tdm/tdm.mjs"
  # The tracker's address is not a secret; take it from the example or local settings so the command works by itself.
  base=$(cat .env.example .env.local.example .env.local 2>/dev/null | sed -n 's/^TDM_BASE_URL=["]*\(https:[^" ]*\).*/\1/p' | head -n 1)
  [ -n "$base" ] && [ -n "$project" ] && cmd="env TDM_BASE_URL=$base $cmd"
  branch=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#origin/##')
  sed -e "s#^check=.*#check=$(printf %s "$check" | sed 's/[&#\\]/\\&/g')#" -e "s#^check_related=.*#check_related=$related#" -e "s#^tracker=.*#tracker=$project#" -e "s#^tracker_cmd=.*#tracker_cmd=$cmd#" -e "s#^branch=.*#branch=${branch:-main}#" "$SRC/templates/kit.conf" > .workflow/kit/kit.conf
  echo "done   .workflow/kit/kit.conf (check: ${check:-none found}; tracker: ${project:-none found})"
  todo "read .workflow/kit/kit.conf line by line and correct it"
fi

if [ ! -f .claude/settings.json ]; then cp "$SRC/templates/settings.json" .claude/settings.json; echo "done   .claude/settings.json runs the start script"
elif ! grep -q 'kit/start.sh' .claude/settings.json; then todo "add the SessionStart hook from $SRC/templates/settings.json to .claude/settings.json, and keep what is there"; fi

mkdir -p docs
if [ -f docs/STATUS.md ] && [ "$(wc -l < docs/STATUS.md)" -gt 60 ]; then
  mkdir -p docs/archive; old="docs/archive/STATUS-until-$(date +%Y-%m-%d).md"
  # A commit of its own, so that git shows a move and not 2,000 deleted and added lines.
  git mv docs/STATUS.md "$old" && git commit -q -m "Move the old status log to $old" -- docs/STATUS.md "$old" ||
    { echo "STOP: could not move docs/STATUS.md"; exit 1; }
  echo "done   the old status log is now $old (committed by itself, so the move shows as a move)"
  todo "move decisions that still hold from $old to CLAUDE.md or docs/, and open work to cards"
fi
[ -f docs/STATUS.md ] || { cp "$SRC/templates/STATUS.md" docs/STATUS.md; todo "write docs/STATUS.md: where the project is right now"; }

if [ ! -f CLAUDE.md ]; then cp "$SRC/templates/CLAUDE.md" CLAUDE.md; todo "fill in CLAUDE.md with facts about this project"
else
  grep -q '^@docs/STATUS.md' CLAUDE.md || { printf '\n@docs/STATUS.md\n' >> CLAUDE.md; echo "done   CLAUDE.md loads docs/STATUS.md"; }
  claude_imports
  todo "take workflow text out of CLAUDE.md ($(wc -l < CLAUDE.md | tr -d ' ') lines now) and keep the facts"
fi
[ -f .standards-cursor ] && { git rm -q --cached .standards-cursor 2>/dev/null; rm -f .standards-cursor; echo "done   .standards-cursor removed"
  left=$(git grep -l 'standards-cursor' -- . 2>/dev/null | head -n 5 | tr '\n' ' '); [ -n "$left" ] && todo "these files still mention .standards-cursor: $left"; }
[ -f AGENTS.md ] && todo "AGENTS.md: keep the workflow-kit block and remove any obsolete session instructions outside it"
for f in .workflow/rules/workflow.md .claude/settings.json .workflow/kit/start.sh .workflow/kit/kit.conf .workflow/close.md; do
  git check-ignore -q "$f" && todo "git ignores $f: correct .gitignore, or the project does not carry its workflow"
done
echo "Nothing else is committed yet."
