#!/bin/bash
# pulse.sh watch <project>            run in the background: does the silent chores, and ends as soon as something is due.
#                                     Its end wakes the lead, who does what it says, marks it done and starts it again.
# pulse.sh done <project> <duty>...   marks duties as done
# pulse.sh later <project> <duty> <minutes> "<why>"   puts a due duty off, at most 2 hours. It comes back, and says how often
#                                     it was put off. From the third time on it is done now, or the user hears why not.
# pulse.sh shipped <project> "<what>" <hours>   one more delivery
# pulse.sh list <project>             what is due when
# Duties: <project>-duties.txt, lines "name | every N min/h/shipped | what to do". Chores: <project>-chores.sh, every 10 minutes.
C="$HOME/.factory/crew"; cmd=$1; p=$2; D="$C/$p-duties.txt"; L="$C/$p-done.txt"; Z="$C/$p-later.txt"; SH="$C/$p-shipped.csv"; touch "$L" "$Z"
count() { [ -f "$SH" ] && tail -n +2 "$SH" | grep -c . || echo 0; }
mark() { grep -v "^$1|" "$L" > "$L.new"; echo "$1|$(date +%s)|$(count)" >> "$L.new"; mv "$L.new" "$L"; grep -v "^$1|" "$Z" > "$Z.new"; mv "$Z.new" "$Z"; }
trim() { sed 's/^ *//; s/ *$//'; }
duties() { # prints "left|name|unit|text", left <= 0 = due
  now=$(date +%s); n=$(count)
  while IFS='|' read -r name every text; do
    name=$(echo "$name" | trim); case "$name" in ''|\#*) continue;; esac
    read -r _ num unit <<< "$(echo "$every" | trim)"; IFS='|' read -r _ t c <<< "$(grep "^$name|" "$L")"
    [ -f "$C/$p-every-$name.txt" ] && num=$(tr -dc 0-9 < "$C/$p-every-$name.txt")   # a script may set a nearer time
    case $unit in min) left=$(( (${t:-0} + num*60 - now) / 60 ));; h) left=$(( (${t:-0} + num*3600 - now) / 60 ));; shipped) left=$(( ${c:-0} + num - n ));; *) left=0; text="unknown unit '$unit'";; esac
    text=$(echo "$text" | trim); IFS='|' read -r _ until times since why <<< "$(grep "^$name|" "$Z")"
    if [ "$left" -le 0 ] && [ -n "$until" ]; then
      [ "$until" -gt "$now" ] && left=$(( (until - now + 59) / 60 )) && unit=min
      text="$text  [put off ${times}x since $since: $why]"; [ "$times" -ge 3 ] && text="$text  NO MORE PUTTING OFF: do it now, or tell the user why not"
    fi
    echo "$left|$name|$unit|$text"
  done < "$D"; }
pc() { # work on the PC that stands still and nobody notices
  t=$(powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/skills/factory/scripts/turn.ps1" 2>&1 | tr -d '\r')
  m=$(echo "$t" | sed -n 's/^PAUSED for \([0-9]*\) min.*/\1/p'); w=$(echo "$t" | sed -n 's/^waiting: .* for \([0-9]*\)s.*/\1/p' | sort -n | tail -1)
  [ "${m:-0}" -ge 20 ] && [ "${w:-0}" -ge 900 ] && echo "PC: paused for $m min while work waits: is the user really playing? If unsure, tell them what waits."
  echo "$t" | grep '^running:' | while read -r l; do s=$(echo "$l" | sed -n 's/.* for \([0-9]*\)s.*/\1/p'); [ "${s:-0}" -ge 1500 ] && echo "PC: one job runs for $((s/60)) min, stuck? $l"; done
  [ "${m:-0}" = 0 ] && echo "$t" | grep -q "^running: nothing" && [ "${w:-0}" -ge 180 ] && sleep 20 && powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/skills/factory/scripts/turn.ps1" 2>&1 | grep -q "^running: nothing" && echo "PC: JAM: nothing runs although $(echo "$t" | grep -c "^waiting:") jobs wait. Look at turn.ps1 and turn-lib.ps1 now, everybody stands still."
  [ "${m:-0}" = 0 ] && [ "${w:-0}" -ge 2400 ] && echo "PC: a job waits for $((w/60)) min: $(echo "$t" | grep "for ${w}s" | head -1)"; }
case $cmd in
  done) shift 2; for x in "$@"; do grep -q "^ *$x *|" "$D" && mark "$x" && echo "done: $x" || echo "no such duty: $x"; done;;
  later) m=$4; [ "${m:-999}" -le 120 ] 2>/dev/null || m=120; grep -q "^ *$3 *|" "$D" || { echo "no such duty: $3"; exit 1; }; [ -n "$5" ] || { echo "say why"; exit 1; }
    IFS='|' read -r _ _ times since _ <<< "$(grep "^$3|" "$Z")"; times=$(( ${times:-0} + 1 )); [ $times -gt 3 ] && { echo "put off three times already: do it now, or tell the user why not"; exit 1; }
    grep -v "^$3|" "$Z" > "$Z.new"; echo "$3|$(( $(date +%s) + m*60 ))|$times|${since:-$(date '+%m-%d %H:%M')}|${5//|/ }" >> "$Z.new"; mv "$Z.new" "$Z"; echo "$3: back in $m min (put off ${times}x)";;
  shipped) echo "$(date '+%Y-%m-%d %H:%M'),${3//,/ },$4,," >> "$SH"; echo "shipped: $(count)";;
  list) duties | sort -t'|' -k3,3 -k1,1n | while IFS='|' read -r l n u x; do [ "$u" = shipped ] || u=min; [ "$l" -le 0 ] && echo "DUE       $n: $x" || printf '%-9s %s\n' "$l $u" "$n"; done;;
  watch) i=0; said="$C/$p-pc-said.txt"
    while true; do
      [ $((i % 10)) = 0 ] && [ -f "$C/$p-chores.sh" ] && bash "$C/$p-chores.sh" > "$C/$p-chores.log" 2>&1
      due=$(duties | while IFS='|' read -r l n u x; do [ "$l" -le 0 ] && echo "$n: $x"; done)
      now=$(pc); k=$(echo "$now" | sed 's/[0-9]\+ min/N min/g; s/for [0-9]\+s/for Ns/g'); if [ -n "$now" ] && ! { [ "$(cat "$said" 2>/dev/null)" = "$k" ] && [ -n "$(find "$said" -mmin -20)" ]; }; then echo "$k" > "$said"; due="$due
$now"; fi
      if [ -n "$(echo "$due" | tr -d '[:space:]')" ]; then echo "DUE NOW"; echo "$due" | grep .; echo "Then: pulse.sh done $p <names>, and start pulse.sh watch $p again."; exit 0; fi
      i=$((i+1)); sleep 60
    done;;
esac
