#!/usr/bin/env bash
# One price check: fetch the house, publish Data.lua to the branch "data" when Blizzard has a new
# snapshot, and the log to the branch "status". Needs the env the workflow sets.
set -uo pipefail
repo_url="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
export LAST_STAMP
LAST_STAMP=$(curl -fsSL "https://raw.githubusercontent.com/${GITHUB_REPOSITORY}/data/Data.lua.stamp" || true)
export OUT="${RUNNER_TEMP}/Data.lua"
log="${RUNNER_TEMP}/fetch.log"
python3 tools/fetch_prices.py > "$log" 2>&1
code=$?
cat "$log"

publish() { # branch, message, files...
  local branch=$1 msg=$2; shift 2
  local dir="${RUNNER_TEMP}/pub-${branch}"
  rm -rf "$dir" && mkdir -p "$dir"
  cp "$@" "$dir/"
  (cd "$dir" && git init -q -b "$branch" && git add -A &&
    git -c user.name="muufo-ah" -c user.email="muufo-ah@users.noreply.github.com" commit -q -m "$msg" &&
    git push -q --force "$repo_url" "$branch")
}

if [ $code -eq 0 ] && ! grep -q '^unchanged$' "$log"; then
  # the price history: Data.lua goes out without it when this fails
  HIST_DIR="${GITHUB_WORKSPACE}/.history" python3 tools/history.py >> "$log" 2>&1 || echo "history failed" >> "$log"
  tail -1 "$log"
  publish data "Prices $(cat "${OUT}.stamp")" "$OUT" "${OUT}.stamp"
fi
# the status branch: after a failure, after new prices, and otherwise every 15th check
if [ $code -ne 0 ] || ! grep -q '^unchanged$' "$log" || [ $(( ${ITER:-0} % 15 )) -eq 0 ]; then
  { date -u +"%Y-%m-%dT%H:%M:%SZ"; echo "outcome: $([ $code -eq 0 ] && echo success || echo failure)"; cat "$log"; } > "${RUNNER_TEMP}/status.txt"
  publish status "Status" "${RUNNER_TEMP}/status.txt"
fi
exit 0
