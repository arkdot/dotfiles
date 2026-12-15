# Locale: English messages, French formats (dates, currency, paper size, units).
# - Locales are only used if installed (often not the case on Linux servers/containers).
# - LC_ALL is not set: it would override the per-category variables below.
# - LC_CTYPE is unset so it follows LANG: macOS terminals may set it to "UTF-8",
#   which is invalid on Linux and gets forwarded by ssh (SendEnv LC_*).
# - LC_NUMERIC stays English: a decimal comma breaks scripts parsing numbers
#   (e.g. `printf "%.1f" 1.5` fails with LC_NUMERIC=fr_FR.UTF-8).
_locales=$(locale -a 2>/dev/null)
_has_locale() { printf '%s\n' "$_locales" | command grep -qixE "${1}\.utf-?8"; }

unset LC_ALL LC_CTYPE
if _has_locale en_US; then
    export LANG="en_US.UTF-8"
elif _has_locale C; then
    export LANG="C.UTF-8"
fi
export LANGUAGE="en_US:en"

if _has_locale fr_FR; then
    export LC_TIME="fr_FR.UTF-8"
    export LC_MONETARY="fr_FR.UTF-8"
    export LC_PAPER="fr_FR.UTF-8"
    export LC_MEASUREMENT="fr_FR.UTF-8"
fi

unset _locales
unset -f _has_locale

# Additional directories to look for programs
prepend_path_if_exists() { [[ -d "$1" ]] && case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac; }

prepend_path_if_exists $HOME/.cargo/bin
prepend_path_if_exists $HOME/.local/bin
