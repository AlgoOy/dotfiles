#!/usr/bin/env bash
set -euo pipefail

_tmux_project_root="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=../shell/init.sh
. "$_tmux_project_root/shell/init.sh"

install_usage() {
    cat <<'EOF'
Usage:
  bootstrap/install.sh [options]

Options:
  --prefix DIR            Symlink public commands into DIR (default: ~/.local/bin)
  --activate-shell        Append a PATH block to your shell profile
  --shell-file FILE       Override the shell profile path used by --activate-shell
  --activate-tmux         Append absolute tmux bindings to your tmux config
  --tmux-file FILE        Override the tmux config path used by --activate-tmux
  --skip-opencode-check   Skip optional oc/OMO readiness checks during install
  --dry-run               Print actions without changing files
  --yes                   Non-interactive mode
  -h, --help              Show this help
EOF
}

command_path_conflicts() {
    local name="$1"
    local source_path="$2"
    local resolved_path

    resolved_path="$(type -P "$name" 2>/dev/null || true)"

    if [ -z "$resolved_path" ]; then
        return 1
    fi

    case "$resolved_path" in
        "$source_path"|"$prefix/$name")
            return 1
            ;;
    esac

    printf 'Skipped alias %s: command already resolves to %s\n' "$name" "$resolved_path" >&2
    return 0
}

pick_shell_file() {
    if [ -n "${SHELL:-}" ] && [ "$(basename -- "$SHELL")" = "zsh" ]; then
        printf '%s/.zshrc\n' "$HOME"
        return 0
    fi

    if [ -n "${SHELL:-}" ] && [ "$(basename -- "$SHELL")" = "bash" ]; then
        if [ -e "$HOME/.bashrc" ] || [ ! -e "$HOME/.bash_profile" ]; then
            printf '%s/.bashrc\n' "$HOME"
            return 0
        fi

        printf '%s/.bash_profile\n' "$HOME"
        return 0
    fi

    if [ -e "$HOME/.zshrc" ]; then
        printf '%s/.zshrc\n' "$HOME"
        return 0
    fi

    printf '%s/.bashrc\n' "$HOME"
}

run_cmd() {
    if [ "$dry_run" = "1" ]; then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi

    "$@"
}

append_block_if_missing() {
    local file_path="$1"
    local begin_marker="$2"
    local block_content="$3"

    if [ ! -e "$file_path" ]; then
        run_cmd touch "$file_path"
    fi

    if grep -Fq -- "$begin_marker" "$file_path" 2>/dev/null; then
        printf 'Already configured: %s\n' "$file_path"
        return 0
    fi

    if [ "$dry_run" = "1" ]; then
        printf '[dry-run] append managed block to %s\n' "$file_path"
        return 0
    fi

    {
        if [ -s "$file_path" ]; then
            printf '\n'
        fi
        printf '%s\n' "$block_content"
    } >>"$file_path"

    printf 'Updated: %s\n' "$file_path"
}

link_public_command() {
    local name="$1"
    local source_path="$_tmux_project_root/bin/$name"
    local dest_path="$prefix/$name"

    if [ -L "$dest_path" ]; then
        run_cmd ln -sfn "$source_path" "$dest_path"
        printf 'Linked: %s -> %s\n' "$dest_path" "$source_path"
        return 0
    fi

    if [ -e "$dest_path" ]; then
        printf 'Skipped existing file: %s\n' "$dest_path" >&2
        return 1
    fi

    run_cmd ln -s "$source_path" "$dest_path"
    printf 'Linked: %s -> %s\n' "$dest_path" "$source_path"
}

prefix="${HOME}/.local/bin"
activate_shell=0
shell_file=""
activate_tmux=0
tmux_file="${HOME}/.tmux.conf"
skip_opencode_check=0
dry_run=0
assume_yes=0
link_failures=0
alias_skips_count=0
alias_skips_summary=""

while [ $# -gt 0 ]; do
    case "$1" in
        --prefix)
            shift
            if [ $# -eq 0 ]; then
                printf '%s\n' '--prefix requires a directory.' >&2
                exit 1
            fi
            prefix="$1"
            ;;
        --activate-shell)
            activate_shell=1
            ;;
        --shell-file)
            shift
            if [ $# -eq 0 ]; then
                printf '%s\n' '--shell-file requires a path.' >&2
                exit 1
            fi
            shell_file="$1"
            ;;
        --activate-tmux)
            activate_tmux=1
            ;;
        --tmux-file)
            shift
            if [ $# -eq 0 ]; then
                printf '%s\n' '--tmux-file requires a path.' >&2
                exit 1
            fi
            tmux_file="$1"
            ;;
        --skip-opencode-check)
            skip_opencode_check=1
            ;;
        --dry-run)
            dry_run=1
            ;;
        --yes)
            assume_yes=1
            ;;
        -h|--help)
            install_usage
            exit 0
            ;;
        *)
            printf 'Unknown install option: %s\n' "$1" >&2
            install_usage >&2
            exit 1
            ;;
    esac
    shift
done

if [ -z "$shell_file" ]; then
    shell_file="$(pick_shell_file)"
fi

if [ "$assume_yes" != "1" ] && [ "$dry_run" != "1" ]; then
    printf 'Install developer productivity dotfiles from %s? [y/N] ' "$_tmux_project_root"
    read -r answer
    case "$answer" in
        y|Y|yes|YES)
            ;;
        *)
            printf '%s\n' 'Aborted.'
            exit 1
            ;;
    esac
fi

run_cmd mkdir -p "$prefix"

for command_name in tmux-project tmux-project-pane tmux-opencode; do
    if ! link_public_command "$command_name"; then
        link_failures=1
    fi
done

for command_name in pj pjp oc; do
    if command_path_conflicts "$command_name" "$_tmux_project_root/bin/$command_name"; then
        alias_skips_count=$((alias_skips_count + 1))
        if [ -n "$alias_skips_summary" ]; then
            alias_skips_summary="$alias_skips_summary $command_name"
        else
            alias_skips_summary="$command_name"
        fi
        continue
    fi

    if ! link_public_command "$command_name"; then
        link_failures=1
    fi
done

if [ "$activate_shell" = "1" ]; then
    shell_block=$(cat <<EOF
# >>> developer productivity dotfiles >>>
export PATH="$prefix:\$PATH"
# <<< developer productivity dotfiles <<<
EOF
)
    append_block_if_missing "$shell_file" '# >>> developer productivity dotfiles >>>' "$shell_block"
fi

if [ "$activate_tmux" = "1" ]; then
    tmux_block=$(cat <<EOF
# >>> developer productivity dotfiles >>>
bind-key P run-shell "$prefix/tmux-project"
bind-key W run-shell "$prefix/tmux-project-pane window"
bind-key O run-shell "$prefix/tmux-opencode"
bind-key + run-shell "$prefix/tmux-project-pane"
bind-key - run-shell "$prefix/tmux-project-pane remove"
# <<< developer productivity dotfiles <<<
EOF
)
    append_block_if_missing "$tmux_file" '# >>> developer productivity dotfiles >>>' "$tmux_block"
fi

printf '\n%s\n' 'Running dependency checks...'

set +e
if [ "$skip_opencode_check" = "1" ]; then
    tmux_project doctor --skip-opencode
else
    tmux_project doctor
fi
doctor_status=$?
set -e

if [ "$link_failures" -ne 0 ]; then
    printf '%s\n' 'Some command symlinks were skipped because files already existed at the target paths.' >&2
fi

if [ "$alias_skips_count" -gt 0 ]; then
    printf 'Short aliases skipped due to command conflicts: %s\n' "$alias_skips_summary" >&2
    printf '%s\n' 'Use the verbose commands, or free those command names and re-run install if you want the short aliases.' >&2
fi

if [[ ":$PATH:" != *":$prefix:"* ]]; then
    printf 'PATH note: %s is not in your current PATH. Open a new shell or add it manually.\n' "$prefix"
fi

printf '\nNext steps:\n'
if [ "$alias_skips_count" -eq 0 ]; then
    printf '  1. Run: pj doctor\n'
    printf '  2. Run: pj doctor --with-opencode\n'
    printf '  3. Run: cd /path/to/your/repo && pj\n'
    printf '  4. Inside tmux, run: pjp\n'
    printf '  5. Optional after the strict doctor passes: oc\n'
else
    printf '  1. Run: tmux-project doctor\n'
    printf '  2. Run: tmux-project doctor --with-opencode\n'
    printf '  3. Run: cd /path/to/your/repo && tmux-project\n'
    printf '  4. Inside tmux, run: tmux-project-pane\n'
    printf '  5. Optional after the strict doctor passes: tmux-opencode\n'
fi

if [ "$doctor_status" -ne 0 ]; then
    exit "$doctor_status"
fi

if [ "$link_failures" -ne 0 ]; then
    exit 1
fi
