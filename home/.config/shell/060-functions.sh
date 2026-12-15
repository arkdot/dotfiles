# Move files/directories to trash.
#
# Uses, in order of preference:
#   - the $TRASH directory, if set,
#   - the system trash command (macOS 15+, `gio` on Linux desktops),
#   - ~/.Trash or $XDG_DATA_HOME/Trash/files.
# In a trash directory, files are renamed (name.1, name.2...) on name collision.
trash() {
    if [[ $# -lt 1 ]]; then
        echo "usage: trash SOURCE..." >&2
        return 1
    fi

    local trash_dir="${TRASH:-}"
    if [[ -z $trash_dir ]]; then
        if [[ -x /usr/bin/trash ]]; then
            /usr/bin/trash "$@"
            return
        elif command -v gio > /dev/null; then
            gio trash -- "$@"
            return
        elif [[ -d $HOME/.Trash ]]; then
            trash_dir="$HOME/.Trash"
        else
            trash_dir="${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files"
        fi
    fi
    mkdir -p "$trash_dir" || return 1

    local src name dest n rc=0
    for src in "$@"; do
        if [[ ! -e $src && ! -L $src ]]; then
            echo "trash: $src: no such file or directory" >&2
            rc=1
            continue
        fi
        name=$(basename -- "$src")
        dest="$trash_dir/$name"
        n=1
        while [[ -e $dest || -L $dest ]]; do
            dest="$trash_dir/$name.$n"
            n=$((n + 1))
        done
        mv -- "$src" "$dest" || rc=1
    done
    return $rc
}

# Base function to create a tarball from a directory.
# Args:
#     - source
#     - compress
__mktar() {
    local src=$1
    local compress=$2
    local bname=$(basename $src)
    local tarname="$bname.tar"
    local taropts="cvf"

    [[ $compress = true ]] && taropts="cvzf" && tarname="$tarname.gz"
    COPYFILE_DISABLE=1 tar $taropts $tarname -C $(dirname $src) $bname
}

# Create a tarball of a directory.
mktar() {
    [[ $# -ne 1 ]] && echo "usage: mktar SOURCE" && return 1
    __mktar $1 false
}

# Create a gzipped tarball of a directory.
mktarz() {
    [[ $# -ne 1 ]] && echo "usage: mktarz SOURCE" && return 1
    __mktar $1 true
}

# Create a directory which name is prefixed by the date.
mkdate() {
    [[ $# -ne 1 ]] && echo "usage: mkdate SUFFIX" && return 1
    local thedate=`date +%y%m%d`
    echo "${thedate}_$1"
    mkdir ${thedate}_$1
}

has_command() {
    if command -v "$1" > /dev/null; then
        return 0
    fi
    return 1
}

shell_is_zsh() {
    if [[ -n ${ZSH_NAME} ]]; then
        return 0
    fi
    return 1
}

shell_is_bash() {
    if [[ -n ${BASH} ]]; then
        return 0
    fi
    return 1
}

os_is_darwin() {
    if [[ "$OSTYPE" = darwin* ]]; then
        return 0
    fi
    return 1
}

os_is_linux() {
    if [[ "$OSTYPE" = linux* ]]; then
        return 0
    fi
    return 1
}

prepend_path_if_exists() { [[ -d "$1" ]] && case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac; }

prepend_path() { case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac; }
