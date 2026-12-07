#!/usr/bin/env bash
# Lists the task or step queue, lowest number first, so no worker is started just
# to find out that an item can't run yet. One line per item:
#   ready        <path>   (fix round)          runnable; "fix round" = task sent back by the reviewer
#   blocked      <path>   <cause>              needs the user: a pending manual task, or a
#                                              ## Blocked note to resolve (delete it to retry)
#   waits        <path>   depends on NN (...)  runnable once NN is finished
#   interrupted  <path>                        left in in-progress/ by a stopped run
#
# ## Blocked is cleared when every manual task it links has Status `done` and every
# "waits for NN" it names is finished; with neither link it waits for the user.
# **Depends:** NN, NN is met when those items are finished: steps in done/, tasks in
# to-review/ or done/. No Depends line means no dependencies.
#
# Usage: workflow/queue.sh tasks|steps
set -uo pipefail

kind="${1:-}"
case "$kind" in
  tasks) finished=(to-review done) ;;
  steps) finished=(done) ;;
  *) echo "usage: workflow/queue.sh tasks|steps" >&2; exit 2 ;;
esac
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
base="workflow/$kind"

# Folder that holds item number NN (todo, in-progress, to-review, done) or "missing".
where() {
  local dir f
  for dir in todo in-progress to-review done; do
    for f in "$base/$dir/$1"-*.md "$base/$dir/$1.md"; do
      [[ -f "$f" ]] && { echo "$dir"; return; }
    done
  done
  echo missing
}

is_finished() {
  local at dir
  at="$(where "$1")"
  for dir in "${finished[@]}"; do
    [[ "$at" == "$dir" ]] && return 0
  done
  return 1
}

# Leading numbers of the words in a line, zero-padded: "03-add-db, 4" -> 03 04.
numbers() {
  local word words=()
  read -r -a words <<< "$(tr ',`*' '   ' <<< "$1")"
  for word in ${words[@]+"${words[@]}"}; do
    [[ "$word" =~ ^([0-9]+) ]] && printf '%02d\n' "$((10#${BASH_REMATCH[1]}))"
  done
}

for f in "$base"/in-progress/*.md; do
  [[ -f "$f" ]] && printf 'interrupted  %s\n' "$f"
done

for f in "$base"/todo/*.md; do
  [[ -f "$f" ]] || continue

  blocked="$(awk '/^## Blocked/ { on = 1; next } on && /^## / { exit } on' "$f")"
  if grep -q '^## Blocked' "$f"; then
    cause=""
    links=0
    for task in $(grep -oE 'workflow/manual-tasks/[A-Za-z0-9._-]+\.md' <<< "$blocked" | sort -u); do
      links=1
      status="$(grep -m1 '^\*\*Status:\*\*' "$task" 2>/dev/null | sed -E 's/^\*\*Status:\*\*//; s/[` ]//g')"
      [[ "$status" == done ]] || { cause="manual task pending: $task"; break; }
    done
    if [[ -z "$cause" ]]; then
      for nn in $(grep -oiE 'waits for [0-9]+' <<< "$blocked" | grep -oE '[0-9]+$'); do
        links=1
        nn="$(printf '%02d' "$((10#$nn))")"
        is_finished "$nn" || { cause="waits for $nn ($(where "$nn"))"; break; }
      done
    fi
    if [[ $links == 0 ]]; then
      cause="needs you: $(awk 'NF' <<< "$blocked" | head -n 1 | cut -c1-120)"
    fi
    if [[ -n "$cause" ]]; then
      printf 'blocked      %s   %s\n' "$f" "$cause"
      continue
    fi
  fi

  waiting=""
  depends="$(grep -m1 '^\*\*Depends:\*\*' "$f" | sed -E 's/^\*\*Depends:\*\*//')"
  for nn in $(numbers "$depends"); do
    is_finished "$nn" || { waiting="depends on $nn ($(where "$nn"))"; break; }
  done
  if [[ -n "$waiting" ]]; then
    printf 'waits        %s   %s\n' "$f" "$waiting"
  elif grep -q '^## Review' "$f"; then
    printf 'ready        %s   (fix round)\n' "$f"
  else
    printf 'ready        %s\n' "$f"
  fi
done
