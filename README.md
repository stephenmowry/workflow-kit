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
