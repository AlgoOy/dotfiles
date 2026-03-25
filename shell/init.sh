#!/usr/bin/env bash

if [ -n "${TMUX_PROJECT_INIT_LOADED:-}" ]; then
    return 0 2>/dev/null || exit 0
fi

TMUX_PROJECT_INIT_LOADED=1

_tmux_project_shell_dir="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib.sh
. "$_tmux_project_shell_dir/lib.sh"
# shellcheck source=tmux-project.sh
. "$_tmux_project_shell_dir/tmux-project.sh"
# shellcheck source=tmux-opencode.sh
. "$_tmux_project_shell_dir/tmux-opencode.sh"

unset _tmux_project_shell_dir
