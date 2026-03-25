#!/usr/bin/env bash
set -euo pipefail

_tmux_project_root="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=../shell/init.sh
. "$_tmux_project_root/shell/init.sh"

tmux_project doctor "$@"
