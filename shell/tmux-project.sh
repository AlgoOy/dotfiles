#!/usr/bin/env bash

if ! command -v _tp_has_command >/dev/null 2>&1; then
    _tmux_project_shell_dir="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
    # shellcheck source=lib.sh
    . "$_tmux_project_shell_dir/lib.sh"
    unset _tmux_project_shell_dir
fi

tmux_project_usage() {
    cat <<'EOF'
Usage:
  pj [open] [--allow-non-git] [--cwd DIR]
  pj kill [--allow-non-git] [--cwd DIR]
  pj name [--allow-non-git] [--cwd DIR]
  pj path [--allow-non-git] [--cwd DIR]
  pj doctor [--with-opencode] [--skip-opencode]
  pj help

Primary commands:
  pj         -> open or switch to the current project's tmux session
  pj kill    -> kill the current project's tmux session (outside tmux only)
  pj name    -> print the current project's tmux session name
  pj path    -> print the directory currently bound to the project session
  pj doctor  -> run workflow readiness checks, including optional oc checks

Verbose aliases:
  tmux-project         -> same as `pj`
  tmux-project kill    -> same as `pj kill`
  tmux-project name    -> same as `pj name`
  tmux-project path    -> same as `pj path`
  tmux-project doctor  -> same as `pj doctor`

Defaults:
  - open is the default action
  - by default the project path is the current git root
  - use --allow-non-git to bind to the current directory instead
  - use doctor --with-opencode for the strict OMO-aware oc readiness check

Examples:
  pj
  pj kill
  pj --allow-non-git
  pj name
  pj doctor --with-opencode
  tmux-project
  tmux-project kill
  tmux-project --allow-non-git
  tmux-project name
  tmux-project doctor --with-opencode

Compatibility shorthand:
  pj -ng   -> allow non-git directories for the current command
  pj -k    -> kill the current project's tmux session
EOF
}

_tp_apply_2pane_layout() {
    _tp_tmux select-layout even-horizontal >/dev/null 2>&1
}

_tp_apply_3pane_layout() {
    local window_target="${1:-.}"

    _tp_tmux select-layout -t "$window_target" main-vertical >/dev/null 2>&1
    _tp_tmux resize-pane -t "$window_target".0 -x 120 >/dev/null 2>&1 || true
}

_tp_apply_4pane_layout() {
    _tp_tmux select-layout tiled >/dev/null 2>&1
}

_tp_relayout() {
    local pane_count

    pane_count="$(_tp_tmux display-message -p '#{window_panes}')"

    case "$pane_count" in
        1)
            ;;
        2)
            _tp_apply_2pane_layout
            ;;
        3)
            _tp_apply_3pane_layout "."
            ;;
        4)
            _tp_apply_4pane_layout
            ;;
    esac
}

_tp_parse_project_options() {
    local allow_non_git_ref="$1"
    local cwd_ref="$2"
    shift 2

    while [ $# -gt 0 ]; do
        case "$1" in
            --allow-non-git)
                printf -v "$allow_non_git_ref" '%s' 1
                ;;
            --cwd)
                shift
                if [ $# -eq 0 ]; then
                    printf '%s\n' '--cwd requires a directory path.' >&2
                    return 1
                fi
                printf -v "$cwd_ref" '%s' "$1"
                ;;
            -h|--help)
                tmux_project_usage
                return 2
                ;;
            *)
                printf 'Unknown option: %s\n' "$1" >&2
                return 1
                ;;
        esac
        shift
    done
}

tmux_project() {
    local subcommand="open"
    local allow_non_git=0
    local cwd="$PWD"
    local context
    local target_dir
    local session_name
    local parse_status

    case "${1:-}" in
        "")
            ;;
        open|kill|name|path|doctor|help)
            subcommand="$1"
            shift
            ;;
        -h|--help)
            tmux_project_usage
            return 0
            ;;
        --*)
            ;;
        *)
            printf 'Unknown subcommand: %s\n' "$1" >&2
            tmux_project_usage >&2
            return 1
            ;;
    esac

    case "$subcommand" in
        help)
            tmux_project_usage
            return 0
            ;;
        doctor)
            tmux_project_doctor "$@"
            return $?
            ;;
    esac

    _tp_parse_project_options allow_non_git cwd "$@"
    parse_status=$?
    if [ "$parse_status" -eq 2 ]; then
        return 0
    fi
    if [ "$parse_status" -ne 0 ]; then
        tmux_project_usage >&2
        return 1
    fi

    context="$(_tp_project_context "$allow_non_git" "$cwd")" || return 1
    target_dir="${context%%$'\n'*}"
    session_name="${context#*$'\n'}"

    case "$subcommand" in
        open)
            _tp_require_command tmux 'tmux-project requires tmux to be installed.' || return 1
            _tp_ensure_session "$target_dir" "$session_name" || return 1
            _tp_focus_session "$session_name"
            ;;
        kill)
            if [ -n "${TMUX:-}" ]; then
                printf '%s\n' 'tmux-project kill must be run outside tmux.' >&2
                return 1
            fi

            _tp_require_command tmux 'tmux-project kill requires tmux to be installed.' || return 1

            if _tp_session_exists "$session_name"; then
                _tp_tmux kill-session -t "$session_name"
                printf 'Killed session: %s\n' "$session_name"
                return 0
            fi

            printf 'Session not found: %s\n' "$session_name" >&2
            return 1
            ;;
        name)
            printf '%s\n' "$session_name"
            ;;
        path)
            printf '%s\n' "$target_dir"
            ;;
        *)
            printf 'Unknown subcommand: %s\n' "$subcommand" >&2
            return 1
            ;;
    esac
}

tmux_project_pane_usage() {
    cat <<'EOF'
Usage:
  pjp [add]
  pjp window
  pjp remove
  pjp help

Primary commands:
  pjp         -> add one pane, up to the 4-pane limit
  pjp window  -> create a new tmux window in the current session
  pjp remove  -> remove the current pane; if last pane, remove window/session

Verbose aliases:
  tmux-project-pane         -> same as `pjp`
  tmux-project-pane window  -> same as `pjp window`
  tmux-project-pane remove  -> same as `pjp remove`

Compatibility shorthand:
  pjp -w   -> create a new tmux window in the current session
  pjp -r   -> remove the current pane; if last pane, remove window/session

Pane rules:
  - 1 pane  -> split into 2 panes
  - 2 panes -> fixed layout: left big, right top, right bottom
  - 3 panes -> 4-pane tiled layout
  - 4 panes -> max, no more panes
EOF
}

tmux_project_pane() {
    local subcommand="add"
    local pane_count
    local window_count
    local session_name

    case "${1:-}" in
        "")
            ;;
        add|window|remove|help)
            subcommand="$1"
            shift
            ;;
        -h|--help)
            tmux_project_pane_usage
            return 0
            ;;
        *)
            printf 'Unknown pane subcommand: %s\n' "$1" >&2
            tmux_project_pane_usage >&2
            return 1
            ;;
    esac

    if [ $# -gt 0 ]; then
        printf '%s\n' 'tmux-project-pane does not accept extra arguments.' >&2
        tmux_project_pane_usage >&2
        return 1
    fi

    case "$subcommand" in
        help)
            tmux_project_pane_usage
            return 0
            ;;
    esac

    if [ -z "${TMUX:-}" ]; then
        printf '%s\n' 'tmux-project-pane must be run inside tmux.' >&2
        return 1
    fi

    pane_count="$(_tp_tmux display-message -p '#{window_panes}')"
    window_count="$(_tp_tmux display-message -p '#{session_windows}')"
    session_name="$(_tp_tmux display-message -p '#S')"

    case "$subcommand" in
        window)
            _tp_tmux new-window
            return $?
            ;;
        remove)
            if [ "$pane_count" -gt 1 ]; then
                _tp_tmux kill-pane
                _tp_relayout
                return $?
            fi

            if [ "$window_count" -gt 1 ]; then
                _tp_tmux kill-window
                return $?
            fi

            _tp_tmux kill-session -t "$session_name"
            return $?
            ;;
        add)
            case "$pane_count" in
                1)
                    _tp_tmux split-window -h
                    _tp_apply_2pane_layout
                    ;;
                2)
                    _tp_tmux select-pane -t :.1
                    _tp_tmux split-window -v
                    _tp_apply_3pane_layout "."
                    ;;
                3)
                    _tp_tmux split-window -v
                    _tp_apply_4pane_layout
                    ;;
                *)
                    _tp_tmux display-message 'Current window already has 4 panes (max).'
                    return 0
                    ;;
            esac
            ;;
    esac
}

pj() {
    local subcommand="open"
    local allow_non_git=0

    case "${1:-}" in
        "")
            tmux_project
            return $?
            ;;
        open|kill|name|path|doctor|help)
            tmux_project "$@"
            return $?
            ;;
        --*)
            tmux_project "$@"
            return $?
            ;;
        -h|--help)
            tmux_project_usage
            return 0
            ;;
    esac

    while [ $# -gt 0 ]; do
        case "$1" in
            -ng)
                allow_non_git=1
                ;;
            -k)
                subcommand="kill"
                ;;
            -h|--help)
                tmux_project_usage
                return 0
                ;;
            *)
                printf 'Unknown pj option: %s\n' "$1" >&2
                tmux_project_usage >&2
                return 1
                ;;
        esac
        shift
    done

    if [ "$allow_non_git" = "1" ]; then
        tmux_project "$subcommand" --allow-non-git
    else
        tmux_project "$subcommand"
    fi
}

pjp() {
    local subcommand="add"

    case "${1:-}" in
        "")
            tmux_project_pane
            return $?
            ;;
        add|window|remove|help)
            tmux_project_pane "$@"
            return $?
            ;;
        -h|--help)
            tmux_project_pane_usage
            return 0
            ;;
    esac

    while [ $# -gt 0 ]; do
        case "$1" in
            -w)
                subcommand="window"
                ;;
            -r)
                subcommand="remove"
                ;;
            -h|--help)
                tmux_project_pane_usage
                return 0
                ;;
            *)
                printf 'Unknown pjp option: %s\n' "$1" >&2
                tmux_project_pane_usage >&2
                return 1
                ;;
        esac
        shift
    done

    tmux_project_pane "$subcommand"
}
