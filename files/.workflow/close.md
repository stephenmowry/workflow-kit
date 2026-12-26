# Close

The steps every agent follows to close a session (Claude runs them as `/close`).

Close the work of this session. The fixed steps are in `.workflow/kit/close.sh`; you write only the words.

1. If the start script said that a newer kit or organization page is out, run `sh .workflow/kit/update.sh`, read the
   diff and commit it by itself.
2. Rewrite `docs/STATUS.md`: what is live, in progress, waiting for the operator, traps, next. Replace, do not add.
   60 lines at most. Skip this when nothing in it changed. Do not name the live commit: you write this before the
   push.
3. Commit the work in clear commits: what, why, and the card number.
4. Run `sh .workflow/kit/close.sh`. It selects the configured checks for this push. Add `--full` to force the full suite. It checks, pushes and confirms that the change is live.
   - It stops on a red check: fix it and run it again.
   - It stops when something needs the operator's yes, and names it. Ask, wait for the answer, and only then run it
     again with `--approved`. The word "close" is not that yes.
5. On each card you finished: one comment (what changed, how to use it, how it was checked, what is live, what is
   left), then move it to In Review. No other card of this session stays In Progress: say on it what is done, what is
   left and what it waits for, and move it to Backlog, on hold if it waits for something. Then list the cards that
   are In Progress once more.
6. Tell the operator in a few lines what is live now and what waits for them.
