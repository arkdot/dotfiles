# zsh options (see 001-options.bash for bash).

setopt auto_cd              # type a directory name to cd into it
setopt auto_pushd           # cd pushes the old directory onto the stack (cd -<Tab> to list it)
setopt pushd_ignore_dups    # no duplicates in the directory stack
setopt pushd_silent         # do not print the directory stack after pushd/popd
setopt interactive_comments # allow comments (#) on the interactive command line
