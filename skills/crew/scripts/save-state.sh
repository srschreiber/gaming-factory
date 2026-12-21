#!/usr/bin/env bash
# save-state.sh <project> [memory_dir]: copy everything a new PC needs to pick up the work into the game's own
# private repo (worktree ~/.factory/wt/<project>-state on branch factory/state, folder factory-state/) and push.
# Text only: queue, duties, plans, memory, RESUME.md, per-issue STATE.md / verdicts / PR texts, which worktree is on which branch.
# No exes, logs or pictures: runs make those again. Also pushes every factory/* worktree branch that is ahead (never force).
set -e
P="${1:?project}"; MEM="${2:-$SAVE_STATE_MEMORY}"
F="$HOME/.factory"; W="$F/wt/$P-state"; D="$W/factory-state"
[ -d "$W" ] || { echo "no $W: git worktree add $W -b factory/state origin/<default branch> first"; exit 1; }
rm -rf "$D"; mkdir -p "$D/queue" "$D/plans" "$D/memory" "$D/runs"
cp "$F/crew/$P"* "$D/queue/" 2>/dev/null || true; rm -f "$D/queue/"*.bak
cp "$F/crew/"*.sh "$D/queue/" 2>/dev/null || true
[ -d "$F/runs/$P/drafts" ] && cp -r "$F/runs/$P/drafts/." "$D/plans/"
[ -n "$MEM" ] && [ -d "$MEM" ] && cp "$MEM/"*.md "$D/memory/" 2>/dev/null || true
[ -f "$F/factory.json" ] && cp "$F/factory.json" "$D/"
[ -f "$F/crew/RESUME.md" ] && cp "$F/crew/RESUME.md" "$D/"
[ -f "$F/crew/promo.json" ] && cp "$F/crew/promo.json" "$D/queue/"
for d in "$F/runs/$P/"*/; do n=$(basename "$d"); for f in STATE.md verdicts.md verdicts.json pr.md evidence.md report.md; do
  [ -f "$d$f" ] && { mkdir -p "$D/runs/$n"; cp "$d$f" "$D/runs/$n/"; }; done; done
for w in "$F/wt/$P"-*; do [ "$w" = "$W" ] && continue; b=$(git -C "$w" branch --show-current 2>/dev/null) || continue
  echo "$(basename "$w") | $b | $(git -C "$w" log -1 --format='%h %s')"
  case "$b" in factory/*) [ -n "$(git -C "$w" log --oneline "@{u}..HEAD" 2>/dev/null || echo new)" ] && git -C "$w" push -q -u origin "$b" 2>/dev/null || true;; esac
done > "$D/worktrees.txt"
# work not committed yet goes up too: a snapshot of every changed worktree as branch backup/<worktree> (nobody's files are touched;
# get it back: git restore --source origin/backup/<worktree> -- <path>). Never forced: each snapshot has the one before as a parent.
for w in "$F/wt/$P"-*; do [ "$w" = "$W" ] && continue; n=$(basename "$w")
  [ -n "$(git -C "$w" status --porcelain 2>/dev/null | head -1)" ] || continue
  bash "$(dirname "$0")/snapshot.sh" "$n=$w" >/dev/null 2>&1 || true
  git -C "$w" push -q origin "refs/backup/$n:refs/heads/backup/$n" 2>/dev/null && echo "$n" >> "$D/backups.txt" || true
done
cd "$W"; git -c core.safecrlf=false add -A factory-state 2>/dev/null
if git diff --cached --quiet; then echo "state: nothing new"; exit 0; fi
git -c user.name="${SAVE_STATE_NAME:-factory}" -c user.email="${SAVE_STATE_EMAIL:-factory@users.noreply.github.com}" commit -q -m "Factory state $(date '+%Y-%m-%d %H:%M')"
git push -q -u origin factory/state 2>/dev/null; echo "state: saved $(git log -1 --format=%h)"
