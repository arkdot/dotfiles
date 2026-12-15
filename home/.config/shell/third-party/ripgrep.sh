# ripgrep defaults (smart case, hidden files...) are set in its config file.
# Note: grep is not aliased to rg, their options differ (e.g. -E, -r, -h).
# Only export the path when the file exists: rg errors out on a missing file.
if has_command "rg" && [ -f "$XDG_CONFIG_HOME/ripgrep/config" ]; then
    export RIPGREP_CONFIG_PATH="$XDG_CONFIG_HOME/ripgrep/config"
else
    unset RIPGREP_CONFIG_PATH
fi
