if has_command "eza"; then
    # Self-contained: no alias is defined in terms of another one.
    alias ls="eza --color=auto --group-directories-first"
    alias ll="eza --color=auto --group-directories-first --long -g --icons=always"
    alias tree="eza --color=auto --group-directories-first --long -g --icons=always --tree"
fi
