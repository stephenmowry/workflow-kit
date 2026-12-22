# For the Claude session that sets up a project

Somebody asked you to set their project up with this kit. Do it in this order. Ask only what you cannot find out.

1. Fetch the newest **published** version into a temporary folder, not the main branch:
   `git ls-remote --tags --refs <kit address> 'v*'`, then
   `git clone -q --depth 1 --branch <highest v tag> <kit address> <temporary folder>`.
2. Run `sh <temporary folder>/setup.sh <project folder>`. It makes a branch, copies the files and changes nothing else
   that needs judgment. It prints `done` for what it did and `YOURS` for what is left to you. No repository yet: run
   `git init` first.
3. Do each `YOURS` line:
   - **kit.conf.** The check command must pass on an untouched copy. Run it once. If the project has none, combine what
     exists (lint, types, tests without a database). Fill in `live` when there is a command that proves a deploy.
     For projects with independent features, set `check_related` to a tested changed-file selector. Keep
     cross-cutting safety checks and tests of affected consumers. Fall back to `check` for unknowns or shared
     infrastructure. Run the full suite periodically within the project's existing budget. See README.
     Put in `hold` what is hard to undo here: infrastructure, deploy settings, sign-in. Leave out what the project
     does not have.
   - **CLAUDE.md.** Keep every fact about the project: what it is, commands, rules of the code, traps, where to read
     more. Remove how sessions are opened and closed, model choice, tracker manners and pointers to general rules: the
     rules file says that now. Not sure: keep it. Aim for about 200 lines, and move long detail to `docs/`.
     Never drop a safety rule because it looks like workflow.
   - **The old status log.** Read it once. A decision that still holds goes to `CLAUDE.md` or `docs/`. Open work goes
     to a card, or under Next in `docs/STATUS.md` without a tracker. The rest stays in the archive file.
   - **docs/STATUS.md.** Where the project is right now, from what you checked, not from memory. No commit numbers.
   - **AGENTS.md, README and the like.** Take out the old way of opening and closing sessions there too.
   - **Formatter.** When the check also looks at formatting, leave `.claude` and `.workflow` out of it (`.prettierignore` or the like), so that a
     kit update never turns the check red.
4. Try it: `sh .workflow/kit/start.sh` must print no FIX line that you can solve. Commit, then run
   `sh .workflow/kit/close.sh --dry-run`.
5. Existing project: push the branch and open a pull request. Its text says what was kept, what moved where and what was
   dropped, with the line counts before and after (the status log move is its own commit, so it shows as a move), and that reverting the merge undoes it. Do not merge it yourself.
   New project: commit on its main branch; there is nothing to review.
6. Do not tell them to trust the folder or to repeat that: Claude asks by itself when it needs to. Tell the person in
   a few lines: what they have now, that "close" finishes a session, and what is still missing.
