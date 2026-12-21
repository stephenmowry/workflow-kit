# Shared by the kit's scripts. Plain sh and git, so that it runs the same on macOS and Linux.
conf() { # conf <key> [default]: the value from kit.conf (first match; text after the first =)
  v=$(sed -n "s/^$1=//p" "$KIT/kit.conf" 2>/dev/null | head -n 1)
  [ -n "$v" ] && printf '%s\n' "$v" || printf '%s\n' "${2:-}"
}
limited() { # limited <seconds> <command...>: stop a slow command (macOS has no timeout command)
  secs=$1; shift
  "$@" & pid=$!
  ( sleep "$secs"; kill "$pid" ) >/dev/null 2>&1 & guard=$!
  wait "$pid" 2>/dev/null; rc=$?
  kill "$guard" 2>/dev/null; wait "$guard" 2>/dev/null
  return $rc
}
newest_tag() { # newest_tag <url>: the highest published version, such as v12
  GIT_TERMINAL_PROMPT=0 git ls-remote --tags --refs "$1" 'v*' 2>/dev/null |
    sed -n 's#.*refs/tags/v\([0-9][0-9]*\)$#\1#p' | sort -n | tail -n 1 | sed 's/^/v/'
}
