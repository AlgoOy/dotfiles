#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BASH_BIN="${BASH:-bash}"
SYSTEM_PATH="/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/usr/local/sbin:/opt/homebrew/bin:/opt/homebrew/sbin"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-smoke.XXXXXX" 2>/dev/null || mktemp -d)"
FAILURES=0
PASSES=0

cleanup() {
    rm -rf "$TMP_ROOT"
}

trap cleanup EXIT HUP INT TERM

log_pass() {
    PASSES=$((PASSES + 1))
    printf 'PASS %s\n' "$1"
}

log_fail() {
    FAILURES=$((FAILURES + 1))
    printf 'FAIL %s\n' "$1" >&2
}

run_case() {
    local case_name="$1"
    shift

    if "$@"; then
        log_pass "$case_name"
    else
        log_fail "$case_name"
    fi
}

assert_contains() {
    local file_path="$1"
    local needle="$2"

    grep -F -- "$needle" "$file_path" >/dev/null 2>&1
}

assert_not_exists() {
    [ ! -e "$1" ]
}

new_case_dir() {
    local case_name="$1"
    local case_dir="$TMP_ROOT/$case_name"

    mkdir -p "$case_dir"
    printf '%s\n' "$case_dir"
}

create_fake_commands() {
    local fakebin="$1"

    mkdir -p "$fakebin"

    cat > "$fakebin/opencode" <<'EOF'
#!/usr/bin/env bash
set -eu

if [ -n "${FAKE_OPENCODE_LOG:-}" ]; then
    printf 'PORT=%s ARGS=%s\n' "${OPENCODE_PORT:-}" "$*" >> "$FAKE_OPENCODE_LOG"
fi

exit 0
EOF

    cat > "$fakebin/tmux" <<'EOF'
#!/usr/bin/env bash
set -eu

state_dir="${FAKE_TMUX_STATE_DIR:?}"
log_file="${FAKE_TMUX_LOG:?}"

mkdir -p "$state_dir"
printf '%s\n' "$*" >> "$log_file"

if [ "${1:-}" = "-L" ]; then
    shift 2
fi

command_name="${1:-}"
if [ -n "$command_name" ]; then
    shift
fi

case "$command_name" in
    has-session)
        session=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -t)
                    shift
                    session="${1:-}"
                    ;;
            esac
            shift || true
        done
        [ -f "$state_dir/$session.windows" ]
        ;;
    new-session)
        session=""
        window="main"
        while [ $# -gt 0 ]; do
            case "$1" in
                -ds|-s)
                    shift
                    session="${1:-}"
                    ;;
                -d)
                    ;;
                -c)
                    shift
                    ;;
                -n)
                    shift
                    window="${1:-}"
                    ;;
            esac
            shift || true
        done
        [ -n "$session" ] || exit 1
        printf '%s\n' "$window" > "$state_dir/$session.windows"
        ;;
    list-windows)
        session=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -t)
                    shift
                    session="${1:-}"
                    ;;
                -F)
                    shift
                    ;;
            esac
            shift || true
        done
        [ -f "$state_dir/$session.windows" ] || exit 1
        cat "$state_dir/$session.windows"
        ;;
    new-window)
        session=""
        window=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -t)
                    shift
                    session="${1:-}"
                    session="${session%:}"
                    ;;
                -n)
                    shift
                    window="${1:-}"
                    ;;
                -c)
                    shift
                    ;;
                -d)
                    ;;
            esac
            shift || true
        done
        [ -n "$session" ] || exit 1
        [ -n "$window" ] || exit 1
        if ! grep -Fx -- "$window" "$state_dir/$session.windows" >/dev/null 2>&1; then
            printf '%s\n' "$window" >> "$state_dir/$session.windows"
        fi
        ;;
    select-window)
        session_window=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -t)
                    shift
                    session_window="${1:-}"
                    ;;
            esac
            shift || true
        done
        session="${session_window%%:*}"
        window="${session_window#*:}"
        grep -Fx -- "$window" "$state_dir/$session.windows" >/dev/null 2>&1
        ;;
    send-keys)
        target=""
        payload=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -t)
                    shift
                    target="${1:-}"
                    ;;
                -l)
                    shift
                    payload="${1:-}"
                    ;;
                *)
                    if [ -z "$payload" ]; then
                        payload="$1"
                    fi
                    ;;
            esac
            shift || true
        done
        printf '%s\t%s\n' "$target" "$payload" >> "$state_dir/send-keys.log"
        ;;
    attach-session|switch-client)
        exit 0
        ;;
    kill-session)
        session=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -t)
                    shift
                    session="${1:-}"
                    ;;
            esac
            shift || true
        done
        rm -f "$state_dir/$session.windows"
        ;;
    kill-window)
        session_window=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -t)
                    shift
                    session_window="${1:-}"
                    ;;
            esac
            shift || true
        done
        session="${session_window%%:*}"
        window="${session_window#*:}"
        if [ -f "$state_dir/$session.windows" ]; then
            grep -Fvx -- "$window" "$state_dir/$session.windows" > "$state_dir/$session.windows.tmp" || true
            mv "$state_dir/$session.windows.tmp" "$state_dir/$session.windows"
        fi
        ;;
    kill-server)
        rm -rf "$state_dir"
        mkdir -p "$state_dir"
        ;;
    display-message)
        if [ "${1:-}" = "-p" ]; then
            format="${2:-}"
            case "$format" in
                '#{window_panes}')
                    printf '%s\n' "${FAKE_TMUX_WINDOW_PANES:-1}"
                    ;;
                '#{session_windows}')
                    printf '%s\n' "${FAKE_TMUX_SESSION_WINDOWS:-1}"
                    ;;
                '#S')
                    printf '%s\n' "${FAKE_TMUX_SESSION_NAME:-fake-session}"
                    ;;
                *)
                    exit 1
                    ;;
            esac
        else
            printf '%s\n' "$*" >> "$state_dir/display-message.log"
        fi
        ;;
    "")
        exit 1
        ;;
    *)
        printf 'Unsupported fake tmux command: %s\n' "$command_name" >&2
        exit 1
        ;;
esac
EOF

    chmod +x "$fakebin/opencode" "$fakebin/tmux"
}

test_shell_syntax() {
    "$BASH_BIN" -n \
        "$ROOT_DIR/bootstrap/install.sh" \
        "$ROOT_DIR/bootstrap/doctor.sh" \
        "$ROOT_DIR/shell/lib.sh" \
        "$ROOT_DIR/shell/tmux-project.sh" \
        "$ROOT_DIR/shell/tmux-opencode.sh" \
        "$ROOT_DIR/shell/init.sh" \
        "$ROOT_DIR/bin/pj" \
        "$ROOT_DIR/bin/pjp" \
        "$ROOT_DIR/bin/oc" \
        "$ROOT_DIR/bin/tmux-project" \
        "$ROOT_DIR/bin/tmux-project-pane" \
        "$ROOT_DIR/bin/tmux-opencode"
}

test_short_command_help_uses_short_names() {
    local dir
    local pj_out
    local pjp_out
    local oc_out

    dir="$(new_case_dir short-command-help-uses-short-names)"
    pj_out="$dir/pj.out"
    pjp_out="$dir/pjp.out"
    oc_out="$dir/oc.out"

    "$BASH_BIN" "$ROOT_DIR/bin/pj" -h >"$pj_out"
    "$BASH_BIN" "$ROOT_DIR/bin/pjp" -h >"$pjp_out"
    "$BASH_BIN" "$ROOT_DIR/bin/oc" -h >"$oc_out"

    assert_contains "$pj_out" 'pj [open]' &&
    assert_contains "$pj_out" 'Primary commands:' &&
    assert_contains "$pj_out" "pj kill    -> kill the current project's tmux session (outside tmux only)" &&
    assert_contains "$pj_out" 'Verbose aliases:' &&
    assert_contains "$pj_out" 'tmux-project         -> same as `pj`' &&
    assert_contains "$pj_out" 'Compatibility shorthand:' &&
    assert_contains "$pj_out" 'pj -ng   -> allow non-git directories for the current command' &&
    assert_contains "$pj_out" "pj -k    -> kill the current project's tmux session" &&
    assert_contains "$pjp_out" 'pjp [add]' &&
    assert_contains "$pjp_out" 'Primary commands:' &&
    assert_contains "$pjp_out" 'tmux-project-pane         -> same as `pjp`' &&
    assert_contains "$pjp_out" 'pjp -w   -> create a new tmux window in the current session' &&
    assert_contains "$pjp_out" 'pjp -r   -> remove the current pane; if last pane, remove window/session' &&
    assert_contains "$oc_out" 'oc [--allow-non-git]' &&
    assert_contains "$oc_out" 'Primary command:' &&
    assert_contains "$oc_out" 'tmux-opencode  -> same as `oc`'
}

test_install_dry_run() {
    local dir
    local fakebin
    local home_dir
    local out_file
    local err_file

    dir="$(new_case_dir install-dry-run)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir"
    create_fake_commands "$fakebin"

    PATH="$fakebin:$SYSTEM_PATH" \
    HOME="$home_dir" \
    FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
    FAKE_TMUX_LOG="$dir/tmux.log" \
    "$BASH_BIN" "$ROOT_DIR/bootstrap/install.sh" \
        --yes \
        --dry-run \
        --prefix "$dir/install-bin" \
        --activate-shell \
        --shell-file "$home_dir/shellrc" \
        --activate-tmux \
        --tmux-file "$home_dir/tmux.conf" \
        >"$out_file" 2>"$err_file"

    assert_contains "$out_file" 'Running dependency checks...' &&
    assert_contains "$out_file" 'Optional after the strict doctor passes: oc' &&
    assert_contains "$out_file" '[WARN] omo-config' &&
    assert_not_exists "$home_dir/shellrc" &&
    assert_not_exists "$home_dir/tmux.conf"
}

test_doctor_warns_without_omo() {
    local dir
    local fakebin
    local home_dir
    local repo_dir
    local out_file
    local err_file

    dir="$(new_case_dir doctor-warns-without-omo)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    repo_dir="$dir/repo"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir" "$repo_dir"
    create_fake_commands "$fakebin"
    git -C "$repo_dir" init >/dev/null

    (
        cd "$repo_dir"
        PATH="$fakebin:$SYSTEM_PATH" \
        HOME="$home_dir" \
        FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
        FAKE_TMUX_LOG="$dir/tmux.log" \
        "$BASH_BIN" "$ROOT_DIR/bin/pj" doctor >"$out_file" 2>"$err_file"
    )

    assert_contains "$out_file" '[OK] opencode' &&
    assert_contains "$out_file" '[WARN] omo-config' &&
    assert_contains "$out_file" '[WARN] omo-tmux'
}

test_strict_doctor_fails_without_omo() {
    local dir
    local fakebin
    local home_dir
    local repo_dir
    local out_file
    local err_file
    local command_rc

    dir="$(new_case_dir strict-doctor-fails-without-omo)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    repo_dir="$dir/repo"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir" "$repo_dir"
    create_fake_commands "$fakebin"
    git -C "$repo_dir" init >/dev/null

    set +e
    (
        cd "$repo_dir"
        PATH="$fakebin:$SYSTEM_PATH" \
        HOME="$home_dir" \
        FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
        FAKE_TMUX_LOG="$dir/tmux.log" \
        "$BASH_BIN" "$ROOT_DIR/bin/pj" doctor --with-opencode >"$out_file" 2>"$err_file"
    )
    command_rc=$?
    set -e

    [ "$command_rc" -ne 0 ] &&
    assert_contains "$out_file" '[FAIL] omo-config' &&
    assert_contains "$out_file" '[FAIL] omo-tmux'
}

test_strict_doctor_passes_with_minimal_omo() {
    local dir
    local fakebin
    local home_dir
    local repo_dir
    local out_file
    local err_file

    dir="$(new_case_dir strict-doctor-passes-with-minimal-omo)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    repo_dir="$dir/repo"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir" "$repo_dir/.opencode"
    create_fake_commands "$fakebin"
    git -C "$repo_dir" init >/dev/null

    cat > "$repo_dir/.opencode/oh-my-openagent.json" <<'EOF'
{
  "tmux": {
    "enabled": true
  }
}
EOF

    (
        cd "$repo_dir"
        PATH="$fakebin:$SYSTEM_PATH" \
        HOME="$home_dir" \
        FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
        FAKE_TMUX_LOG="$dir/tmux.log" \
        "$BASH_BIN" "$ROOT_DIR/bin/pj" doctor --with-opencode >"$out_file" 2>"$err_file"
    )

    assert_contains "$out_file" '[OK] omo-config' &&
    assert_contains "$out_file" '[OK] omo-tmux' &&
    assert_contains "$out_file" '[WARN] omo-layout'
}

test_strict_doctor_prefers_global_jsonc_over_json() {
    local dir
    local fakebin
    local home_dir
    local repo_dir
    local out_file
    local err_file

    dir="$(new_case_dir strict-doctor-prefers-global-jsonc-over-json)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    repo_dir="$dir/repo"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir/.config/opencode" "$repo_dir"
    create_fake_commands "$fakebin"
    git -C "$repo_dir" init >/dev/null

    cat > "$home_dir/.config/opencode/oh-my-opencode.json" <<'EOF'
{
  "tmux": {
    "enabled": false
  }
}
EOF

    cat > "$home_dir/.config/opencode/oh-my-opencode.jsonc" <<'EOF'
{
  "tmux": {
    "enabled": true
  }
}
EOF

    (
        cd "$repo_dir"
        PATH="$fakebin:$SYSTEM_PATH" \
        HOME="$home_dir" \
        FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
        FAKE_TMUX_LOG="$dir/tmux.log" \
        "$BASH_BIN" "$ROOT_DIR/bin/pj" doctor --with-opencode >"$out_file" 2>"$err_file"
    )

    assert_contains "$out_file" "[OK] omo-config: $home_dir/.config/opencode/oh-my-opencode.jsonc" &&
    assert_contains "$out_file" '[OK] omo-tmux' &&
    assert_contains "$out_file" '[WARN] omo-layout'
}

test_oc_fails_before_tmux_without_omo() {
    local dir
    local fakebin
    local home_dir
    local repo_dir
    local out_file
    local err_file
    local command_rc

    dir="$(new_case_dir oc-fails-before-tmux-without-omo)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    repo_dir="$dir/repo"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir" "$repo_dir"
    create_fake_commands "$fakebin"
    git -C "$repo_dir" init >/dev/null

    set +e
    PATH="$fakebin:$SYSTEM_PATH" \
    HOME="$home_dir" \
    FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
    FAKE_TMUX_LOG="$dir/tmux.log" \
    "$BASH_BIN" "$ROOT_DIR/bin/oc" --cwd "$repo_dir" >"$out_file" 2>"$err_file"
    command_rc=$?
    set -e

    [ "$command_rc" -ne 0 ] &&
    assert_contains "$err_file" 'require OMO tmux integration' &&
    assert_not_exists "$dir/tmux.log"
}

test_oc_launches_with_ready_omo() {
    local dir
    local fakebin
    local home_dir
    local repo_dir
    local out_file
    local err_file

    dir="$(new_case_dir oc-launches-with-ready-omo)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    repo_dir="$dir/repo"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir" "$repo_dir/.opencode"
    create_fake_commands "$fakebin"
    git -C "$repo_dir" init >/dev/null

    cat > "$repo_dir/.opencode/oh-my-openagent.json" <<'EOF'
{
  "tmux": {
    "enabled": true,
    "layout": "main-vertical",
    "main_pane_size": 60,
    "main_pane_min_width": 120,
    "agent_pane_min_width": 40
  }
}
EOF

    PATH="$fakebin:$SYSTEM_PATH" \
    HOME="$home_dir" \
    FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
    FAKE_TMUX_LOG="$dir/tmux.log" \
    "$BASH_BIN" "$ROOT_DIR/bin/oc" --cwd "$repo_dir" --window-name ai --port 4097 -- --model test-model >"$out_file" 2>"$err_file"

    assert_contains "$dir/tmux.log" 'new-session' &&
    assert_contains "$dir/tmux.log" 'new-window' &&
    assert_contains "$dir/tmux-state/send-keys.log" 'OPENCODE_PORT=4097' &&
    assert_contains "$dir/tmux-state/send-keys.log" 'opencode --port 4097' &&
    assert_contains "$dir/tmux-state/send-keys.log" '--model test-model'
}

test_pjp_refuses_fifth_pane() {
    local dir
    local fakebin
    local home_dir
    local out_file
    local err_file
    local command_rc

    dir="$(new_case_dir pjp-refuses-fifth-pane)"
    fakebin="$dir/fakebin"
    home_dir="$dir/home"
    out_file="$dir/out.txt"
    err_file="$dir/err.txt"

    mkdir -p "$home_dir"
    create_fake_commands "$fakebin"

    set +e
    PATH="$fakebin:$SYSTEM_PATH" \
    HOME="$home_dir" \
    TMUX='fake-client' \
    FAKE_TMUX_STATE_DIR="$dir/tmux-state" \
    FAKE_TMUX_LOG="$dir/tmux.log" \
    FAKE_TMUX_WINDOW_PANES=4 \
    FAKE_TMUX_SESSION_WINDOWS=1 \
    FAKE_TMUX_SESSION_NAME='fake-session' \
    "$BASH_BIN" "$ROOT_DIR/bin/pjp" >"$out_file" 2>"$err_file"
    command_rc=$?
    set -e

    [ "$command_rc" -eq 0 ] &&
    assert_contains "$dir/tmux-state/display-message.log" 'Current window already has 4 panes (max).' &&
    ! grep -F 'split-window' "$dir/tmux.log" >/dev/null 2>&1
}

main() {
    run_case 'shell syntax' test_shell_syntax
    run_case 'short command help uses short names' test_short_command_help_uses_short_names
    run_case 'installer dry-run' test_install_dry_run
    run_case 'doctor warns without OMO' test_doctor_warns_without_omo
    run_case 'strict doctor fails without OMO' test_strict_doctor_fails_without_omo
    run_case 'strict doctor passes with minimal OMO' test_strict_doctor_passes_with_minimal_omo
    run_case 'strict doctor prefers global jsonc over json' test_strict_doctor_prefers_global_jsonc_over_json
    run_case 'oc fails before tmux without OMO' test_oc_fails_before_tmux_without_omo
    run_case 'oc launches with ready OMO' test_oc_launches_with_ready_omo
    run_case 'pjp refuses fifth pane' test_pjp_refuses_fifth_pane

    printf 'Summary: %s passed, %s failed\n' "$PASSES" "$FAILURES"

    if [ "$FAILURES" -ne 0 ]; then
        exit 1
    fi
}

main "$@"
