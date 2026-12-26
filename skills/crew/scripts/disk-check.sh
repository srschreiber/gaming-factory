#!/usr/bin/env bash
# disk-check.sh <project>: free space on the drive of ~/.cargo/targets. Below 60 GB: list the factory build caches
# (<project>-factory-*) not built in for 24 h (finished or parked work; worktrees stay, so their age is the sign); --clean deletes those
# (build caches only, the factory made them and rebuilds them; never other projects' targets, never evidence or saves).
P="${1:?project}"; T="$HOME/.cargo/targets"; free=$(df -BG "$T" | awk 'NR==2{gsub("G","",$4); print $4}')
echo "free: ${free} GB"; [ "$free" -ge 60 ] && [ "$2" != "--clean" ] && exit 0
for d in "$T/$P-factory-"*; do [ -d "$d" ] || continue; s=${d##*/$P-factory-}
  [ -n "$(find "$d" -maxdepth 1 -newermt "-24 hours" -print -quit)" ] && continue
  echo "stale: $d"; [ "$2" = "--clean" ] && rm -rf "$d"; done
