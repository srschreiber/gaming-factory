# snapshot.sh <name>=<worktree>...: keeps everything in these folders, saved or not, as a commit under refs/backup/<name>.
# It touches neither the files nor the branch nor the index of whoever works there. Get it back: git restore --source refs/backup/<name> -- <path>

for p in "$@"; do n=${p%%=*}; w=${p#*=}; [ -d "$w" ] || { echo "$n: no folder"; continue; }
  i=$(mktemp -u); ref=refs/backup/$n; old=$(git -C "$w" rev-parse -q --verify $ref); head=$(git -C "$w" rev-parse HEAD)
  cp "$(git -C "$w" rev-parse --absolute-git-dir)/index" "$i" 2>/dev/null
  GIT_INDEX_FILE="$i" git -C "$w" add -A 2>/dev/null; t=$(GIT_INDEX_FILE="$i" git -C "$w" write-tree)
  if [ -n "$t" ] && [ "$t" != "$(git -C "$w" rev-parse -q --verify "${old:-$head}^{tree}")" ]; then
    c=$(git -C "$w" -c user.name=snapshot -c user.email=snapshot@localhost commit-tree "$t" -p "$head" ${old:+-p $old} -m "snapshot $(date '+%F %H:%M')") && git -C "$w" update-ref $ref "$c" && echo "$n: $(git -C "$w" diff --shortstat "$head" "$c")"
  else echo "$n: nothing new"; fi
done
