#!/usr/bin/env bash
#
# Sets up macOS preferences.
#
# Usage: ./macos.sh [-n]
#
#   -n  dry run: show what would change, change nothing
#
# Only settings that differ from the wanted value are written and displayed.
# Safe to run again. Some settings (keyboard) need a logout to take effect.
# The firewall and remote login settings need sudo: the password is asked once, if needed.

set -euo pipefail

dry_run=false
changes=0
failures=0

usage() {
    sed -n '3,11s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"
}

title() {
    printf '\n\033[1;32m== %s\033[0m\n' "$1"
}

# Writes a preference if its current value differs.
#
#   set_default [-currentHost] <domain> <key> <type> <value>
#
# type: bool, int, float or string.
set_default() {
    local host=()
    if [ "$1" = "-currentHost" ]; then
        host=(-currentHost)
        shift
    fi
    local domain=$1 key=$2 type=$3 value=$4 wanted current

    # `defaults read` prints booleans as 1/0
    wanted=$value
    if [ "$type" = bool ]; then
        case $value in
            true) wanted=1 ;;
            false) wanted=0 ;;
        esac
    fi

    current=$(defaults ${host[@]+"${host[@]}"} read "$domain" "$key" 2> /dev/null || echo "<unset>")
    if [ "$type" = float ] && [ "$current" != "<unset>" ]; then
        # Compare numerically: 1.5 and 1.50 are the same value
        awk -v a="$current" -v b="$value" 'BEGIN { exit !(a == b) }' && return 0
    elif [ "$current" = "$wanted" ]; then
        return 0
    fi

    printf '  %-40s %-45s %s -> %s\n' "$domain" "$key" "$current" "$value"
    $dry_run && changes=$((changes + 1)) && return 0

    # A failed write (e.g. a protected sandboxed app domain) must not stop the script
    if defaults ${host[@]+"${host[@]}"} write "$domain" "$key" "-$type" "$value"; then
        changes=$((changes + 1))
    else
        printf '\033[33m  could not write %s %s: skipped\033[0m\n' "$domain" "$key"
        failures=$((failures + 1))
    fi
}

# ---------------------------------------------------------------------------

keyboard() {
    title "Keyboard and typing"
    # Fast key repeat, short delay before repeat (System Settings minimum: 2 and 15)
    set_default NSGlobalDomain KeyRepeat int 2
    set_default NSGlobalDomain InitialKeyRepeat int 25
    # Holding a key repeats it instead of showing the accent picker (e.g. hjkl in vim)
    set_default NSGlobalDomain ApplePressAndHoldEnabled bool false

    # No automatic text "fixes": they break code and commands
    set_default NSGlobalDomain NSAutomaticSpellingCorrectionEnabled bool false
    set_default NSGlobalDomain WebAutomaticSpellingCorrectionEnabled bool false
    set_default NSGlobalDomain NSAutomaticCapitalizationEnabled bool false
    set_default NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled bool false
    set_default NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled bool false
    set_default NSGlobalDomain NSAutomaticDashSubstitutionEnabled bool false
    set_default NSGlobalDomain NSAutomaticInlinePredictionEnabled bool false
}

trackpad() {
    title "Trackpad"
    # Tap to click (built-in and Bluetooth trackpads, and the login screen)
    set_default com.apple.AppleMultitouchTrackpad Clicking bool true
    set_default com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking bool true
    set_default -currentHost NSGlobalDomain com.apple.mouse.tapBehavior int 1
    # Three finger drag
    set_default com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag bool true
    set_default com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag bool true
    # Tracking speed
    set_default NSGlobalDomain com.apple.trackpad.scaling float 1.5
}

appearance() {
    title "Appearance and language"
    set_default NSGlobalDomain AppleInterfaceStyle string Dark
    # English, with French regional formats (dates, numbers, units)
    set_default NSGlobalDomain AppleLocale string "en_US@rg=frzzzz"
    if ! $dry_run && [ "$(defaults read NSGlobalDomain AppleLanguages 2> /dev/null | tr -d ' \n')" != '("en-US","fr-FR")' ]; then
        defaults write NSGlobalDomain AppleLanguages -array "en-US" "fr-FR"
    fi
}

dock() {
    title "Dock and Spaces"
    set_default com.apple.dock autohide bool true
    # The auto-hidden Dock appears instantly, without animation
    set_default com.apple.dock autohide-delay float 0
    set_default com.apple.dock autohide-time-modifier float 0
    set_default com.apple.dock show-recents bool false
    # Do not rearrange Spaces based on most recent use
    set_default com.apple.dock mru-spaces bool false
    # No gaps between tiled windows
    set_default com.apple.WindowManager EnableTiledWindowMargins bool false
}

finder() {
    title "Finder"
    set_default com.apple.finder FXPreferredViewStyle string Nlsv # list view
    set_default com.apple.finder ShowPathbar bool true
    set_default com.apple.finder ShowStatusBar bool true
    set_default com.apple.finder _FXSortFoldersFirst bool true
    set_default NSGlobalDomain AppleShowAllExtensions bool true
    set_default com.apple.finder FXEnableExtensionChangeWarning bool false
    # Search the current folder by default (not the whole Mac)
    set_default com.apple.finder FXDefaultSearchScope string SCcf
    # New windows open the home folder
    set_default com.apple.finder NewWindowTarget string PfHm

    # Desktop: external and removable drives, not the internal disk
    set_default com.apple.finder ShowExternalHardDrivesOnDesktop bool true
    set_default com.apple.finder ShowRemovableMediaOnDesktop bool true
    set_default com.apple.finder ShowHardDrivesOnDesktop bool false

    # No .DS_Store files on network and USB volumes
    set_default com.apple.desktopservices DSDontWriteNetworkStores bool true
    set_default com.apple.desktopservices DSDontWriteUSBStores bool true
}

dialogs() {
    title "Dialogs and applications"
    # Expanded save and print dialogs
    set_default NSGlobalDomain NSNavPanelExpandedStateForSaveMode bool true
    set_default NSGlobalDomain NSNavPanelExpandedStateForSaveMode2 bool true
    set_default NSGlobalDomain PMPrintingExpandedStateForPrint bool true
    set_default NSGlobalDomain PMPrintingExpandedStateForPrint2 bool true
    # Save new documents to disk, not to iCloud
    set_default NSGlobalDomain NSDocumentSaveNewDocumentsToCloud bool false

    # Photos does not open when a phone or camera is plugged in
    set_default -currentHost com.apple.ImageCapture disableHotPlug bool true
    # Time Machine does not offer every new disk as a backup disk
    set_default com.apple.TimeMachine DoNotOfferNewDisksForBackup bool true
}

firewall() {
    title "Firewall"
    local fw=/usr/libexec/ApplicationFirewall/socketfilterfw
    local state stealth
    state=$("$fw" --getglobalstate)
    stealth=$("$fw" --getstealthmode)

    if [[ $state != *enabled* ]]; then
        echo "  firewall: off -> on"
        changes=$((changes + 1))
        $dry_run || sudo "$fw" --setglobalstate on > /dev/null
    fi
    # Stealth mode: do not answer pings and probes from the network
    if [[ $stealth != *"is on"* && $stealth != *enabled* ]]; then
        echo "  stealth mode: off -> on"
        changes=$((changes + 1))
        $dry_run || sudo "$fw" --setstealthmode on > /dev/null
    fi
}

remote_login() {
    title "Remote login (SSH)"
    # launchd listens on port 22 when Remote Login is on. Password login works
    # with the macOS default sshd configuration: nothing else to set.
    if ! nc -z 127.0.0.1 22 2> /dev/null; then
        echo "  remote login: off -> on"
        changes=$((changes + 1))
        # Needs Full Disk Access for the terminal app (System Settings > Privacy & Security)
        if ! $dry_run && ! sudo systemsetup -setremotelogin on > /dev/null; then
            printf '\033[33m  could not enable remote login: give the terminal Full Disk Access\033[0m\n'
            failures=$((failures + 1))
        fi
    fi
}

# ---------------------------------------------------------------------------

main() {
    local opt
    while getopts "nh" opt; do
        case $opt in
            n) dry_run=true ;;
            h) usage; exit 0 ;;
            *) usage >&2; exit 1 ;;
        esac
    done

    if [ "$(uname -s)" != Darwin ]; then
        echo "macos.sh: not running on macOS" >&2
        exit 1
    fi

    # System Settings may overwrite the changes when it is closed
    $dry_run || osascript -e 'quit app "System Settings"' 2> /dev/null || true

    keyboard
    trackpad
    appearance
    dock
    finder
    dialogs
    firewall
    remote_login

    if $dry_run; then
        printf '\n%d setting(s) would change. This was a dry run: nothing actually happened\n' "$changes"
        return
    fi

    if [ "$changes" -gt 0 ]; then
        # Apply the changes to running applications
        killall cfprefsd Dock Finder SystemUIServer 2> /dev/null || true
        printf '\n%d setting(s) changed. Log out and back in for keyboard settings to take effect.\n' "$changes"
    elif [ "$failures" -eq 0 ]; then
        printf '\nNothing to change.\n'
    fi

    if [ "$failures" -gt 0 ]; then
        printf '\033[33m%d setting(s) could not be written (see above).\033[0m\n' "$failures"
        exit 1
    fi
}

main "$@"
