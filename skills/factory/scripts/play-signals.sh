#!/usr/bin/env bash
# play-signals.sh <game log> [<rules file>]: where did a player get stuck? Costs no tokens but the few lines it prints.
# General signals: refusals of one kind that repeat, searches without a hit, things opened and left again without a result.
# The rules file names the project's own pairs, one per line:  name | regex of a start | regex of the success
set -u
LOG="${1:?game log}"; RULES="${2:-}"
[ -f "$LOG" ] || { echo "no log: $LOG"; exit 2; }
echo "== $LOG"
echo "-- refused three times or more (did the screen say why, and where to get it?)"
grep -E "refused" "$LOG" | grep -oE "reason=[A-Za-z_]+" | sort | uniq -c | sort -rn | awk '$1>=3{printf "  %4d  %s\n",$1,$2}'
echo "-- searched and not found"
# only what was typed to its end: the last of each row of letters
grep -oE 'search q="[^"]+" found=[0-9]+' "$LOG" | awk -F'"' '{q=$2; if (prev!="" && index(q,prev)!=1 && hit==0) print "  " prev; prev=q; hit=($3 ~ /found=0$/)?0:1} END{if(prev!=""&&hit==0)print "  " prev}' | sort | uniq -c | sort -rn | head -8
if [ -n "$RULES" ] && [ -f "$RULES" ]; then
  echo "-- begun and finished"
  while IFS='|' read -r name start ok; do
    name="$(echo $name)"; start="$(echo "$start" | sed 's/^ *//;s/ *$//')"; ok="$(echo "$ok" | sed 's/^ *//;s/ *$//')"
    case "$name" in ''|'#'*) continue;; esac
    s=$(grep -cE "$start" "$LOG"); o=$(grep -cE "$ok" "$LOG"); f=""
    [ "$s" -ge 2 ] && [ $((o * 3)) -lt "$s" ] && f="  <-- STUCK?"
    printf "  %-34s begun %3d  finished %3d%s\n" "$name" "$s" "$o" "$f"
  done < "$RULES"
fi
