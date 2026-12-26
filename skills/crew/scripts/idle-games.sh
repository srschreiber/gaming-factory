#!/usr/bin/env bash
# idle-games.sh <runs folder> [minutes]: ends test games of ours that wait for commands nobody sends any more (they block the PC's queue:
# twice on 2026-12-23, 19 and 15 minutes). Only a game that (1) runs from the runs folder, never from playtest, (2) is led by hand
# (autoplay=false in its log), (3) has had no command for so many minutes (default 6). By its id, never by name. One line per game ended.
set -u
R="$1"; M="${2:-6}"; now=$(date +%s); want="$(cygpath -w "$R")"
powershell -NoProfile -Command "Get-Process gullfjord -ErrorAction SilentlyContinue | Where-Object { \$_.Path -and \$_.Path.StartsWith('$want') -and \$_.Path -notlike '*\\playtest\\*' } | ForEach-Object { \"\$(\$_.Id)|\$([DateTimeOffset]::new(\$_.StartTime).ToUnixTimeSeconds())|\$(\$_.Path)\" }" | tr -d '\r' | while IFS='|' read -r id began path; do
  rel="${path#"$want"}"; top="$(printf '%s' "$rel" | tr '\\' '/' | cut -d/ -f2)"; [ -n "$top" ] || continue
  f=""; for x in "$R/$top"/*/play.pid; do [ -f "$x" ] && [ "$(tr -dc '0-9' < "$x" 2>/dev/null)" = "$id" ] && { [ -z "$f" ] || [ "$x" -nt "$f" ]; } && f="$x"; done # the newest that names it
  [ -n "$f" ] || continue
  d="$(dirname "$f")"; [ -f "$d/ctl/cmd.txt" ] && [ -f "$d/play.out.txt" ] || continue
  head -c 60000 "$d/play.out.txt" | tr -d '\0' | grep -q "autoplay=false" || continue
  last=$(stat -c %Y "$d/ctl/cmd.txt"); born=$(stat -c %Y "$f"); [ "$last" -lt "$born" ] && last=$born
  # Windows gives numbers out again: an old play.pid may name a new game (2026-12-24: four running games ended so). Only a file written when
  # this very game began (up to 3 minutes after) speaks of it
  [ "$born" -ge $((began - 5)) ] && [ "$born" -le $((began + 180)) ] || continue
  idle=$(( (now - last) / 60 )); [ "$idle" -ge "$M" ] || continue
  powershell -NoProfile -Command "\$p = Get-Process -Id $id -ErrorAction SilentlyContinue; if(\$p -and \$p.Path -eq '$path'){ Stop-Process -Id $id -Confirm:\$false; 'ended' }" | grep -q ended && echo "$(date '+%F %T') ended an idle game: $top/$(basename "$d") pid=$id idle=${idle}min"
done
