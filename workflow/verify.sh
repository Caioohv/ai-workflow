#!/usr/bin/env bash
# Runs the project's checks and prints a compact result for agents: one line per
# check and, for failures only, the lines that matter (errors, failing tests,
# file:line, summary) instead of the whole log. The full log of each check is kept
# in workflow/.verify/<check>.log: grep it instead of running the check again.
#
# A check that already passed on the same code is not run again and prints
# "ok   <check> (cached)". The key is the content of the working tree (tracked and
# untracked files, minus workflow/ and node_modules/), so committing, moving a task
# file or writing a summary keeps it valid. Narrowed runs (--changed tests, -- args)
# are never cached. Needs git; files git ignores (.env) are not part of the key.
#
# Usage: workflow/verify.sh [--changed] [--force] [check ...] [-- args for the scripts]
#   checks     lint typecheck test build (default: all that exist)
#   --changed  tests only what the uncommitted changes affect (Jest --onlyChanged,
#              Vitest --changed); other runners and checks run in full
#   --force    run every check even if cached (passes are still recorded)
#   -- args    passed to each script, e.g. `workflow/verify.sh test -- src/a.spec.ts`
# Env:   VERIFY_LINES=<n> lines shown per failed check (default 30; VERIFY_TAIL also read)
#        VERIFY_CACHE=0 disables the cache
# Exit:  0 when every check that exists passes (or none exist), 1 otherwise.
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
max_lines="${VERIFY_LINES:-${VERIFY_TAIL:-30}}"
state=workflow/.verify

changed=false
use_cache=true
lookup=true
[[ "${VERIFY_CACHE:-1}" == 0 ]] && use_cache=false
checks=()
extra=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --changed) changed=true ;;
    --force) lookup=false ;;
    --) shift; extra=("$@"); break ;;
    *) checks+=("$1") ;;
  esac
  shift
done
[[ ${#checks[@]} -gt 0 ]] || checks=(lint typecheck test build)

if [[ ! -f package.json ]]; then
  echo "verify: no package.json; no Node checks to run (use the stack's own checks, output trimmed)"
  exit 0
fi
if ! command -v node >/dev/null 2>&1; then
  echo "verify: node not found; cannot read package.json scripts"
  exit 1
fi

if [[ -f pnpm-lock.yaml ]]; then pm=pnpm
elif [[ -f yarn.lock ]]; then pm=yarn
elif [[ -f bun.lockb || -f bun.lock ]]; then pm=bun
else pm=npm
fi

# Resolve each check to "<script>\t<runner>"; skip npm's placeholder test script.
scripts="$(node -e '
  const fs = require("fs");
  const s = JSON.parse(fs.readFileSync("package.json", "utf8")).scripts || {};
  const aliases = { typecheck: ["typecheck", "type-check", "check-types"] };
  for (const check of process.argv.slice(1)) {
    const name = (aliases[check] || [check]).find((n) => s[n]);
    if (!name || (check === "test" && /no test specified/.test(s[name]))) continue;
    const runner = /\bvitest\b/.test(s[name]) ? "vitest" : /\bjest\b/.test(s[name]) ? "jest" : "";
    console.log(name + "\t" + (check === "test" ? runner : ""));
  }
' "${checks[@]}")" || { echo "verify: could not parse package.json"; exit 1; }

if [[ -z "$scripts" ]]; then
  echo "verify: no ${checks[*]} scripts in package.json (no checks yet)"
  exit 0
fi

mkdir -p "$state"
[[ -f "$state/.gitignore" ]] || printf '*\n' > "$state/.gitignore"

# Content key of the working tree: a tree object written from a throwaway copy of
# the index, so the real index and working tree are never touched.
fingerprint() {
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  local index tree
  index="$(mktemp)" && rm -f "$index"
  cp "$(git rev-parse --git-path index)" "$index" 2>/dev/null
  tree="$(
    export GIT_INDEX_FILE="$index"
    git add -A -- . ':(exclude)workflow' ':(exclude,glob)**/node_modules/**' >/dev/null 2>&1 &&
      git rm -r -q -f --cached --ignore-unmatch -- workflow >/dev/null 2>&1 &&
      git write-tree 2>/dev/null
  )"
  rm -f "$index"
  [[ -n "$tree" ]] && echo "$tree"
}

key=""
if $use_cache && [[ ${#extra[@]} -eq 0 ]]; then
  key="$(fingerprint)" || key=""
fi

# Lines worth an agent's attention, and noise that never is.
keep='(error|Error|ERROR|FAIL|[Ff]ailed|✕|✖|×|●|❯|Expected|Received|expected|Assertion|TS[0-9]{4}|warning|[^ ]:[0-9]+(:[0-9]+)?|^[^ ]+\.(ts|tsx|js|jsx|mjs|cjs|vue|svelte|css|scss|json)$)'
noise='(^> |^npm (ERR!|error|warn|notice)|ELIFECYCLE|^error Command failed|^info Visit|ERR_PNPM|node_modules/|node:internal|^ *at [^(]*$)'
summary='^ *(Tests?:|Test Files|Test Suites:|Suites:|Snapshots:|✖ [0-9]+ problems?|Found [0-9]+ errors?|[0-9]+ (passing|failing|pending))'

tmp="$(mktemp)"
trap 'rm -f "$tmp" "$tmp.clean" "$tmp.picked"' EXIT

compact() {
  local raw="$1" clean="$tmp.clean" picked="$tmp.picked"
  sed -E $'s/\x1b\\[[0-9;?]*[A-Za-z]//g' "$raw" | grep -vE '^[[:space:]]*$' | grep -vE "$noise" > "$clean"
  {
    grep -E "$keep" "$clean" | grep -vE "$summary" | awk '!seen[$0]++' | head -n "$max_lines"
    grep -E "$summary" "$clean" | tail -n 4
  } > "$picked"
  if [[ -s "$picked" ]]; then cat "$picked"; else tail -n "$max_lines" "$clean"; fi
}

remember() {
  echo "$key $1" >> "$state/passed"
  tail -n 200 "$state/passed" > "$tmp" && cat "$tmp" > "$state/passed"
}

failed=0
while IFS=$'\t' read -r name runner; do
  args=()
  [[ ${#extra[@]} -gt 0 ]] && args+=("${extra[@]}")
  if $changed && [[ $runner == jest ]]; then args+=(--onlyChanged --passWithNoTests)
  elif $changed && [[ $runner == vitest ]]; then args+=(--changed --passWithNoTests)
  fi
  cacheable=false
  [[ -n "$key" && ${#args[@]} -eq 0 ]] && cacheable=true
  if $cacheable && $lookup && [[ -f "$state/passed" ]] && grep -Fxq -- "$key $name" "$state/passed"; then
    echo "ok   $name (cached)"
    continue
  fi
  cmd=("$pm" run "$name")
  if [[ ${#args[@]} -gt 0 ]]; then
    [[ $pm == npm ]] && cmd+=(--)
    cmd+=("${args[@]}")
  fi
  log="$state/$name.log"
  start=$SECONDS
  if CI=1 FORCE_COLOR=0 NO_COLOR=1 "${cmd[@]}" >"$log" 2>&1 </dev/null; then
    echo "ok   $name ($((SECONDS - start))s)"
    $cacheable && remember "$name"
  else
    failed=1
    echo "FAIL $name ($((SECONDS - start))s):"
    compact "$log"
    echo "     full log: $log"
  fi
done <<< "$scripts"
exit "$failed"
