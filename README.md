# Arkdot Dotfiles

## Local installation

```
git clone https://github.com/arkdot/dotfiles
cd /path/to/dotfiles
./install.py
```

`install.py` symlinks the files from `home/` into `$HOME`, then installs the
third-party tools listed in `packages.json` with [Homebrew](https://brew.sh).

## Third-party tools

Homebrew is installed with the official installer if not present, preferably
to `~/.homebrew`. The installer refuses prefixes longer than the default one
(always the case on macOS), in which case the default prefix is used
(`/opt/homebrew` or `/home/linuxbrew/.linuxbrew`, requires `sudo`).

`packages.json` lists the formulae and casks to install, for all systems
(`common`) and per system (`darwin`, `linux`):

```json
{
  "common": {
    "formulae": ["bat", { "name": "ripgrep", "executable": "rg" }],
    "casks": []
  },
  "darwin": { "formulae": [], "casks": ["alacritty"] },
  "linux": { "formulae": [], "casks": [] }
}
```

A package is skipped if its executable (the package name unless `executable`
is given) is already available on the system. Packages without an executable
(e.g. zsh plugins) use `"executable": null`: they are skipped if Homebrew
reports them as installed.

`uv` and `cargo` are installed by `bootstrap.sh` with their official installers.

## Installation from the github repo

```
curl -sL https://raw.githubusercontent.com/arkdot/dotfiles/refs/heads/main/bootstrap.sh | bash
```
