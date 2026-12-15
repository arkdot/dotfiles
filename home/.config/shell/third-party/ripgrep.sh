# ripgrep defaults (smart case, hidden files...) are set in its config file.
# Note: grep is not aliased to rg, their options differ (e.g. -E, -r, -h).
if has_command "rg"; then
    export RIPGREP_CONFIG_PATH="$XDG_CONFIG_HOME/ripgrep/config"
fi
