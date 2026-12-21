#!/usr/bin/env bash
# seed-target.sh <project> <slug> [from-slug]: give a new helper's build folder the compiled engine and libraries of a
# finished one, so its first build takes about a minute and not ten. Copies ~/.cargo/targets/<project>-factory-<from> (default:
# the last one built in) without the incremental data; the game's own crates are built anew because their path differs.
# Only into a folder that is not there yet. Run it before the helper starts, and not while <from> is building.
set -e
P="${1:?project}"; S="${2:?slug}"; T="$HOME/.cargo/targets"; N="$T/$P-factory-$S"
[ -e "$N" ] && { echo "$N is there already"; exit 1; }
O="${3:+$T/$P-factory-$3}"; [ -n "$O" ] || O=$(ls -dt "$T/$P-factory-"* 2>/dev/null | head -1)
[ -d "$O" ] || { echo "no finished build folder to copy from"; exit 1; }
free=$(df -BG "$T" | awk 'NR==2{gsub("G","",$4); print $4}'); [ "$free" -ge 100 ] || { echo "only $free GB free: not copying"; exit 1; }
s=$(date +%s); code=0
MSYS2_ARG_CONV_EXCL='*' robocopy "$(cygpath -w "$O")" "$(cygpath -w "$N")" /E /XD incremental /MT:8 /R:1 /W:1 /NFL /NDL /NJH /NJS /NP >/dev/null || code=$?
[ $code -lt 8 ] || { echo "copy failed ($code)"; exit 1; }
echo "seeded $N from $(basename "$O") in $(( $(date +%s) - s )) s"
