#!/bin/bash
# SD card rescue for the development Mac. Double click it in Finder.
#
# It saves one good copy of Onion's system folders from the SD card, and later
# puts them back from that copy, so a bad build costs minutes. It never formats
# the card and never writes inside Roms, Saves or BIOS.
#
# A development tool: it is not a Port and is never installed on the device.
#
# Written for what a stock macOS ships: bash 3.2 and the BSD userland.
# Checked by tools/sd-rescue-test.sh.

set -u

# Where volumes mount, and where the saved copy lives. A double click uses the
# defaults; the checks point both at a temp dir.
VOLUMES=${ONION_RESCUE_VOLUMES:-/Volumes}
COPY=${ONION_RESCUE_COPY:-$HOME/OnionRescue}

# Onion's system folders at the root of the card: the ones the build, the
# installer and the package manager put programs into. Restoring removes or
# writes these names on the card and no others. Themes, Media, Screenshots and
# the files at the root are left as they are, like the user's folders.
SYSTEM_FOLDERS=".tmp_update miyoo miyoo354 App Emu RApp RetroArch Icons"

# A mounted volume is the SD card when it holds .tmp_update, or Roms next to
# one of these. A card whose .tmp_update is gone is exactly the card that
# needs a rescue, but a drive that holds only a Roms folder is a backup, and
# restoring would delete folders on it.
CARD_COMPANIONS="miyoo miyoo354 Emu RApp RetroArch"

say() {
    printf '%s\n' "$*"
}

# Reads one answer into $answer. No answer left (end of input) counts as empty.
ask() {
    printf '%s ' "$1"
    answer=""
    IFS= read -r answer || true
    say ""
}

# Asks a yes or no question. Only an explicit yes counts.
confirm() {
    ask "$1 [y/N]"
    case $answer in
    y | Y | yes | YES | Yes) return 0 ;;
    *) return 1 ;;
    esac
}

is_card() {
    local companion
    [ -d "$1/.tmp_update" ] && return 0
    [ -d "$1/Roms" ] || return 1
    for companion in $CARD_COMPANIONS; do
        [ -d "$1/$companion" ] && return 0
    done
    return 1
}

# Sets $card to the mounted SD card, $card_count to how many were found and
# $cards to all of them, a path per line.
find_cards() {
    local volume
    card=""
    cards=""
    card_count=0
    for volume in "$VOLUMES"/*; do
        is_card "$volume" || continue
        card=$volume
        cards="$cards  $volume
"
        card_count=$((card_count + 1))
    done
}

# The Onion version in a tree of system folders, as Onion writes it.
onion_version() {
    local file="$1/.tmp_update/onionVersion/version.txt"
    if [ -f "$file" ]; then
        cat "$file"
    else
        printf 'not installed'
    fi
}

# Copies one folder without the extended attributes that would turn into ._*
# files on the card.
copy_folder() {
    cp -R -X "$1" "$2"
}

# A saved copy counts once its last step, saved.txt, was written.
has_saved_copy() {
    [ -f "$COPY/saved.txt" ] && [ -d "$COPY/system/.tmp_update" ]
}

describe_saved_copy() {
    printf 'Onion %s, saved %s' "$(onion_version "$COPY/system")" "$(cat "$COPY/saved.txt")"
}

# The functions below return 1 after refusing with their own explanation and
# 2 when a step failed halfway.

save_copy() {
    if [ ! -d "$card/.tmp_update" ]; then
        say "This card has no Onion on it (.tmp_update is missing), so there is no good copy to save."
        say "Nothing was changed."
        return 1
    fi

    if has_saved_copy; then
        say "There is already a saved copy: $(describe_saved_copy)."
        if ! confirm "Overwrite it with what is on the card now?"; then
            say "Nothing was changed."
            return 0
        fi
    fi

    # The new copy is built next to the old one, which stays whole until the
    # new one is complete.
    local folder
    rm -rf "$COPY/system.new" || return 2
    mkdir -p "$COPY/system.new" || return 2
    for folder in $SYSTEM_FOLDERS; do
        [ -d "$card/$folder" ] || continue
        say "  saving $folder"
        copy_folder "$card/$folder" "$COPY/system.new/$folder" || return 2
    done
    rm -rf "$COPY/system" "$COPY/saved.txt" || return 2
    mv "$COPY/system.new" "$COPY/system" || return 2
    date '+%Y-%m-%d %H:%M' > "$COPY/saved.txt" || return 2
    say "Saved Onion $(onion_version "$COPY/system") in $COPY"
}

# Lists what macOS dropped on the card: ._* files, .DS_Store, .Spotlight-V100
# and .fseventsd, anywhere except inside the user's folders. Paths are relative
# to the card and end in a NUL.
macos_files() {
    (
        cd "$card" || exit 1
        find . \( -ipath ./Roms -o -ipath ./Saves -o -ipath ./BIOS \) -prune -o \
            \( -name '._*' -o -name .DS_Store -o -name .Spotlight-V100 -o -name .fseventsd \) \
            -prune -print0
    )
}

remove_macos_files() {
    macos_files | (cd "$card" && xargs -0 rm -rf)
    local left
    left=$(macos_files | tr '\0' '\n')
    [ -z "$left" ] && return 0
    say "These files from macOS could not be removed:"
    say "$left"
    return 1
}

restore_copy() {
    if ! has_saved_copy; then
        say "There is no saved copy in $COPY, so there is nothing to restore from."
        say "Nothing was changed."
        return 1
    fi

    say "This replaces Onion's system folders on $card"
    say "with the saved copy: $(describe_saved_copy)."
    say "Roms, Saves and BIOS are not touched."
    if ! confirm "Restore?"; then
        say "Nothing was changed."
        return 0
    fi

    # Each system folder ends up exactly as the saved copy has it, which means
    # gone when the saved copy does not have it.
    local folder
    for folder in $SYSTEM_FOLDERS; do
        if [ -d "$COPY/system/$folder" ]; then
            say "  restoring $folder"
        elif [ -e "$card/$folder" ]; then
            say "  removing $folder (not in the saved copy)"
        fi
        rm -rf "$card/$folder" || return 2
        [ -d "$COPY/system/$folder" ] || continue
        copy_folder "$COPY/system/$folder" "$card/$folder" || return 2
    done

    say "  removing the files macOS left on the card"
    if ! remove_macos_files; then
        say "Onion's system folders are restored all the same."
        return 1
    fi
    say "Restored Onion $(onion_version "$card") on $card"
}

# Runs one of the two actions and turns how it ended into the exit status.
run() {
    "$@"
    case $? in
    0) ;;
    1) exit 1 ;;
    *)
        say "Stopped before finishing. See the message above; it is safe to run this again."
        exit 1
        ;;
    esac
}

find_cards
if [ "$card_count" -eq 0 ]; then
    say "No SD card with Onion is mounted. Insert the card and run this again."
    exit 1
fi
if [ "$card_count" -gt 1 ]; then
    say "More than one SD card with Onion is mounted:"
    printf '%s' "$cards"
    say "Eject all but the one to rescue and run this again. Nothing was changed."
    exit 1
fi

say "Onion SD card rescue"
say ""
say "SD card:    $card (Onion $(onion_version "$card"))"
if has_saved_copy; then
    say "Saved copy: $(describe_saved_copy), in $COPY"
else
    say "Saved copy: none yet. It will go in $COPY"
fi
say ""
say "  s  Save a good copy of Onion's system folders from the card"
say "  r  Restore Onion's system folders on the card from the saved copy"
say "  q  Quit"
say ""
ask "Your choice:"

case $answer in
s | S) run save_copy ;;
r | R) run restore_copy ;;
*) say "Nothing was changed." ;;
esac
