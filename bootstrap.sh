#!/usr/bin/env bash
#
# Installs the dotfiles from the GitHub repo:
#
#   curl -sL https://raw.githubusercontent.com/arkdot/dotfiles/refs/heads/main/bootstrap.sh | bash
#
# When piped into bash, the script itself is read from stdin. User input is
# therefore read from /dev/tty, and everything runs in `main`, called on the
# last line, so that nothing is executed before the whole script is downloaded.

set -e

# Where the repo is cloned. Can be changed with:
#   curl -sL .../bootstrap.sh | DOTFILES_DIR=~/somewhere bash
DOTFILES_DIR=${DOTFILES_DIR:-$HOME/.dotfiles}

red=$(tput setaf 1)
green=$(tput setaf 2)
yellow=$(tput setaf 3)
bold=$(tput bold)
reset=$(tput sgr0)

has_command() {
    command -v "$@" &> /dev/null
}

title() {
    echo "${bold}==> $1${reset}"
    echo
}

main() {
    echo -e "${red}!!! WARNING !!!${reset}"
    echo -e "${red}Existing configuration files will be moved to ~/.dotfiles-backup${reset}"
    echo -e "${yellow}Press enter key to continue...${reset}"
    read -r < /dev/tty

    # Links point into the repo: clone it to a fixed place, not the current directory
    if [ -e "$DOTFILES_DIR" ]; then
        echo -e "${red}${DOTFILES_DIR} already exists.${reset}"
        echo "Update it with git, then run ${DOTFILES_DIR}/install.sh"
        exit 1
    fi

    title "Cloning the repo to ${DOTFILES_DIR}"
    git clone https://github.com/arkdot/dotfiles.git "$DOTFILES_DIR"
    cd "$DOTFILES_DIR"

    # Installs uv if necessary
    if ! has_command "uv"; then
        title "Installing uv"
        curl -LsSf https://astral.sh/uv/install.sh | sh -s -- -q --no-modify-path
        PATH="${HOME}/.local/bin:${PATH}"
    fi

    # Installs cargo (rust toolchain) if necessary
    if ! has_command "cargo" && [ ! -x "${HOME}/.cargo/bin/cargo" ]; then
        title "Installing cargo"
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -q -y --no-modify-path
    fi

    # Reads input (e.g. sudo password) from the terminal, not from this script
    ./install.sh < /dev/tty

    echo -e "${green}All done!. For the changes to take effect, run: source ~/.zshrc or source ~/.bashrc.${reset}"
}

main "$@"
