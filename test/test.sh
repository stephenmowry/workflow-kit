#!/bin/sh
# Tries the whole kit in temporary folders: setup of a new, an old and a plain project, start, close, update.
SRC=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d "${TMPDIR:-/tmp}/kittest.XXXXXX") || exit 1; trap 'rm -rf "$T"' EXIT
export HOME="$T/home" GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0; unset DISPATCH_WORKER GIT_DIR; mkdir -p "$HOME"
git config --global user.name Test; git config --global user.email test@example.com
git config --global init.defaultBranch main; git config --global commit.gpgsign false
BAD=0; t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; BAD=1; fi; }
wait_for() { n=0; while [ ! -s "$1" ] && [ $n -lt 20 ]; do sleep 1; n=$((n+1)); done; [ -s "$1" ]; }

# A kit of our own with a published v1
cp -R "$SRC" "$T/kit"; rm -rf "$T/kit/.git"; (cd "$T/kit" && git init -q && git add -A && git commit -qm kit && git tag v1)
use_kit() { sed "s#^kit=.*#kit=$T/kit#" .workflow/kit/kit.conf > k && mv k .workflow/kit/kit.conf; }
set_conf() { sed "s#^$1=.*#$1=$2#" .workflow/kit/kit.conf > k && mv k .workflow/kit/kit.conf; }
t "rules stay under 150 lines" '[ "$(wc -l < "$SRC/files/.workflow/rules/workflow.md")" -le 150 ]'

(
  mkdir "$T/routing" && cd "$T/routing" && git init -q || exit 1
  printf '# Local rules\n\n<!-- BEGIN:nextjs-agent-rules -->\nKeep me\n' > AGENTS.md
  cp AGENTS.md "$T/original"; git add AGENTS.md && git commit -qm original || exit 1
  sh "$T/kit/setup.sh" --files-only . v1 || exit 1
  git commit -qam routing || exit 1
  sh "$T/kit/setup.sh" --files-only . v2 && git diff --exit-code -- AGENTS.md || exit 1
  tail -n 4 AGENTS.md | cmp - "$T/original" || exit 1
  echo local >> AGENTS.md
  if sh "$T/kit/setup.sh" --files-only . v3; then exit 1; fi
  grep -q '^local$' AGENTS.md && [ "$(cat .workflow/kit/VERSION)" = v2 ]
) && echo "ok   routing preserves project rules and refuses dirty files" || BAD=1

# --- new project
mkdir "$T/new"; cd "$T/new" || exit 1
t "not a repository: says what to do" 'sh "$T/kit/setup.sh" . | grep -q "Run: git init"'
git init -q; O=$(sh "$T/kit/setup.sh" .)
t "new project: stays on main" '[ "$(git symbolic-ref --short HEAD)" = main ]'
t "new project: has every file" '[ -f .workflow/rules/workflow.md ] && [ -f .claude/settings.json ] && [ -f CLAUDE.md ] && [ -f docs/STATUS.md ] && [ "$(cat .workflow/kit/VERSION)" = v1 ]'
t "Codex startup and close" 'grep -q "kit/start.sh" AGENTS.md && grep -q "rules/org.md" AGENTS.md && grep -q "workflow/close.md" AGENTS.md && grep -q "kit/close.sh" AGENTS.md'
use_kit; S=$(sh .workflow/kit/start.sh)
t "start works without a remote or cards" 'echo "$S" | grep -q "^Branch main" && ! echo "$S" | grep -qE "FIX|Cards"'
git add -A; git commit -qm start
t "close without a remote says so" 'sh .workflow/kit/close.sh | grep -q "no remote called origin"'
git init -q --bare "$T/new.git"; git remote add origin "$T/new.git"
t "first push works" 'sh .workflow/kit/close.sh | grep -q "^Pushed" && [ "$(git rev-parse HEAD)" = "$(git -C "$T/new.git" rev-parse main)" ]'
t "nothing to push" 'sh .workflow/kit/close.sh | grep -q "Nothing to push"'

# --- close
echo 1 > a.js; git add a.js; git commit -qm a; set_conf check false; git commit -qam conf
t "red check stops the push" '! sh .workflow/kit/close.sh >/dev/null && [ "$(git rev-parse HEAD)" != "$(git -C "$T/new.git" rev-parse main)" ]'
set_conf check true; set_conf live "echo shows {sha}"; git commit -qam conf
t "dry run pushes nothing" 'sh .workflow/kit/close.sh --dry-run | grep -q "DRY RUN" && [ "$(git rev-parse HEAD)" != "$(git -C "$T/new.git" rev-parse main)" ]'
t "live check gets the commit" 'sh .workflow/kit/close.sh | grep -q "^shows $(git rev-parse HEAD)"'
echo 2 > a.js; t "uncommitted work stops it" '! sh .workflow/kit/close.sh >/dev/null'; git commit -qam a2
git clone -q "$T/new.git" "$T/mate"; (cd "$T/mate" && echo m > mate.js && git add -A && git commit -qm mate && git push -q)
t "a colleague's work is taken in first" 'sh .workflow/kit/close.sh >/dev/null && [ -f mate.js ] && [ "$(git rev-parse HEAD)" = "$(git -C "$T/new.git" rev-parse main)" ]'
set_conf hold "infra/* vercel.json"; git commit -qam conf; mkdir -p infra/x; echo 1 > "infra/x/a b.tf"; git add -A; git commit -qm infra
t "hold list asks" 'O=$(sh .workflow/kit/close.sh); [ $? = 3 ] && echo "$O" | grep -q "hold list"'
t "approved goes through" 'sh .workflow/kit/close.sh --approved | grep -q "^Pushed"'
mkdir -p m; echo 'CREATE TABLE a (id int); -- never drop table b' > m/1.sql; git add -A; git commit -qm add
t "a migration that adds needs no yes" 'sh .workflow/kit/close.sh | grep -q "^Pushed"'
echo 'ALTER TABLE a DROP COLUMN b;' > m/2.sql; git add -A; git commit -qm drop
t "a migration that removes data asks" 'sh .workflow/kit/close.sh | grep -q "removes data"'; sh .workflow/kit/close.sh --approved >/dev/null
echo S=1 > .env.local; git add -f .env.local; git commit -qm env
t "secrets never go, even approved" '! sh .workflow/kit/close.sh --approved >/dev/null'; git reset -q --hard HEAD~1
printf -- '-----BEGIN OPENSSH %s KEY-----\n' PRIVATE > id; git add id; git commit -qm key
t "a private key never goes" '! sh .workflow/kit/close.sh --approved >/dev/null'; git reset -q --hard HEAD~1
echo text > b.md; git add b.md; git commit -qm doc; set_conf check false; git stash -q
t "text alone skips the check" 'sh .workflow/kit/close.sh | grep -q "check is skipped"'; git stash drop -q
set_conf close pr; git commit -qam pr
t "pull request projects refuse main" 'sh .workflow/kit/close.sh | grep -q "through pull requests"'
git switch -q -c feature; set_conf check true; git commit -qam c
t "and push a branch" 'sh .workflow/kit/close.sh | grep -q "open a pull request"'
t "start reminds nobody yet" '! sh .workflow/kit/start.sh | grep -q "CHECK:"'
git switch -q main; git reset -q --hard origin/main; git merge -q --no-ff -m merge feature; git push -q
t "a merged branch is named at start" 'sh .workflow/kit/start.sh | grep -q "CHECK: feature was merged"'
t "--live confirms main" 'sh .workflow/kit/close.sh --live | grep -q "^shows $(git rev-parse origin/main)"'
t "--live clears the reminder" '! sh .workflow/kit/start.sh | grep -q "CHECK:"'
git reset -q --hard origin/main

# --- start
t "silent for an unattended worker" '[ -z "$(DISPATCH_WORKER=1 sh .workflow/kit/start.sh)" ]'
set_conf email_domain example.org; t "wrong address is named" 'sh .workflow/kit/start.sh | grep -q "FIX: commits here"'
cat > "$T/tdm" <<'F'
#!/bin/sh
r() { printf '%s  %s  %s  %s  -  Some epic  -  2d  %s  %s  yes  0  0\n' "$@"; }
case "$*" in *--all*) ;; *) echo "[issue list] 0 row(s)"; exit 0;; esac
echo "[issue list] some row(s)"
case "$*" in *in_progress*) r "My App-7" in_progress high Doing interactive -;;
  *todo*) r "My App-8" todo high Next interactive -;;
  *backlog*) r "My App-9" backlog low "For later" interactive -; r "My App-10" backlog low "Ask me" none -; r "My App-11" backlog low Held interactive BLOCKED;;
  *in_review*) r "My App-1" in_review low A interactive -; r "My App-2" in_review low B interactive -;; esac
F
chmod +x "$T/tdm"; set_conf tracker my-app; set_conf tracker_cmd "$T/tdm"; S=$(sh .workflow/kit/start.sh)
t "cards are shown" 'echo "$S" | grep -q "My App-7 high Doing" && echo "$S" | grep -q "My App-8" && echo "$S" | grep -q "operator: 2 cards"'
t "backlog shown, held cards counted" 'echo "$S" | grep -q "My App-9 low For later" && echo "$S" | grep -q "My App-10 low Ask me \[for a person\]" && echo "$S" | grep -q "1 on hold" && ! echo "$S" | grep -q "My App-11"'
t "a card left In Progress is asked about" 'echo "$S" | grep -q "Nobody working on one of these"'
t "nothing In Progress: nothing asked" 'sed "s/\*in_progress\*) r .*;;/*in_progress*) ;;/" "$T/tdm" > "$T/tdm2"; chmod +x "$T/tdm2"; set_conf tracker_cmd "$T/tdm2"; O=$(sh .workflow/kit/start.sh); echo "$O" | grep -q "My App-8" && ! echo "$O" | grep -q "Nobody working"'
set_conf tracker_cmd "$T/none"; t "no tracker: one sentence, no stop" 'sh .workflow/kit/start.sh | grep -q "FIX: the card list"'
i=0; while [ $i -lt 70 ]; do echo x >> docs/STATUS.md; i=$((i+1)); done
t "a long note is named" 'sh .workflow/kit/start.sh | grep -q "60 is the most"'
git checkout -q .

# --- update, with an organization's page
(cd "$T/kit" && echo "- new rule" >> files/.workflow/rules/workflow.md && git commit -qam v2)
rm -f .git/kit-*; sh .workflow/kit/start.sh >/dev/null; wait_for .git/kit-latest
t "work that is not published is not offered" '! sh .workflow/kit/start.sh | grep -q UPDATE && sh .workflow/kit/update.sh | grep -q "up to date"'
(cd "$T/kit" && git tag v2 && i=3 && while [ $i -le 10 ]; do git tag v$i; i=$((i+1)); done)
git init -q "$T/org"; (cd "$T/org" && echo "- org fact" > PAGE.md && git add -A && git commit -qm page)
rm -f .git/kit-*; sh .workflow/kit/start.sh >/dev/null; wait_for .git/kit-latest
t "a new version is offered" 'sh .workflow/kit/start.sh | grep -q "workflow kit v10 is out, this project has v1"'
set_conf org_rules "$T/org"; cp .workflow/kit/kit.conf conf.before; U=$(sh .workflow/kit/update.sh 2>&1)
t "nothing half done: uncommitted kit files stop an update" 'echo "$U" | grep -q "not committed"'
rm conf.before; git add -A; git commit -qm org; U=$(sh .workflow/kit/update.sh)
t "update brings the files" '[ "$(cat .workflow/kit/VERSION)" = v10 ] && grep -q "new rule" .workflow/rules/workflow.md'
t "update brings the organization page" 'grep -q "org fact" .workflow/rules/org.md'
(cd "$T/org" && echo "- second fact" >> PAGE.md && git commit -qam two); git add -A; git commit -qm org1
t "a changed organization page is brought in" 'sh .workflow/kit/update.sh | grep -q "page is up to date" && grep -q "second fact" .workflow/rules/org.md && [ "$(cat .workflow/kit/ORG_VERSION)" = "$(git -C "$T/org" rev-parse HEAD)" ]'
t "update leaves the choices alone" '[ -z "$(git status --porcelain .workflow/kit/kit.conf)" ]'
git add -A; git commit -qm kit; set_conf kit "$T/gone"; git commit -qam gone
t "kit out of reach changes nothing" 'sh .workflow/kit/update.sh | grep -q "cannot be reached"'

# --- an old project
mkdir "$T/old"; cd "$T/old" || exit 1; git init -q; mkdir -p docs .claude; i=0; while [ $i -lt 300 ]; do echo "entry $i" >> docs/STATUS.md; i=$((i+1)); done
printf '# Old\nCards: tdm issue list --project=old-app-two\n' > CLAUDE.md; echo 'TDM_BASE_URL="https://tracker.example.com"' > .env.local.example; echo "# Old agents" > AGENTS.md; echo abc > .standards-cursor; echo '{"permissions":{}}' > .claude/settings.json
echo '{"scripts":{"lint":"x","test":"y"}}' > package.json; echo "see .standards-cursor" > notes.txt
git add -A; git commit -qm old; BEFORE=$(git rev-parse HEAD); O=$(sh "$T/kit/setup.sh" .)
t "old project: on its own branch" '[ "$(git symbolic-ref --short HEAD)" = workflow-kit ]'
t "old project: log kept in the archive" '[ "$(cat docs/archive/STATUS-until-*.md | wc -l)" -eq 300 ] && [ "$(wc -l < docs/STATUS.md)" -le 60 ]'
t "old project: cursor gone, note loaded" '[ ! -f .standards-cursor ] && grep -q "^@docs/STATUS.md" CLAUDE.md'
t "old project: check and tracker found" 'grep -q "^check=npm run lint && npm run test$" .workflow/kit/kit.conf && grep -q "^tracker=old-app-two$" .workflow/kit/kit.conf && grep -q "^tracker_cmd=env TDM_BASE_URL=https://tracker.example.com tdm$" .workflow/kit/kit.conf'
t "old project: the log moves as a move" '[ "$(git diff --name-status -M HEAD~1 HEAD | cut -c1)" = R ]'
t "old project: leftovers named" 'echo "$O" | grep -q "still mention .standards-cursor: notes.txt" && echo "$O" | grep -q "YOURS  AGENTS.md"'
t "old project: settings kept, hook left to the session" 'grep -q permissions .claude/settings.json && echo "$O" | grep -q "YOURS  add the SessionStart hook"'
git add -A; git commit -qm kit; C=$(md5sum .workflow/kit/kit.conf 2>/dev/null || md5 -q .workflow/kit/kit.conf); sh "$T/kit/setup.sh" . >/dev/null
t "running it again is safe" '[ "$C" = "$(md5sum .workflow/kit/kit.conf 2>/dev/null || md5 -q .workflow/kit/kit.conf)" ] && [ "$(grep -c "^@docs/STATUS.md" CLAUDE.md)" = 1 ]'
git revert --no-edit "$BEFORE..HEAD" >/dev/null; t "reverting the branch undoes it" 'git diff --quiet "$BEFORE" HEAD'
# --- a machine that limits heavy jobs
cd "$T/new" || exit 1; git switch -q main 2>/dev/null; git reset -q --hard origin/main
printf '#!/bin/sh\necho "$*" >> "%s/wrapped"\nexec "$@"\n' "$T" > "$T/wrapme"; chmod +x "$T/wrapme"
set_conf close push; set_conf check true; git commit -qam w; echo 3 > c.js; git add c.js; git commit -qm c
t "check and push go through WORKFLOW_KIT_WRAP" 'WORKFLOW_KIT_WRAP="$T/wrapme" sh .workflow/kit/close.sh | grep -q "^Pushed" && grep -q "^sh -c true" "$T/wrapped" && grep -q "^git push" "$T/wrapped"'
echo 4 > c.js; git commit -qam c2
t "a wrap that is not installed changes nothing" 'WORKFLOW_KIT_WRAP=no-such-command-here sh .workflow/kit/close.sh | grep -q "^Pushed"'

# --- a project on kit v5, which lived in .claude/
mkdir "$T/v5"; cd "$T/v5" || exit 1; git init -q; mkdir -p .claude/kit .claude/rules .claude/commands
for f in lib start close update; do echo old > .claude/kit/$f.sh; done; echo v5 > .claude/kit/VERSION; echo abc > .claude/kit/ORG_VERSION
printf 'check=true\ntracker=keep-me\n' > .claude/kit/kit.conf; echo old > .claude/rules/workflow.md; echo "- org fact" > .claude/rules/org.md
echo mine > .claude/rules/mine.md; echo old > .claude/commands/close.md
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"sh \\"$CLAUDE_PROJECT_DIR/.claude/kit/start.sh\\""}]}]},"permissions":{}}\n' > .claude/settings.json
printf '# V5\n\n@docs/STATUS.md\n' > CLAUDE.md; git add -A; git commit -qm v5
M=$(sh "$T/kit/setup.sh" --files-only . v6)
t "v5: the move is reported" 'echo "$M" | grep -q "moved from .claude/ to .workflow/"'
t "v5: the project choices came along" 'grep -qx "tracker=keep-me" .workflow/kit/kit.conf && [ "$(cat .workflow/kit/ORG_VERSION)" = abc ] && grep -q "org fact" .workflow/rules/org.md'
t "v5: the old kit files are gone, the project own rule stays" '[ ! -e .claude/kit ] && [ ! -e .claude/rules/workflow.md ] && [ ! -e .claude/rules/org.md ] && [ -f .claude/rules/mine.md ]'
t "v5: the hook points to the new place, other settings kept" 'grep -q ".workflow/kit/start.sh" .claude/settings.json && ! grep -q ".claude/kit" .claude/settings.json && grep -q permissions .claude/settings.json'
t "v5: Claude loads the rules and the org page" 'grep -qx "@.workflow/rules/workflow.md" CLAUDE.md && grep -qx "@.workflow/rules/org.md" CLAUDE.md'
t "v5: /close points to the shared steps" 'grep -q "Follow .\.workflow/close.md" .claude/commands/close.md && [ "$(cat .workflow/kit/VERSION)" = v6 ]'
t "v5: the whole move is staged together" '[ -n "$(git diff --cached --name-only -- .workflow/kit/start.sh)" ] && [ -n "$(git diff --cached --name-only -- .claude/kit/start.sh)" ] && [ -n "$(git diff --cached --name-only -- CLAUDE.md)" ]'
git add -A; git commit -qm v6s; sh "$T/kit/setup.sh" --files-only . v6 >/dev/null
t "v5: a second run changes nothing" '[ -z "$(git status --porcelain)" ]'

# --- optional affected checks, based on the whole outgoing range
mkdir "$T/related"; cd "$T/related" || exit 1; git init -q
printf '%s\n' '{"scripts":{"verify:agent":"echo full","verify:related":"echo small"}}' > package.json
sh "$T/kit/setup.sh" . >/dev/null || exit 1
t "detect both commands" 'grep -qx "check_related=npm run verify:related" .workflow/kit/kit.conf'
git init -q --bare "$T/related.git"; git remote add origin "$T/related.git"
set_conf check "echo full-suite"; set_conf check_related "sh verify.sh"
cat > verify.sh <<'END'
[ "$WORKFLOW_KIT_BASE" = "$(git rev-parse origin/main)" ] || exit 1
[ "$WORKFLOW_KIT_HEAD" = "$(git rev-parse HEAD)" ] || exit 1
git diff --no-renames --name-only "$WORKFLOW_KIT_BASE" "$WORKFLOW_KIT_HEAD" | grep -qx feature.js || exit 1
echo scoped-suite
END
git add -A; git commit -qm initial
t "first push uses full check" 'sh .workflow/kit/close.sh | grep -qx full-suite'
echo feature > feature.js; git add feature.js; git commit -qm feature
echo text > notes.md; git add notes.md; git commit -qm notes
t "selector gets both commits" 'sh .workflow/kit/close.sh --dry-run | grep -qx scoped-suite'
t "full overrides selector" 'sh .workflow/kit/close.sh --dry-run --full | grep -qx full-suite'
t "selector permits push" 'sh .workflow/kit/close.sh | grep -q "^Pushed"'
echo more >> notes.md; git commit -qam docs
t "forced full also checks docs" 'sh .workflow/kit/close.sh --full --dry-run | grep -qx full-suite'
set_conf check_related false; git commit -qam failing
t "red selector blocks push" '! sh .workflow/kit/close.sh >/dev/null && [ "$(git rev-parse HEAD)" != "$(git -C "$T/related.git" rev-parse main)" ]'

[ $BAD = 0 ] && echo "All good." ; exit $BAD
