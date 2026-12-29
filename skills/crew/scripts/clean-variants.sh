# clean-variants.sh <project> [minutes=360]: delete old variants of the project's OWN crates and old incremental dirs from its factory build caches (cargo's build/<crate>/<hash> layout). Dependencies stay. Run in the background: takes minutes. A folder made in the last minutes counts as in use even while it is still empty (2026-12-28: an empty new one was deleted under a running build)
cd ~/.cargo/targets || exit 1; P="$1"; M="${2:-360}"; [ -n "$P" ] || { echo "project missing"; exit 1; }; n=0; df -BG /c | tail -1
for p in $P-factory-*/{debug,release}/build/$P $P-factory-*/{debug,release}/build/${P}_*; do [ -d "$p" ] || continue; for v in "$p"/*/; do [ -d "$v" ] && [ -z "$(find "$v" -mmin -$M -print -quit)" ] && rm -rf "$v" && n=$((n+1)); done; done
for d in $P-factory-*/{debug,release}/incremental; do [ -d "$d" ] && find "$d" -mindepth 1 -maxdepth 1 -type d -mmin +$M -exec rm -rf {} +; done
echo "$n variants gone"; df -BG /c | tail -1
