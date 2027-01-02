#!/bin/zsh
# claude code only tells its status line about plan limits, so save them from there for the app
set -euo pipefail
umask 077

folder="$HOME/Library/Application Support/ClaudeOffice"
file="$folder/usage.json"
mkdir -p "$folder"
old="$file"
[[ -s "$file" ]] || old=/dev/null

# an idle session can still have last window's numbers, so keep whichever resets later.
# 60 is some slack in case the reset time wobbles
usage=$(/usr/bin/jq -c --slurpfile old "$old" '
  def latest($old; $new):
    if $new == null then $old
    elif $old == null or $new.resets_at >= $old.resets_at - 60 then $new
    else $old end;
  select(.rate_limits.five_hour or .rate_limits.seven_day)
  | {
      saved_at: now,
      five_hour: latest($old[0].five_hour; .rate_limits.five_hour),
      seven_day: latest($old[0].seven_day; .rate_limits.seven_day)
    }')
[[ -n "$usage" ]] || exit 0

# move it into place so the app never reads half a file
print -r -- "$usage" > "$file.$$"
mv -f "$file.$$" "$file"
