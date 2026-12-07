#!/usr/bin/env bash
# Prints, in one call, what a worker reads before touching code, instead of one
# tool call per file:
#   - each task or step file given
#   - the stack, architecture, conventions and risks sections of definition.md
#   - the project-memory.md entries and the codebase map
#   - an index of the ADRs (file, status, decision): open one only if it applies
#   - the body of every skill on the files' **Skills** lines plus --with ones, once
#   - the last commits outside workflow/ and the files they touched
#
# Usage: workflow/context.sh [file ...] [--with skill-a,skill-b]
#   no file   project context only, plus the --with skills
set -uo pipefail

origin="$PWD"
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
root="$PWD"

files=()
skills=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --with) shift; IFS=', ' read -r -a more <<< "${1:-}"; skills+=(${more[@]+"${more[@]}"}) ;;
    *) files+=("$1") ;;
  esac
  shift
done

section() { printf '\n=== %s ===\n' "$1"; }

# Path as given, relative to the project root when it lies inside it.
for i in ${files[@]+"${!files[@]}"}; do
  f="${files[$i]}"
  [[ "$f" == /* || -e "$f" ]] || f="$origin/$f"
  [[ "$f" == /* ]] || f="$root/$f"
  files[$i]="${f#"$root"/}"
done

for f in ${files[@]+"${files[@]}"}; do
  section "$f"
  if [[ -f "$f" ]]; then
    cat "$f"
    line="$(grep -m1 '^\*\*Skills:\*\*' "$f" || true)"
    while read -r name; do
      [[ -n "$name" ]] && skills+=("$name")
    done < <(grep -oE '`[a-z0-9-]+`' <<< "$line" | tr -d '`')
  else
    echo "(not found)"
  fi
done

section "workflow/definition.md (stack, architecture, conventions, risks)"
def=workflow/definition.md
if [[ ! -f "$def" ]] || ! grep -q '^## ' "$def"; then
  echo "(not defined yet: infer from the code; the user runs discover to define it)"
else
  picked="$(awk '
    /^\*\*Project:\*\*/ { print; next }
    /^## / { h = tolower($0); keep = (h ~ /stack|architecture|convention|risk|constraint/) }
    keep' "$def")"
  if [[ -n "$picked" ]]; then echo "$picked"; else head -n 120 "$def"; fi
fi

section "workflow/project-memory.md"
entries="$(grep -E '^- ' workflow/project-memory.md 2>/dev/null || true)"
echo "${entries:-(no entries)}"

section "workflow/codebase-map.md"
map="$(grep -vE '^(>|# |_.*_$)' workflow/codebase-map.md 2>/dev/null | awk 'NF || prev { print } { prev = NF }')"
if grep -qE '^- ' <<< "$map"; then
  echo "$map"
else
  echo "(empty: fill it in when you learn where things live)"
fi

section "workflow/decisions/ (open an ADR only if it applies)"
adrs=0
for f in workflow/decisions/[0-9]*.md; do
  [[ -f "$f" ]] || continue
  adrs=1
  status="$(grep -m1 '^\*\*Status:\*\*' "$f" | sed -E 's/^\*\*Status:\*\* *//; s/`//g')"
  decision="$(awk '/^## Decision/ { on = 1; next } on && /^## / { exit } on && NF { sub(/^> */, ""); print; exit }' "$f")"
  echo "- $(basename "$f") [${status:-?}] ${decision:-}"
done
[[ $adrs == 1 ]] || echo "(none)"

seen=" "
for name in ${skills[@]+"${skills[@]}"}; do
  [[ -n "$name" && "$seen" != *" $name "* ]] || continue
  seen+="$name "
  path=""
  for dir in .claude/skills .agents/skills; do
    [[ -f "$dir/$name/SKILL.md" ]] && { path="$dir/$name/SKILL.md"; break; }
  done
  section "skill: $name"
  if [[ -n "$path" ]]; then
    awk 'NR == 1 && /^---$/ { fm = 1; next } fm && /^---$/ { fm = 0; next } !fm' "$path"
  else
    echo "(not in this project: load it by name if your harness has it, else continue without it and say so)"
  fi
done

if git rev-parse --verify -q HEAD >/dev/null 2>&1; then
  section "last commits (outside workflow/)"
  git log -3 --format='%h %s' --name-only -- . ':(exclude)workflow' | awk 'NF' | head -n 30
fi
