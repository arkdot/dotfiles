# Arkdot Dotfiles

## Local installation

```
git clone https://github.com/arkdot/dotfiles
cd /path/to/dotfiles
./install.sh        # -n: dry run, -x: remove the links
```

`install.sh` installs the third-party tools listed in `Brewfile` with
[Homebrew](https://brew.sh), then links the files from `home/` into `$HOME`
with [GNU Stow](https://www.gnu.org/software/stow/).

## Links

`home/` is a stow package mirroring `$HOME`. Files are linked one by one
(`--no-folding`): directories are created, never linked, so files written by
applications do not end up in the repo.

Files in the way of a link are moved to `~/.dotfiles-backup/<date>/`.
Re-running `install.sh` removes links to files deleted from the repo.

## Third-party tools

Homebrew is installed with the official installer if not present, preferably
to `~/.homebrew`. The installer refuses prefixes longer than the default one
(always the case on macOS), in which case the default prefix is used
(`/opt/homebrew` or `/home/linuxbrew/.linuxbrew`, requires `sudo`).

`Brewfile` lists the formulae and casks to install, installed with
`brew bundle install --no-upgrade` (installed packages are not upgraded: run
`brew upgrade` for that). OS specific packages go in `if OS.mac?` /
`if OS.linux?` blocks. `brew bundle check` shows what is missing.

`uv` and `cargo` are installed by `bootstrap.sh` with their official installers.

## macOS preferences

`macos.sh` sets macOS preferences (keyboard, trackpad, Dock, Finder, firewall...).
It only writes settings that differ, and can be run again at any time:

```
./macos.sh -n   # show what would change
./macos.sh      # apply (asks for sudo for the firewall)
```

Keyboard settings take effect after logging out.

## Installation from the github repo

```
curl -sL https://raw.githubusercontent.com/arkdot/dotfiles/refs/heads/main/bootstrap.sh | bash
```

The repo is cloned to `~/.dotfiles` (set `DOTFILES_DIR` to change it: links
point into the repo, so it must stay where it is). `bootstrap.sh` stops if
the directory already exists.
