#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.14"
# dependencies = ["rich", "pydantic"]
# ///

"""Boostraps dotfiles.

Directories will be created, and files will be symlinked.
Homebrew is installed if necessary, then used to install the packages
listed in `packages.json`.
"""

from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
import urllib.request
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator
from rich.console import Console
from rich.prompt import Confirm

# Rich console for logging & prompting
console = Console(stderr=True, highlight=False)

OS = platform.system().lower()  # "darwin" or "linux"

# Paths are relative to this script so it can be run from any directory.
REPO_DIR = Path(__file__).resolve().parent
DOTFILES_DIR = REPO_DIR / "home"
PACKAGES_FILE = REPO_DIR / "packages.json"


# == Homebrew ===========================================================================================

HOMEBREW_INSTALLER_URL = "https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"

# Preferred installation prefix. Home is resolved since the installer resolves symlinks
# before checking the prefix length.
HOMEBREW_USER_PREFIX = Path.home().resolve() / ".homebrew"

# Timeout (seconds) for downloading the Homebrew installer.
DOWNLOAD_TIMEOUT = 30

# Homebrew default prefixes. The installer refuses prefixes longer than these.
HOMEBREW_DEFAULT_PREFIXES = {
    "darwin": Path("/opt/homebrew"),
    "linux": Path("/home/linuxbrew/.linuxbrew"),
}


def find_brew() -> Path | None:
    """Returns the path to the `brew` executable, or None if Homebrew is not installed."""
    candidates = [HOMEBREW_USER_PREFIX]
    if OS in HOMEBREW_DEFAULT_PREFIXES:
        candidates.append(HOMEBREW_DEFAULT_PREFIXES[OS])

    for prefix in candidates:
        brew = prefix / "bin" / "brew"
        if os.access(brew, os.X_OK):
            return brew

    if found := shutil.which("brew"):
        return Path(found)
    return None


def homebrew_prefix() -> Path:
    """Returns the prefix Homebrew should be installed to.

    `~/.homebrew` is used when the official installer accepts it, i.e. when it is not
    longer than the default prefix (never the case on macOS). Otherwise, falls back to
    the default prefix.
    """
    default = HOMEBREW_DEFAULT_PREFIXES[OS]
    if len(str(HOMEBREW_USER_PREFIX)) <= len(str(default)):
        return HOMEBREW_USER_PREFIX
    return default


def install_homebrew(config: Config) -> Path | None:
    """Installs Homebrew using the official installer.

    Returns:
        The path to the `brew` executable, or None on failure (or dry run).
    """
    if OS not in HOMEBREW_DEFAULT_PREFIXES:
        error(f"Homebrew is not supported on {OS!r}")
        return None

    prefix = homebrew_prefix()
    if prefix != HOMEBREW_USER_PREFIX:
        console.print(
            f"[yellow]{HOMEBREW_USER_PREFIX} is longer than the default prefix: "
            f"installing Homebrew to {prefix}"
        )

    console.print(f"[cyan]==> Installing Homebrew to {prefix}")
    if config.dry_run:
        return None

    # The default prefix requires root permissions: ask for the password now, since
    # the installer runs non-interactively and would fail otherwise.
    if prefix != HOMEBREW_USER_PREFIX and not os.access(prefix, os.W_OK):
        console.print(f"[yellow]Installing Homebrew to {prefix} requires sudo")
        if subprocess.run(["sudo", "-v"], check=False).returncode != 0:
            error(f"Cannot get sudo rights to install Homebrew to {prefix}")
            return None

    with tempfile.NamedTemporaryFile(mode="wb", suffix=".sh") as fp:
        try:
            with urllib.request.urlopen(
                HOMEBREW_INSTALLER_URL, timeout=DOWNLOAD_TIMEOUT
            ) as response:
                fp.write(response.read())
        except OSError as exc:  # URLError and timeouts are OSError subclasses
            error(f"Cannot download Homebrew installer: {exc}")
            return None
        fp.flush()

        result = subprocess.run(
            ["bash", fp.name, "--path", str(prefix)],
            env=os.environ | {"NONINTERACTIVE": "1"},
            check=False,
        )

    if result.returncode != 0:
        error("Homebrew installation failed")
        return None
    return prefix / "bin" / "brew"


# == Packages ===========================================================================================


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)


class BrewPackage(StrictModel):
    """A formula or cask, and the executable used to tell whether it is already installed.

    `executable` defaults to the package name. Set it to null for packages without
    an executable (e.g. shell plugins): they are then checked with `brew list`.
    """

    name: str
    executable: str | None
    cask: bool = False  # set from the list the package appears in

    @model_validator(mode="before")
    @classmethod
    def from_string(cls, data):
        if isinstance(data, str):
            data = {"name": data}
        if isinstance(data, dict) and "executable" not in data:
            data = data | {"executable": data["name"]}
        return data


class PackageGroup(StrictModel):
    formulae: list[BrewPackage] = Field(default_factory=list)
    casks: list[BrewPackage] = Field(default_factory=list)

    @field_validator("casks", mode="after")
    @classmethod
    def mark_casks(cls, casks: list[BrewPackage]) -> list[BrewPackage]:
        return [package.model_copy(update={"cask": True}) for package in casks]

    @property
    def packages(self) -> list[BrewPackage]:
        return self.formulae + self.casks


class PackageList(StrictModel):
    """Contents of `packages.json`: packages for all OSes, then OS specific packages."""

    common: PackageGroup = Field(default_factory=PackageGroup)
    darwin: PackageGroup = Field(default_factory=PackageGroup)
    linux: PackageGroup = Field(default_factory=PackageGroup)

    @field_validator("*", mode="before")
    @classmethod
    def none_as_empty(cls, value):
        return {} if value is None else value

    def for_os(self, os_name: str) -> list[BrewPackage]:
        """Returns common and `os_name` specific packages, without duplicates."""
        specific: PackageGroup = getattr(self, os_name, PackageGroup())
        unique = {
            (package.name, package.cask): package
            for package in self.common.packages + specific.packages
        }
        return list(unique.values())


# =======================================================================================================


@dataclass(frozen=True)
class Config:
    dry_run: bool = False
    remove: bool = False
    force: bool = False  # do not ask for confirmation


def fatal_error(msg: str):
    console.print(f"[bold red]!! FATAL ERROR: {msg}")


def error(msg: str):
    console.print(f"[bold red]!! ERROR: {msg}")


def header(msg):
    console.print(f"\n[green]{msg}[/green]")


def parse_command_line() -> Config:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "-n",
        "--dry-run",
        action="store_true",
        help="show what would happen without making changes",
    )
    parser.add_argument(
        "-x",
        "--clean",
        action="store_true",
        help="remove symlinked files and empty directories",
    )
    args = parser.parse_args()
    return Config(dry_run=args.dry_run, remove=args.clean)


def log_added(path: Path):
    console.print(f"[bold green][+][/bold green] {path}")


def log_deleted(path: Path):
    console.print(f"[bold red][-][/bold red] {path}")


def log_modified(path: Path):
    console.print(f"[bold yellow][~][/bold yellow] {path}")


def iter_dotfiles(root: Path, dest_dir: Path) -> Iterator[tuple[Path, Path]]:
    """Iterates over files and directories in the root directory.

    Creates the destination path on the fly.
    """
    return (
        (source, dest_dir / source.relative_to(root))
        for source in root.glob("**/*")
    )


def remove_dotfiles(root: Path, destination: Path, config: Config):
    """Removes links and empty directories created by `symlink_dotfiles`."""
    dry_run = config.dry_run

    # Get deepest path first to be able to remove empty directories
    by_depth = sorted(
        iter_dotfiles(root, destination),
        key=lambda item: len(item[0].parts),
        reverse=True,
    )

    for source_path, dest_path in by_depth:
        if dest_path.is_symlink():
            if dest_path.resolve() == source_path.resolve():
                log_deleted(dest_path)
                if not dry_run:
                    dest_path.unlink()

        # Removes empty directories
        elif dest_path.is_dir() and not list(dest_path.glob("**/*")):
            log_deleted(dest_path)
            if not dry_run:
                dest_path.rmdir()


def prune_dangling_links(root: Path, destination: Path, config: Config):
    """Removes symlinks to files that no longer exist in `root`.

    Such links are left behind when a file is removed or renamed in the repo.
    Only links pointing into `root` are removed, and only directories that exist
    in `root` are scanned (not the whole destination).
    """
    root = root.resolve()
    source_dirs = [root, *(path for path in root.glob("**/*") if path.is_dir())]

    for source_dir in source_dirs:
        dest_dir = destination / source_dir.relative_to(root)
        if not dest_dir.is_dir() or dest_dir.is_symlink():
            continue

        for entry in dest_dir.iterdir():
            if not entry.is_symlink() or entry.exists():
                continue
            target = Path(os.readlink(entry))
            if target.is_absolute() and target.is_relative_to(root):
                log_deleted(entry)
                if not config.dry_run:
                    entry.unlink()


def confirm_update(source: Path, target: Path, config: Config) -> bool:
    """Asks for confirmation before removing and replacing a file or symlink.

    If `config.force` is `False`, asks for user confirmation.
    If `config.dry_run` is `True`, still prints log messages but actually does nothing.

    Returns:
        bool: `True` if the file was confirmed to be destroyed by the user, `False` otherwise
    """
    dry_run = config.dry_run
    destroy = True
    if not dry_run and not config.force:
        destroy = Confirm.ask(f"{target!s}: already exists. Destroy it?")

    if destroy:
        log_modified(target)
        if not dry_run:
            target.unlink()
            target.symlink_to(source.resolve())

    return destroy


def symlink_dotfiles(root: Path, destination: Path, config: Config):
    """Recursively creates directory and links to files from `root` to `destination`."""
    dry_run = config.dry_run

    for source_path, dest_path in iter_dotfiles(root, destination):
        # source_path is a directory: creates destination directory if does not exist
        if source_path.is_dir():
            if dest_path.exists():
                if not dest_path.is_dir():
                    fatal_error(f"{dest_path!s}: expected to be a directory but is not")
            else:
                # log_added(dest_path)
                if not dry_run:
                    dest_path.mkdir()

        # source_path is a file
        else:
            # Remove existing file / updates symbolic link
            if dest_path.exists(follow_symlinks=False):
                if dest_path.is_symlink():
                    if dest_path.resolve() != source_path.resolve():
                        confirm_update(source_path, dest_path, config)
                else:
                    confirm_update(source_path, dest_path, config)

            else:
                # dest_path does not exist: creates a new symlink
                log_added(dest_path)
                if not dry_run:
                    dest_path.symlink_to(source_path.resolve())


def has_command(command: str) -> bool:
    """Returns true if `command` is found in PATH."""
    return shutil.which(command) is not None


def load_packages(path: Path) -> list[BrewPackage]:
    """Returns the packages listed in `path` for the current OS."""
    if not path.exists():
        return []
    return PackageList.model_validate(json.loads(path.read_text())).for_os(OS)


def is_installed(package: BrewPackage, brew: Path | None) -> bool:
    """Returns true if the package executable is available.

    Packages without an executable are asked to Homebrew (not installed if there is no Homebrew).
    """
    if package.executable is not None:
        return has_command(package.executable)
    if brew is None:
        return False
    kind = "--cask" if package.cask else "--formula"
    command = [str(brew), "list", kind, package.name]
    return subprocess.run(command, capture_output=True, check=False).returncode == 0


def missing_packages(packages: list[BrewPackage], brew: Path | None) -> list[BrewPackage]:
    """Returns the packages that are not installed."""
    missing = []
    for package in packages:
        if is_installed(package, brew):
            console.print(f"[cyan]==> {package.name}: already installed, skipping")
        else:
            missing.append(package)
    return missing


def add_to_path(directory: Path):
    """Prepends `directory` to PATH, so that `has_command` sees its executables."""
    os.environ["PATH"] = f"{directory}{os.pathsep}{os.environ['PATH']}"


def ensure_brew(config: Config) -> Path | None:
    """Returns the `brew` executable, installing Homebrew first if necessary.

    Returns None if Homebrew is not available (always the case on a dry run
    when Homebrew is not installed).
    """
    brew = find_brew() or install_homebrew(config)
    if brew is not None:
        add_to_path(brew.parent)
    return brew


def brew_install(brew: Path, packages: list[BrewPackage]) -> list[str]:
    """Installs `packages` with one `brew install` call per kind (formulae, casks).

    Brew output is displayed as it goes.

    Returns:
        The names of the packages that are still missing afterwards.
    """
    for cask in (False, True):
        names = [package.name for package in packages if package.cask == cask]
        if names:
            command = [str(brew), "install", *(["--cask"] if cask else []), *names]
            console.print(f"[cyan]==> {' '.join(command[1:])}")
            subprocess.run(command, check=False)

    # Brew may fail on one package but install the others: check each of them.
    return [package.name for package in packages if not is_installed(package, brew)]


def install_tools(config: Config) -> list[str]:
    """Installs packages listed in `packages.json` with Homebrew.

    Packages whose executable is already available are skipped. Homebrew is
    installed only if there is something to install.

    Returns:
        The names of the packages that could not be installed.
    """
    # Makes packages installed by an existing Homebrew visible to `has_command`
    if (brew := find_brew()) is not None:
        add_to_path(brew.parent)

    missing = missing_packages(load_packages(PACKAGES_FILE), brew)
    if not missing:
        return []

    brew = ensure_brew(config)

    if config.dry_run:
        for package in missing:
            console.print(f"[cyan]==> {package.name}: would be installed")
        return []

    if brew is None:
        error("Homebrew is not available: cannot install packages")
        return [package.name for package in missing]

    return brew_install(brew, missing)


def main():
    config = parse_command_line()

    dest_root = Path.home()

    if not dest_root.is_dir():
        fatal_error(f"{dest_root!s} is not a valid directory. Cannot setup dotfiles")
        sys.exit(1)

    failed: list[str] = []
    if config.remove:
        header("== Removing symlinks =================================")
        remove_dotfiles(DOTFILES_DIR, dest_root, config)
        prune_dangling_links(DOTFILES_DIR, dest_root, config)
    else:
        header("== Symlink dotfiles ==================================")
        prune_dangling_links(DOTFILES_DIR, dest_root, config)
        symlink_dotfiles(DOTFILES_DIR, dest_root, config)

        header("== Installing tools ==================================")
        failed = install_tools(config)

    if config.dry_run:
        console.print()
        console.print("This was a dry run: nothing actually happened")

    if failed:
        console.print()
        error(f"{len(failed)} package(s) not installed: {', '.join(failed)}")
        sys.exit(1)


if __name__ == "__main__":
    main()
