#!/usr/bin/env bash

_tp_has_command() {
    command -v "$1" >/dev/null 2>&1
}

_tp_require_command() {
    local command_name="$1"
    local message="$2"

    if _tp_has_command "$command_name"; then
        return 0
    fi

    printf '%s\n' "$message" >&2
    return 1
}

_tp_resolve_dir() {
    local input="${1:-$PWD}"

    if [ ! -d "$input" ]; then
        printf 'Directory not found: %s\n' "$input" >&2
        return 1
    fi

    (
        CDPATH= cd -- "$input" >/dev/null 2>&1 && pwd
    )
}

_tp_hash() {
    local input="$1"

    if _tp_has_command md5sum; then
        printf '%s' "$input" | md5sum | cut -c1-6
        return 0
    fi

    if _tp_has_command md5; then
        printf '%s' "$input" | md5 | cut -c1-6
        return 0
    fi

    printf '%s\n' 'Need md5sum or md5 installed.' >&2
    return 1
}

_tp_project_dir() {
    local allow_non_git="$1"
    local cwd="${2:-$PWD}"

    if _tp_has_command git && git -C "$cwd" rev-parse --show-toplevel >/dev/null 2>&1; then
        git -C "$cwd" rev-parse --show-toplevel
        return 0
    fi

    if [ "$allow_non_git" = "1" ]; then
        printf '%s\n' "$cwd"
        return 0
    fi

    printf '%s\n' 'Current directory is not inside a git repository.' >&2
    printf '%s\n' 'Use --allow-non-git (or pj -ng) to bind the session to the current directory.' >&2
    return 1
}

_tp_session_name() {
    local dir="$1"
    local base_name
    local path_hash

    base_name="$(basename "$dir")"
    path_hash="$(_tp_hash "$dir")" || return 1
    printf '%s-%s\n' "$base_name" "$path_hash"
}

_tp_project_context() {
    local allow_non_git="$1"
    local requested_cwd="$2"
    local cwd
    local target_dir
    local session_name

    cwd="$(_tp_resolve_dir "$requested_cwd")" || return 1
    target_dir="$(_tp_project_dir "$allow_non_git" "$cwd")" || return 1
    session_name="$(_tp_session_name "$target_dir")" || return 1

    printf '%s\n%s\n' "$target_dir" "$session_name"
}

_tp_tmux() {
    local tmux_bin="${TMUX_PROJECT_TMUX_BIN:-tmux}"

    if [ -n "${TMUX_PROJECT_TMUX_SOCKET:-}" ]; then
        "$tmux_bin" -L "$TMUX_PROJECT_TMUX_SOCKET" "$@"
        return $?
    fi

    "$tmux_bin" "$@"
}

_tp_session_exists() {
    _tp_tmux has-session -t "$1" 2>/dev/null
}

_tp_window_exists() {
    local session_name="$1"
    local window_name="$2"

    _tp_tmux list-windows -t "$session_name" -F '#W' 2>/dev/null | grep -Fx -- "$window_name" >/dev/null 2>&1
}

_tp_ensure_session() {
    local target_dir="$1"
    local session_name="$2"

    if _tp_session_exists "$session_name"; then
        return 0
    fi

    _tp_tmux new-session -ds "$session_name" -c "$target_dir" -n main
}

_tp_focus_session() {
    local session_name="$1"

    if [ -n "${TMUX:-}" ]; then
        _tp_tmux switch-client -t "$session_name"
        return $?
    fi

    _tp_tmux attach-session -t "$session_name"
}

_tp_focus_window() {
    local session_name="$1"
    local window_name="$2"

    _tp_tmux select-window -t "$session_name:$window_name" >/dev/null 2>&1 || return 1

    if [ -n "${TMUX:-}" ]; then
        _tp_tmux switch-client -t "$session_name"
        return $?
    fi

    _tp_tmux attach-session -t "$session_name"
}

_tp_join_shell_words() {
    local output=""
    local word

    for word in "$@"; do
        printf -v output '%s%q ' "$output" "$word"
    done

    printf '%s' "${output% }"
}

_tp_port_in_use() {
    local port="$1"

    if _tp_has_command lsof; then
        lsof -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1
        return $?
    fi

    if _tp_has_command nc; then
        nc -z 127.0.0.1 "$port" >/dev/null 2>&1
        return $?
    fi

    return 1
}

_tp_pick_port() {
    local start_port="${1:-4096}"
    local end_port="${2:-5096}"
    local port="$start_port"

    while [ "$port" -lt "$end_port" ]; do
        if ! _tp_port_in_use "$port"; then
            printf '%s\n' "$port"
            return 0
        fi
        port=$((port + 1))
    done

    printf 'Could not find an available port between %s and %s.\n' "$start_port" "$end_port" >&2
    return 1
}

_tp_doctor_line() {
    local level="$1"
    local label="$2"
    local message="$3"

    printf '[%s] %s: %s\n' "$level" "$label" "$message"
}

_tp_omo_config_candidates() {
    local project_dir="$1"

    printf '%s\n' \
        "$project_dir/.opencode/oh-my-openagent.jsonc" \
        "$project_dir/.opencode/oh-my-openagent.json" \
        "$project_dir/.opencode/oh-my-opencode.jsonc" \
        "$project_dir/.opencode/oh-my-opencode.json"

    if [ -n "${HOME:-}" ]; then
        printf '%s\n' \
            "$HOME/.config/opencode/oh-my-openagent.jsonc" \
            "$HOME/.config/opencode/oh-my-openagent.json" \
            "$HOME/.config/opencode/oh-my-opencode.jsonc" \
            "$HOME/.config/opencode/oh-my-opencode.json"
    fi
}

_tp_omo_existing_config() {
    local project_dir="$1"
    local candidate

    while IFS= read -r candidate; do
        if [ -f "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done < <(_tp_omo_config_candidates "$project_dir")

    return 1
}

_tp_omo_normalized_config() {
    local config_path="$1"

    if [ ! -r "$config_path" ]; then
        return 1
    fi

    LC_ALL=C tr -d '[:space:]' < "$config_path"
}

_tp_omo_tmux_contract_status() {
    local project_dir="$1"
    local config_path=""
    local normalized=""
    local missing_summary=""
    local missing_separator=""
    local key

    if config_path="$(_tp_omo_existing_config "$project_dir")"; then
        :
    else
        printf '\tmissing-config\tNo supported OMO config file was found.\t\n'
        return 1
    fi

    if normalized="$(_tp_omo_normalized_config "$config_path")"; then
        :
    else
        printf '%s\tunreadable-config\tCould not read the detected OMO config file.\t\n' "$config_path"
        return 1
    fi

    if [[ ! "$normalized" =~ \"tmux\":\{ ]]; then
        printf '%s\tmissing-tmux-block\tThe detected OMO config does not define a tmux block.\t\n' "$config_path"
        return 1
    fi

    if [[ ! "$normalized" =~ \"tmux\":\{[^}]*\"enabled\":true ]]; then
        printf '%s\ttmux-disabled\tThe detected OMO config does not enable tmux integration with tmux.enabled=true.\t\n' "$config_path"
        return 1
    fi

    for key in layout main_pane_size main_pane_min_width agent_pane_min_width; do
        if [[ "$normalized" != *"\"$key\":"* ]]; then
            missing_summary="${missing_summary}${missing_separator}${key}"
            missing_separator=,
        fi
    done

    printf '%s\tready\tOMO tmux integration is enabled.\t%s\n' "$config_path" "$missing_summary"
}

_tp_print_omo_setup_hint() {
    local project_dir="$1"
    local candidate

    printf '%s\n' 'Configure OMO tmux integration in one of these files:' >&2
    while IFS= read -r candidate; do
        printf '  - %s\n' "$candidate" >&2
    done < <(_tp_omo_config_candidates "$project_dir")
    printf '%s\n' 'See docs/opencode.md for the expected tmux block.' >&2
}

tmux_project_doctor() {
    local with_opencode=0
    local skip_opencode=0
    local exit_code=0
    local doctor_project_dir=""
    local omo_report=""
    local omo_config_path=""
    local omo_state=""
    local omo_message=""
    local omo_missing_keys=""

    while [ $# -gt 0 ]; do
        case "$1" in
            --with-opencode)
                with_opencode=1
                ;;
            --skip-opencode)
                skip_opencode=1
                ;;
            -h|--help)
                cat <<'EOF'
Usage:
  tmux-project doctor [--with-opencode] [--skip-opencode]

Checks:
  - core commands: bash, git, tmux
  - hashing support: md5sum or md5
  - optional port probing: lsof or nc
  - optional opencode support when requested or enabled
  - strict OMO tmux integration readiness when --with-opencode is used
EOF
                return 0
                ;;
            *)
                printf 'Unknown doctor option: %s\n' "$1" >&2
                return 1
                ;;
        esac
        shift
    done

    if _tp_has_command git; then
        _tp_doctor_line OK git "$(command -v git)"
    else
        _tp_doctor_line FAIL git 'required for git-root project resolution'
        exit_code=1
    fi

    if _tp_has_command bash; then
        _tp_doctor_line OK bash "$(command -v bash)"
    else
        _tp_doctor_line FAIL bash 'required because public commands run with bash'
        exit_code=1
    fi

    if _tp_has_command tmux; then
        _tp_doctor_line OK tmux "$(command -v tmux)"
    else
        _tp_doctor_line FAIL tmux 'required for the core workflow'
        exit_code=1
    fi

    if _tp_has_command md5sum; then
        _tp_doctor_line OK hash 'md5sum'
    elif _tp_has_command md5; then
        _tp_doctor_line OK hash 'md5'
    else
        _tp_doctor_line FAIL hash 'need md5sum or md5 for stable session names'
        exit_code=1
    fi

    if _tp_has_command lsof; then
        _tp_doctor_line OK port-probe 'lsof'
    elif _tp_has_command nc; then
        _tp_doctor_line OK port-probe 'nc'
    else
        _tp_doctor_line WARN port-probe 'auto port detection is less reliable without lsof or nc'
    fi

    if [ "$skip_opencode" = "1" ]; then
        :
    elif [ "$with_opencode" = "1" ]; then
        if _tp_has_command opencode; then
            _tp_doctor_line OK opencode "$(command -v opencode)"
            doctor_project_dir="$(_tp_project_dir 1 "$PWD")" || doctor_project_dir="$PWD"
            if omo_report="$(_tp_omo_tmux_contract_status "$doctor_project_dir")"; then
                :
            fi
            IFS=$'\t' read -r omo_config_path omo_state omo_message omo_missing_keys <<< "$omo_report"

            if [ "$omo_state" = "ready" ]; then
                _tp_doctor_line OK omo-config "$omo_config_path"
                _tp_doctor_line OK omo-tmux "$omo_message"
                if [ -n "$omo_missing_keys" ]; then
                    _tp_doctor_line WARN omo-layout "recommended keys missing: $omo_missing_keys"
                else
                    _tp_doctor_line OK omo-layout 'recommended tmux tuning keys detected'
                fi
            else
                _tp_doctor_line FAIL omo-config "${omo_config_path:-No supported OMO config file was found.}"
                _tp_doctor_line FAIL omo-tmux "${omo_message:-OMO tmux integration is not ready.}"
                exit_code=1
            fi
        else
            _tp_doctor_line FAIL opencode 'required when you want tmux-opencode / oc'
            exit_code=1
        fi
    else
        if _tp_has_command opencode; then
            _tp_doctor_line OK opencode "$(command -v opencode)"
            doctor_project_dir="$(_tp_project_dir 1 "$PWD")" || doctor_project_dir="$PWD"
            if omo_report="$(_tp_omo_tmux_contract_status "$doctor_project_dir")"; then
                :
            fi
            IFS=$'\t' read -r omo_config_path omo_state omo_message omo_missing_keys <<< "$omo_report"

            if [ "$omo_state" = "ready" ]; then
                _tp_doctor_line OK omo-config "$omo_config_path"
                _tp_doctor_line OK omo-tmux "$omo_message"
                if [ -n "$omo_missing_keys" ]; then
                    _tp_doctor_line WARN omo-layout "recommended keys missing: $omo_missing_keys"
                fi
            else
                _tp_doctor_line WARN omo-config "${omo_config_path:-No supported OMO config file was found.}"
                _tp_doctor_line WARN omo-tmux "${omo_message:-OMO tmux integration is not ready.}"
            fi
        else
            _tp_doctor_line WARN opencode 'optional; install it only if you want the AI window workflow'
        fi
    fi

    return "$exit_code"
}
