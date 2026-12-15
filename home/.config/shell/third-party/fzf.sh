prepend_path_if_exists $HOME/.fzf/bin

if has_command "fzf"; then
    # Requires fd, bat, and eza to be installed
    if command -v fd >/dev/null && command -v bat >/dev/null && command -v eza >/dev/null; then
        show_file_or_dir_preview="if [ -d {} ]; then eza --tree --color=always {} | head -200; else bat -n --color=always --line-range :500 {}; fi"

        # Default source when fzf is run without input (also used by CTRL-T below).
        export FZF_DEFAULT_COMMAND="fd --hidden --strip-cwd-prefix --exclude .git"

        # No preview in FZF_DEFAULT_OPTS: it applies to every fzf call, including those
        # that do not list files (CTRL-R, zoxide...). Previews are set per widget instead.
        export FZF_ALT_C_COMMAND="fd --type=d --hidden --strip-cwd-prefix --exclude .git"
        export FZF_ALT_C_OPTS="--preview 'eza --tree --color=always {} | head -200'"
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
        export FZF_CTRL_T_OPTS="--preview '$show_file_or_dir_preview'"

        # Use fd (https://github.com/sharkdp/fd) for listing path candidates.
        # - The first argument to the function ($1) is the base path to start traversal
        # - See the source code (completion.{bash,zsh}) for the details.
        _fzf_compgen_path() {
            fd --hidden --follow --exclude ".git" . "$1"
        }

        # Use fd to generate the list for directory completion
        _fzf_compgen_dir() {
            fd --type d --hidden --follow --exclude ".git" . "$1"
        }

        _fzf_comprun() {
            local command="$1"
            shift

            case "${command}" in
                cd) fzf --preview 'eza --tree --color=always {} | head -200' "$@" ;;
                export | unset) fzf --preview "eval 'echo \$'{}" "$@" ;;
                ssh) fzf --preview 'dig {}' "$@" ;;
                *) fzf --preview "${show_file_or_dir_preview}" "$@" ;;
            esac
        }
    fi

    # `[[ -v VAR ]]` is not supported by bash 3.2 (macOS /bin/bash)
    if shell_is_zsh; then
        source <(fzf --zsh)
    elif shell_is_bash; then
        eval "$(fzf --bash)"
    fi
fi
