# zsh plugins installed by Homebrew (or by the system package manager on Linux).
#
# - zsh-autosuggestions: suggests the rest of the command from history (accept with ->).
# - zsh-syntax-highlighting: colors the command line while typing (unknown commands in red).
#
# zsh-syntax-highlighting must be sourced after every other widget is defined:
# this file is named to sort last in third-party/.

_zsh_plugin_dirs=("${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/share}" /usr/share /usr/share/zsh/plugins)

for _plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    for _dir in $_zsh_plugin_dirs; do
        if [[ -f "$_dir/$_plugin/$_plugin.zsh" ]]; then
            source "$_dir/$_plugin/$_plugin.zsh"
            break
        fi
    done
done

unset _zsh_plugin_dirs _plugin _dir
