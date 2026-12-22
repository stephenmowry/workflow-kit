# Workflow kit

A small set of files that gives a project one simple way of working with Claude Code or Codex. The files live in the
project's own repository, so everybody who opens it has them. Nothing is installed on your computer.

## Start

Open your project's folder and say one sentence to Claude:

```
claude "Set this project up with the workflow kit at https://github.com/stephenmowry/workflow-kit"
```

It works the same for a new project, for one that has its own way of working, and for one that never had any.
An existing project gets a pull request to read and merge. To undo it, revert that merge.

**Joining a project that already has it:** clone it and run `claude` or `codex`. If it asks whether to trust the folder, say yes.

You need Claude Code or Codex, plus git, on macOS or Linux. Windows has not been tried.

Setup and updates manage only the marked workflow-kit block in `AGENTS.md`.
Keep project instructions outside it. In Codex, say “Incipiat” to see what is waiting.

## What you get

- **Rules** that every session loads by itself: `.workflow/rules/workflow.md`, one short page.
- **A start script** that shows the git state, the open cards and anything that is missing when a session opens.
- **One word to finish.** Say "close": the project's check runs, the work is pushed, and it is confirmed live.
- **A one-screen status note**, `docs/STATUS.md`, that is replaced each time and never grows.

## Where the files are

Everything the kit owns is in `.workflow/`: the rules, the close steps and the scripts. `.claude/` keeps only what
Claude Code needs to find them (the start hook and the `/close` command). Codex and other agents are sent there by the
kit's block in `AGENTS.md`. A project on an older version moves over by itself at its next update.

**Machines that limit heavy jobs.** If `WORKFLOW_KIT_WRAP` names a command (for example a queue that runs one heavy
job at a time), the close script runs its check and its push through it. Where it is not set, or not installed,
nothing changes.

## Faster checks for feature work

Keep `check` as the full command. Set `check_related` in `.workflow/kit/kit.conf` to a project command that
selects checks from the push. New npm setups recognize `verify:related` alongside `verify:agent`. Existing
projects keep their configuration when updating. Leave the second command empty until a selector exists.

Close exports `WORKFLOW_KIT_BASE` and `WORKFLOW_KIT_HEAD` as Git object IDs after fetching and rebasing.
Compare both with `git diff --no-renames --name-only -z "$WORKFLOW_KIT_BASE" "$WORKFLOW_KIT_HEAD"`.
Cover both sides of moves, all commits and dependent features. Run essential safety checks on code changes.
Run the full suite if the comparison fails, an area is unknown, or changes affect shared infrastructure.
A failed check always stops the push. The first push without a baseline runs the full command.
Markdown and plain text alone skip project checks. `sh .workflow/kit/close.sh --full` forces the full command
even for documentation. Combine it with `--dry-run` to verify without pushing. Schedule the full suite within
the project's existing budget. Secret checks, approvals, push limits and live verification stay in place.

## Add more later, one at a time

Each part is one line in `.workflow/kit/kit.conf`. Say it to Claude, or write it yourself. Delete the line to take the
part out.

- "Add the tracker": cards from a tracker that has the `tdm` command. You sign in once.
- "Add our organization's rules": one page from your organization's own rules repo.
- "Use pull requests": `close=pr`, for projects with several people.

## Updates

At most once a day the start script looks for a newer published version. If there is one, the next close brings it in
as a commit of its own, which you can read and revert. Only published versions (the `v` tags) are used, never work in
progress. If the kit cannot be reached, nothing happens.

The kit's scripts are short and plain. Read them before you use them: they run when a session opens in your project.
