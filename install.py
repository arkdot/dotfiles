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
from rich.progress import Progress
from rich.prompt import Confirm

# Rich console for logging & prompting
console = Console(stderr=True, highlight=False)

OS = platform.system().lower()  # "darwin" or "linux"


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


def install_homebrew(dry_run: bool) -> Path | None:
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
    if dry_run:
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
    """A formula or cask, and the executable used to tell whether it is already installed."""

    name: str
    executable: str = ""

    @model_validator(mode="before")
    @classmethod
    def from_string(cls, data):
        if isinstance(data, str):
            data = {"name": data}
        if isinstance(data, dict) and not data.get("executable"):
            data = data | {"executable": data["name"]}
        return data


class PackageGroup(StrictModel):
    formulae: list[BrewPackage] = Field(default_factory=list)
    casks: list[BrewPackage] = Field(default_factory=list)


class PackageList(StrictModel):
    """Contents of `packages.json`: packages for all OSes, then OS specific packages."""

    common: PackageGroup = Field(default_factory=PackageGroup)
    darwin: PackageGroup = Field(default_factory=PackageGroup)
    linux: PackageGroup = Field(default_factory=PackageGroup)

    @field_validator("*", mode="before")
    @classmethod
    def none_as_empty(cls, value):
        return {} if value is None else value

    def for_os(self, os_name: str) -> PackageGroup:
        specific: PackageGroup = getattr(self, os_name, PackageGroup())
        return PackageGroup(
            formulae=self.common.formulae + specific.formulae,
            casks=self.common.casks + specific.casks,
        )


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
        (source, dest_dir / source.relative_to(source.parts[0]))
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


def confirm_update(source: Path, target: Path, force: bool, dry_run: bool) -> bool:
    """Asks for confirmation before removing and replacing a file or symlink.

    If `force` is `False`, asks for user confirmation.
    If `dry_run` is `True`, still prints log messages but actually does nothing.

    Returns:
        bool: `True` if the file was confirmed to be destroyed by the user, `False` otherwise
    """
    destroy = True
    if not dry_run and not force:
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
    force = config.force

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
                        confirm_update(
                            source_path, dest_path, force=force, dry_run=dry_run
                        )
                else:
                    confirm_update(source_path, dest_path, force=force, dry_run=dry_run)

            else:
                # dest_path does not exist: creates a new symlink
                log_added(dest_path)
                if not dry_run:
                    dest_path.symlink_to(source_path.resolve())


def has_command(command: str) -> bool:
    """Returns true if `command` is found in PATH."""
    return shutil.which(command) is not None


def brew_install(brew: Path, package: BrewPackage, cask: bool) -> bool:
    """Runs `brew install [--cask] <package>` and displays progress."""
    command = [str(brew), "install", *(["--cask"] if cask else []), package.name]
    prefix = f"==> {package.name}"

    with Progress(console=console) as progress:
        task = progress.add_task(f"[cyan]{prefix}...", total=None)
        result = subprocess.run(command, capture_output=True, text=True, check=False)
        if result.returncode == 0:
            progress.update(task, description=f"[green]{prefix}: Done!")
            return True
        progress.update(task, description=f"[bold red]{prefix}: Failed")

    error(f"{' '.join(command)}:\n{result.stderr.strip()}")
    return False


def install_tools(dry_run: bool) -> list[str]:
    """Installs Homebrew if necessary, then packages listed in `packages.json`.

    Packages whose executable is already available are skipped.

    Returns:
        The names of the packages that could not be installed.
    """
    packages_list_path = Path("packages.json")
    if not packages_list_path.exists():
        return []

    packages = PackageList.model_validate(
        json.loads(packages_list_path.read_text())
    ).for_os(OS)

    to_install = [
        (package, cask)
        for cask, group in ((False, packages.formulae), (True, packages.casks))
        for package in group
    ]

    brew = find_brew()
    if brew is not None:
        # Makes packages installed by Homebrew visible to `has_command`
        os.environ["PATH"] = f"{brew.parent}{os.pathsep}{os.environ['PATH']}"

    missing = []
    for package, cask in to_install:
        if has_command(package.executable):
            console.print(f"[cyan]==> {package.name}: already installed, skipping")
        else:
            missing.append((package, cask))

    if not missing:
        return []

    if dry_run:
        if brew is None:
            install_homebrew(dry_run=True)
        for package, _ in missing:
            console.print(f"[cyan]==> {package.name}: would be installed")
        return []

    if brew is None:
        brew = install_homebrew(dry_run=False)
        if brew is None:
            error("Homebrew is not available: cannot install packages")
            return [package.name for package, _ in missing]

    return [
        package.name
        for package, cask in missing
        if not brew_install(brew, package, cask)
    ]


def main():
    config = parse_command_line()

    source_root = Path("home")
    dest_root = Path.home()

    if not dest_root.is_dir():
        fatal_error(f"{dest_root!s} is not a valid directory. Cannot setup dotfiles")
        sys.exit(1)

    failed: list[str] = []
    if config.remove:
        header("== Removing symlinks =================================")
        remove_dotfiles(source_root, dest_root, config)
    else:
        header("== Symlink dotfiles ==================================")
        symlink_dotfiles(source_root, dest_root, config)

        header("== Installing tools ==================================")
        failed = install_tools(config.dry_run)

    if config.dry_run:
        console.print()
        console.print("This was a dry run: nothing actually happened")

    if failed:
        console.print()
        error(f"{len(failed)} package(s) not installed: {', '.join(failed)}")
        sys.exit(1)


if __name__ == "__main__":
    main()
