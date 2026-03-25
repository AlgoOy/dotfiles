#!/usr/bin/env bash

_tmux_project_shell_dir="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=init.sh
. "$_tmux_project_shell_dir/init.sh"
unset _tmux_project_shell_dir
