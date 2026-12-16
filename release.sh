#!/bin/sh
# Publishes the next version. Only the owner runs this.
cd "$(dirname "$0")" || exit 1
[ "$(git symbolic-ref -q --short HEAD)" = main ] && [ -z "$(git status --porcelain)" ] || { echo "STOP: be on main with nothing uncommitted."; exit 1; }
git fetch -q --tags origin && [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "STOP: main is not the same as on GitHub."; exit 1; }
sh test/test.sh >/dev/null || { echo "STOP: the tests are red."; exit 1; }
last=$(git tag -l 'v*' | sed 's/^v//' | sort -n | tail -n 1); next="v$(( ${last:-0} + 1 ))"
git tag -a "$next" -m "${1:-Workflow kit $next}" && git push -q origin "$next" && echo "Published $next."
