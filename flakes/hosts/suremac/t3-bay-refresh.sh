#!/usr/bin/env bash
# T3 runs setup in the new worktree, not in the canonical project.
set -euo pipefail
project=${T3CODE_PROJECT_ROOT:?}
worktree=${T3CODE_WORKTREE_PATH:-}
# The default script is inherited by unrelated T3 projects too.
if [[ $project != "$HOME/projects/dotfiles" && $project != "$HOME/sureapp" && ${project%/*} != "$HOME/sureapp" ]]; then
  exit 0
fi
repos=()
if [[ -d $project/.jj/repo && -d $project/.git ]]; then
  repos+=("$project")
fi

# In a multi-repo task T3 mirrors the selected repos' relative layout.
# A plain umbrella has children; a Git project has siblings. Never scan
# the canonical directory or follow links to unselected checkouts.
linked_to() {
  [[ ! -L $1 && -f $1/.git && -d $2/.jj/repo ]] &&
    [[ $(git -C "$1" rev-parse --path-format=absolute --git-common-dir) == "$2/.git" ]]
}

task=
if [[ -n $worktree && $worktree != "$project" && ! -L $worktree ]]; then
  if [[ $project == "$HOME/sureapp" ]]; then
    task=$worktree
  elif [[ ${project%/*} == "$HOME/sureapp" && ${worktree##*/} == "${project##*/}" ]] && linked_to "$worktree" "$project"; then
    task=${worktree%/*}
  fi
fi
if [[ -n $task ]]; then
  for checkout in "$task"/*; do
    root=$HOME/sureapp/${checkout##*/}
    if [[ $root != "$project" ]] && linked_to "$checkout" "$root"; then
      repos+=("$root")
    fi
  done
fi
if ((${#repos[@]})); then
  exec bay refresh "${repos[@]}"
fi
