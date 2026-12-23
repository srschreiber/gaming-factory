#!/usr/bin/env bash
# row-issues.sh <project> <owner/repo> [make] : every open row of the queue has an issue "[row N] ..." on GitHub, so that nothing hangs on
# one computer or on a chat. Without "make" it only names the missing ones. Rows that need none (done, dropped) stand in
# ~/.factory/crew/<project>-no-issue.txt, one number a line with the reason.
set -u
P="$1"; R="$2"; DO="${3:-}"; Q="$HOME/.factory/crew/$P.md"; SKIP="$HOME/.factory/crew/$P-no-issue.txt"; touch "$SKIP"
have="$(gh issue list -R "$R" --state all --limit 500 --json title --jq '.[].title')" || { echo "GitHub does not answer: nothing checked"; exit 1; }
missing=0
while IFS= read -r line; do
  n="$(printf '%s' "$line" | sed -E 's/^\| *([0-9]+) *\|.*/\1/')"
  printf '%s\n' "$have" | grep -q "\[row $n\]" && continue
  grep -qE "^$n( |$)" "$SKIP" && continue
  missing=$((missing+1)); what="$(printf '%s' "$line" | tr -d '\r' | awk -F'|' '{gsub(/^ +| +$/,"",$3); print $3}')"
  title="[row $n] $(printf '%s' "$what" | sed -E 's/^LATER(, each promised)?: *//; s/ ?\(creator[^)]*\)//g; s/;.*//' | cut -c1-110)"
  if [ "$DO" = make ]; then
    { printf '%s\n\n' "$what"; printf '%s' "$line" | tr -d '\r' | awk -F'|' '{print "Size: " $4 "\nState: " $5 "\nNeeds rows: " $6 "\nTouches: " $7 "\nMore: " $8}'; printf '\nThe wishes word for word: PROGRESSION.md in the saved state (drafts). The queue: crew/%s.md, row %s.\n' "$P" "$n"; } > "${TMPDIR:-/tmp}/row-issue.md"
    gh issue create -R "$R" --title "$title" --body-file "${TMPDIR:-/tmp}/row-issue.md" --label factory --label factory:suggestion | tail -1
  else echo "no issue: $title"; fi
done < <(grep -aE '^\| *[0-9]+ *\|' "$Q")
echo "rows without an issue: $missing"
