#!/usr/bin/env bash

if ! command -v _tp_has_command >/dev/null 2>&1; then
    _tmux_project_shell_dir="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
    # shellcheck source=lib.sh
    . "$_tmux_project_shell_dir/lib.sh"
    unset _tmux_project_shell_dir
fi

tmux_opencode_usage() {
    cat <<'EOF'
Usage:
  oc [--allow-non-git] [--cwd DIR] [--port PORT] [--window-name NAME] [--restart] [--print-port] [--] [opencode args...]

Primary command:
  oc  -> start or focus the OMO-aware opencode workflow for the current project

Verbose alias:
  tmux-opencode  -> same as `oc`

Behavior:
  - uses the same project root and session naming as tmux-project
  - requires OMO tmux integration to be configured and enabled
  - creates or focuses a dedicated tmux window (default: opencode)
  - if the window already exists, it focuses it instead of spawning a duplicate
  - use --restart to recreate the window and relaunch opencode

Readiness:
  - run `pj doctor --with-opencode` before using oc/tmux-opencode
  - see docs/opencode.md for the expected OMO tmux block
EOF
}

tmux_opencode() {
    local allow_non_git=0
    local cwd="$PWD"
    local explicit_port=""
    local window_name="opencode"
    local restart_window=0
    local print_port=0
    local opencode_args=()
    local has_opencode_args=0
    local target_dir
    local session_name
    local selected_port
    local command_string
    local context
    local omo_report=""
    local omo_config_path=""
    local omo_state=""
    local omo_message=""
    local omo_missing_keys=""

    while [ $# -gt 0 ]; do
        case "$1" in
            --allow-non-git)
                allow_non_git=1
                shift
                ;;
            --cwd)
                shift
                if [ $# -eq 0 ]; then
                    printf '%s\n' '--cwd requires a directory path.' >&2
                    return 1
                fi
                cwd="$1"
                shift
                ;;
            --port)
                shift
                if [ $# -eq 0 ]; then
                    printf '%s\n' '--port requires a value.' >&2
                    return 1
                fi
                if [[ ! "$1" =~ ^[0-9]+$ ]] || [ "$1" -lt 1 ] || [ "$1" -gt 65535 ]; then
                    printf '%s\n' '--port must be an integer between 1 and 65535.' >&2
                    return 1
                fi
                explicit_port="$1"
                shift
                ;;
            --window-name)
                shift
                if [ $# -eq 0 ]; then
                    printf '%s\n' '--window-name requires a value.' >&2
                    return 1
                fi
                window_name="$1"
                shift
                ;;
            --restart)
                restart_window=1
                shift
                ;;
            --print-port)
                print_port=1
                shift
                ;;
            -h|--help)
                tmux_opencode_usage
                return 0
                ;;
            --)
                shift
                if [ $# -gt 0 ]; then
                    opencode_args=("$@")
                    has_opencode_args=1
                fi
                break
                ;;
            *)
                if [ $# -gt 0 ]; then
                    opencode_args=("$@")
                    has_opencode_args=1
                fi
                break
                ;;
        esac
    done

    _tp_require_command tmux 'tmux-opencode requires tmux to be installed.' || return 1
    _tp_require_command opencode 'tmux-opencode requires opencode to be installed.' || return 1

    cwd="$(_tp_resolve_dir "$cwd")" || return 1
    context="$(_tp_project_context "$allow_non_git" "$cwd")" || return 1
    target_dir="${context%%$'\n'*}"
    session_name="${context#*$'\n'}"

    if omo_report="$(_tp_omo_tmux_contract_status "$target_dir")"; then
        :
    fi
    IFS=$'\t' read -r omo_config_path omo_state omo_message omo_missing_keys <<< "$omo_report"

    if [ "$omo_state" != "ready" ]; then
        if [ -n "$omo_config_path" ]; then
            printf 'Detected OMO config: %s\n' "$omo_config_path" >&2
        fi
        printf '%s\n' 'oc / tmux-opencode require OMO tmux integration to be configured before launch.' >&2
        printf '%s\n' "${omo_message:-OMO tmux integration is not ready.}" >&2
        _tp_print_omo_setup_hint "$target_dir"
        return 1
    fi

    _tp_ensure_session "$target_dir" "$session_name" || return 1

    if _tp_window_exists "$session_name" "$window_name"; then
        if [ "$restart_window" = "1" ]; then
            _tp_tmux kill-window -t "$session_name:$window_name" || return 1
        else
            if [ "$has_opencode_args" = "1" ]; then
                printf '%s\n' 'Opencode window already exists; use --restart if you want to relaunch with new arguments.' >&2
            fi
            _tp_focus_window "$session_name" "$window_name"
            return $?
        fi
    fi

    if [ -n "$explicit_port" ]; then
        selected_port="$explicit_port"
    else
        selected_port="$(_tp_pick_port)" || return 1
    fi

    _tp_tmux new-window -d -t "$session_name:" -n "$window_name" -c "$target_dir" || return 1

    if [ "$has_opencode_args" = "1" ]; then
        command_string="$(_tp_join_shell_words env OPENCODE_PORT="$selected_port" opencode --port "$selected_port" "${opencode_args[@]}")"
    else
        command_string="$(_tp_join_shell_words env OPENCODE_PORT="$selected_port" opencode --port "$selected_port")"
    fi
    _tp_tmux send-keys -t "$session_name:$window_name" -l "$command_string"
    _tp_tmux send-keys -t "$session_name:$window_name" Enter

    if [ "$print_port" = "1" ]; then
        printf '%s\n' "$selected_port"
    fi

    _tp_focus_window "$session_name" "$window_name"
}

oc() {
    tmux_opencode "$@"
}
