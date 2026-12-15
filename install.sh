#!/usr/bin/env bash
#
# Installs the third-party tools listed in Brewfile, then links the files from
# home/ into $HOME with GNU Stow.
#
# Usage: ./install.sh [-n] [-x]
#
#   -n  dry run: show what would be done, change nothing
#   -x  remove the links (tools are left installed)
#
# Files in the way of a link are moved to ~/.dotfiles-backup/<date>/ first.

set -euo pipefail

DOTFILES_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
PACKAGE=home
HOMEBREW_INSTALLER_URL=https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh
BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

dry_run=false
clean=false
tools_failed=false

usage() {
    sed -n '3,12s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"
}

title() {
    printf '\n\033[1;32m== %s\033[0m\n' "$1"
}

warn() {
    printf '\033[33m%s\033[0m\n' "$1"
}

error() {
    printf '\033[1;31m!! ERROR: %s\033[0m\n' "$1" >&2
}

# Prints the command in a dry run, runs it otherwise.
run() {
    if $dry_run; then
        echo "would run: $*"
    else
        "$@"
    fi
}

# ---------------------------------------------------------------------------
# Homebrew

default_homebrew_prefix() {
    case $(uname -s) in
        Darwin) echo /opt/homebrew ;;
        Linux) echo /home/linuxbrew/.linuxbrew ;;
    esac
}

find_brew() {
    local prefix
    for prefix in "$HOME/.homebrew" "$(default_homebrew_prefix)"; do
        if [ -x "$prefix/bin/brew" ]; then
            echo "$prefix/bin/brew"
            return
        fi
    done
    command -v brew || true
}

# Installs Homebrew to ~/.homebrew if possible. The official installer refuses
# prefixes longer than the default one (always the case on macOS): the default
# prefix is used instead, which requires sudo.
install_homebrew() {
    local user_prefix default prefix
    # The installer resolves symlinks before checking the length
    user_prefix="$(cd "$HOME" && pwd -P)/.homebrew"
    default=$(default_homebrew_prefix)
    if [ -z "$default" ]; then
        error "Homebrew is not supported on $(uname -s)"
        return 1
    fi

    if [ ${#user_prefix} -le ${#default} ]; then
        prefix=$user_prefix
    else
        prefix=$default
        warn "$user_prefix is longer than $default: installing Homebrew to $default"
    fi

    if $dry_run; then
        echo "would install Homebrew to $prefix"
        return
    fi

    # Asks for the password now: the installer does not prompt in non-interactive mode
    if [ "$prefix" != "$user_prefix" ] && [ ! -w "$prefix" ]; then
        warn "Installing Homebrew to $prefix requires sudo"
        sudo -v
    fi

    local installer
    installer=$(curl -fsSL --max-time 30 "$HOMEBREW_INSTALLER_URL")
    NONINTERACTIVE=1 bash -c "$installer" -- --path "$prefix"
}

install_tools() {
    title "Installing tools"

    local brew
    brew=$(find_brew)
    if [ -z "$brew" ]; then
        install_homebrew
        brew=$(find_brew)
    fi

    if [ -z "$brew" ]; then
        # Only happens in a dry run
        echo "would run: brew bundle install --no-upgrade --file $DOTFILES_DIR/Brewfile"
        return
    fi

    eval "$("$brew" shellenv)"

    if $dry_run; then
        brew bundle check --verbose --no-upgrade --file "$DOTFILES_DIR/Brewfile" || true
    else
        # A failed package must not prevent the dotfiles from being linked
        if ! brew bundle install --no-upgrade --file "$DOTFILES_DIR/Brewfile"; then
            tools_failed=true
        fi
    fi
}

# ---------------------------------------------------------------------------
# Links

# Clears the way for stow, which refuses to replace anything it does not own:
#   - absolute links into the repo (made by the former install.py) are removed,
#   - other files and links are moved to $BACKUP_DIR.
make_way() {
    local source rel target link
    while IFS= read -r source; do
        rel=${source#"$DOTFILES_DIR/$PACKAGE/"}
        target="$HOME/$rel"

        if [ -L "$target" ]; then
            link=$(readlink "$target")
            if [[ $link == "$DOTFILES_DIR/$PACKAGE/"* ]]; then
                run rm "$target"
                continue
            fi
            # Already linked by stow
            [ "$target" -ef "$source" ] && continue
        elif [ ! -e "$target" ]; then
            continue
        fi

        warn "$target: in the way, backing it up to $BACKUP_DIR/$rel"
        run mkdir -p "$(dirname "$BACKUP_DIR/$rel")"
        run mv "$target" "$BACKUP_DIR/$rel"
    done < <(find "$DOTFILES_DIR/$PACKAGE" \( -type f -o -type l \))
}

# --no-folding: create real directories, link files only (otherwise stow links
# whole directories, and files created by applications end up in the repo).
stow_cmd() {
    local args=(--dir "$DOTFILES_DIR" --target "$HOME" --no-folding)
    $dry_run && args+=(--simulate)
    stow "${args[@]}" "$@" "$PACKAGE"
}

link_dotfiles() {
    title "Linking dotfiles"
    if ! command -v stow > /dev/null; then
        # Only happens in a dry run, before stow is installed
        echo "would run: stow --no-folding --restow $PACKAGE"
        return
    fi

    make_way
    if $dry_run; then
        # Links removed or moved by make_way are still there: stow would report conflicts
        echo "would run: stow --no-folding --restow $PACKAGE"
    else
        # --restow also removes links to files deleted from the repo
        stow_cmd --restow
    fi
}

unlink_dotfiles() {
    title "Removing links"
    stow_cmd --delete

    # stow leaves the directories it created: remove those left empty, deepest first
    local dir
    while IFS= read -r dir; do
        dir="$HOME/${dir#"$DOTFILES_DIR/$PACKAGE/"}"
        if [ -d "$dir" ] && [ ! -L "$dir" ] && [ -z "$(ls -A "$dir")" ]; then
            run rmdir "$dir"
        fi
    done < <(find "$DOTFILES_DIR/$PACKAGE" -mindepth 1 -type d | sort -r)
}

# ---------------------------------------------------------------------------

main() {
    local opt
    while getopts "nxh" opt; do
        case $opt in
            n) dry_run=true ;;
            x) clean=true ;;
            h) usage; exit 0 ;;
            *) usage >&2; exit 1 ;;
        esac
    done

    if $clean; then
        unlink_dotfiles
    else
        install_tools
        link_dotfiles
    fi

    if $dry_run; then
        printf '\nThis was a dry run: nothing actually happened\n'
    fi

    if $tools_failed; then
        echo
        error "some packages could not be installed (see brew output above)"
        exit 1
    fi
}

main "$@"
