# Sets up Homebrew environment (PATH, MANPATH, completions...).
# Looks for the user installation first, then for the default prefixes.
for _brew_prefix in "$HOME/.homebrew" /opt/homebrew /home/linuxbrew/.linuxbrew; do
    if [ -x "$_brew_prefix/bin/brew" ]; then
        eval "$("$_brew_prefix/bin/brew" shellenv)"
        break
    fi
done
unset _brew_prefix
