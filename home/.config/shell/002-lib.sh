# Helper functions used by the other shell fragments (sourced early, once).

has_command() {
    command -v "$1" > /dev/null
}

shell_is_zsh() {
    [[ -n ${ZSH_NAME} ]]
}

shell_is_bash() {
    [[ -n ${BASH} ]]
}

os_is_darwin() {
    [[ "$OSTYPE" = darwin* ]]
}

os_is_linux() {
    [[ "$OSTYPE" = linux* ]]
}

# Adds a directory at the front of PATH, unless it is already there.
prepend_path() { case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac; }

# Same, only if the directory exists.
prepend_path_if_exists() { [[ -d "$1" ]] && prepend_path "$1"; }
