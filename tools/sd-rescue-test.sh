#!/bin/bash
# Checks tools/sd-rescue.command against a fake SD card.
#
# The card and the saved copy are plain directory trees in a temp dir, and the
# script is driven the way a double click drives it: no arguments, answers on
# standard input. Nothing here looks at /Volumes.
#
# Run: tools/sd-rescue-test.sh

set -u

here=$(cd "$(dirname "$0")" && pwd)
script="$here/sd-rescue.command"

work=$(mktemp -d "${TMPDIR:-/tmp}/sd-rescue-test.XXXXXX")
trap 'rm -rf "$work"' EXIT

failures=0
current=""

fail() {
    failures=$((failures + 1))
    echo "FAIL: $current: $1"
}

# Every test gets its own empty place where volumes mount and its own place
# for the saved copy.
begin() {
    current=$1
    sandbox="$work/$(echo "$1" | tr -c 'A-Za-z0-9\n' '_')"
    volumes="$sandbox/Volumes"
    copy="$sandbox/saved copy"
    mkdir -p "$volumes"
}

# Runs the script with one answer per argument; leaves $out and $status.
rescue() {
    if [ $# -eq 0 ]; then
        out=$(ONION_RESCUE_VOLUMES="$volumes" ONION_RESCUE_COPY="$copy" "$script" 2>&1 < /dev/null)
    else
        out=$(printf '%s\n' "$@" | ONION_RESCUE_VOLUMES="$volumes" ONION_RESCUE_COPY="$copy" "$script" 2>&1)
    fi
    status=$?
}

expect_status() {
    [ "$status" -eq "$1" ] || fail "exit status $status, expected $1. Output: $out"
}

expect_says() {
    case $out in
    *"$1"*) ;;
    *) fail "did not say \"$1\". Output: $out" ;;
    esac
}

expect_silent_on() {
    case $out in
    *"$1"*) fail "said \"$1\". Output: $out" ;;
    esac
}

put() {
    mkdir -p "$(dirname "$1")"
    printf '%s\n' "$2" > "$1"
}

put_bytes() {
    mkdir -p "$(dirname "$1")"
    head -c 4096 /dev/urandom > "$1"
}

# Every path under a directory with its kind, size, modification time and, for
# files, a hash of its bytes. Two equal listings mean nothing was added,
# removed, rewritten or touched.
listing() {
    (
        cd "$1" || exit 1
        find . -print | LC_ALL=C sort | while IFS= read -r path; do
            if [ -f "$path" ]; then
                printf '%s %s %s\n' "$(stat -f '%HT %z %m' "$path")" "$(shasum < "$path")" "$path"
            else
                printf '%s %s\n' "$(stat -f '%HT %m' "$path")" "$path"
            fi
        done
    )
}

# A card as Onion leaves it: its system folders, the user's folders, and
# things at the root that are neither.
make_card() {
    card="$volumes/$1"
    put "$card/.tmp_update/onionVersion/version.txt" "v4.4.0.1"
    put "$card/.tmp_update/bin/tree" "good tree"
    put "$card/.tmp_update/config/keymap.json" "{}"
    put "$card/miyoo/app/MainUI" "good MainUI"
    put "$card/miyoo/lib/libgamename.so" "good libgamename"
    put "$card/App/Tweaks/launch.sh" "good tweaks"
    put "$card/Emu/GB/config.json" "good GB"
    put "$card/RApp/NEOCD/config.json" "good NEOCD"
    put "$card/RetroArch/.retroarch/retroarch.cfg" "good cfg"
    put "$card/Icons/Default/app/tweaks.png" "good icon"
    put_bytes "$card/Roms/GB/Game One.gb"
    put "$card/Roms/GB/Game One.txt" "notes"
    put_bytes "$card/Saves/CurrentProfile/saves/Game One.srm"
    put_bytes "$card/Saves/CurrentProfile/states/Game One.state"
    put_bytes "$card/BIOS/gba_bios.bin"
    put "$card/Themes/Silky/config.json" "a theme"
    put "$card/Screenshots/shot.png" "a screenshot"
    put "$card/system.json" "{\"vol\": 10}"
}

# The system folders make_card creates. miyoo354 is one too, and a good
# Miyoo Mini Plus card does not have it.
good_system_folders=".tmp_update miyoo App Emu RApp RetroArch Icons"

# The test's own record of the good system folders, taken before the script
# runs, so what a restore brings back is not judged by the script's own copy.
keep_good_system_folders() {
    local folder
    good="$sandbox/good"
    mkdir -p "$good"
    for folder in $good_system_folders; do
        cp -R "$card/$folder" "$good/$folder"
    done
}

expect_good_system_folders() {
    local folder
    for folder in $good_system_folders; do
        diff -r "$good/$folder" "$card/$folder" > /dev/null 2>&1 ||
            fail "$folder is not as it was when the copy was saved: $(diff -r "$good/$folder" "$card/$folder" 2>&1 | head -5)"
    done
    [ ! -e "$card/miyoo354" ] || fail "miyoo354 was not in the saved copy and is still on the card"
}

# What a bad build does to the system folders, plus what the driver does with
# the device between saving the copy and needing it.
break_onion_and_keep_playing() {
    put "$card/.tmp_update/bin/tree" "bad tree"
    rm "$card/miyoo/lib/libgamename.so"
    put "$card/App/Broken/launch.sh" "from the bad build"
    rm -rf "$card/Icons"
    put "$card/miyoo354/app/MainUI" "left by the bad build's installer"
    put_bytes "$card/Saves/CurrentProfile/saves/Game Two.srm"
    put_bytes "$card/Roms/GB/Game Two.gb"
    put "$card/Screenshots/later.png" "a later screenshot"
    put "$card/system.json" "{\"vol\": 3}"
}

user_folders_listing() {
    listing "$card/Roms" && listing "$card/Saves" && listing "$card/BIOS"
}

# The rest of the card that is not Onion's system folders.
not_onions_listing() {
    listing "$card/Themes" && listing "$card/Screenshots" && shasum < "$card/system.json"
}

# The files macOS drops, anywhere on the card except inside the user's
# folders, which the script must not write in even to tidy up.
macos_files_outside_user_folders() {
    find "$card" \
        \( -name '._*' -o -name .DS_Store -o -name .Spotlight-V100 -o -name .fseventsd \) \
        -not -path "$card/Roms/*" -not -path "$card/Saves/*" -not -path "$card/BIOS/*"
}

###########################################################

begin "says plainly when no SD card is mounted"
mkdir -p "$volumes/Some Other Disk/Documents"
rescue
expect_status 1
expect_says "No SD card with Onion is mounted"

begin "finds the mounted SD card among other volumes"
mkdir -p "$volumes/Some Other Disk/Documents"
make_card "NO NAME"
rescue q
expect_status 0
expect_says "$volumes/NO NAME"
expect_says "v4.4.0.1"
expect_silent_on "Some Other Disk"

begin "does not take a drive that only holds Roms for the SD card"
put_bytes "$volumes/Backup/Roms/GB/Game One.gb"
put "$volumes/Backup/App/notes.txt" "not Onion's"
before=$(listing "$volumes")
rescue r y
expect_status 1
expect_says "No SD card with Onion is mounted"
[ "$(listing "$volumes")" = "$before" ] || fail "the drive changed"

begin "saves a copy of Onion's system folders and nothing of the user's"
make_card "NO NAME"
rescue s
expect_status 0
expect_says "Saved"
[ -n "$(find "$copy" -name tree)" ] || fail "the saved copy lacks .tmp_update/bin/tree"
[ -n "$(find "$copy" -name libgamename.so)" ] || fail "the saved copy lacks miyoo/lib/libgamename.so"
for user_file in "Game One.gb" "Game One.srm" "gba_bios.bin" "shot.png"; do
    [ -z "$(find "$copy" -name "$user_file")" ] || fail "the saved copy holds the user's $user_file"
done

begin "refuses to restore when there is no saved copy"
make_card "NO NAME"
card_before=$(listing "$card")
rescue r y
expect_status 1
expect_says "There is no saved copy"
[ "$(listing "$card")" = "$card_before" ] || fail "the card changed"

begin "restores Onion's system folders and leaves the user's folders byte for byte"
make_card "NO NAME"
keep_good_system_folders
rescue s
break_onion_and_keep_playing
user_before=$(user_folders_listing)
rest_before=$(not_onions_listing)
rescue r y
expect_status 0
expect_says "Restored"
expect_good_system_folders
[ "$(user_folders_listing)" = "$user_before" ] || fail "Roms, Saves or BIOS changed"
[ "$(not_onions_listing)" = "$rest_before" ] || fail "something that is not a system folder changed"

begin "restores nothing unless the driver says yes"
make_card "NO NAME"
rescue s
break_onion_and_keep_playing
card_before=$(listing "$card")
rescue r n
expect_status 0
expect_says "Nothing was changed"
[ "$(listing "$card")" = "$card_before" ] || fail "the card changed after answering no"
rescue r
expect_says "Nothing was changed"
[ "$(listing "$card")" = "$card_before" ] || fail "the card changed without an answer"

begin "leaves none of the files macOS drops on the card after a restore"
make_card "NO NAME"
put "$card/.tmp_update/bin/._tree" "dropped before the copy was saved"
put "$card/App/Tweaks/.DS_Store" "dropped before the copy was saved"
keep_good_system_folders
rm "$good/.tmp_update/bin/._tree" "$good/App/Tweaks/.DS_Store"
rescue s
break_onion_and_keep_playing
put "$card/.Spotlight-V100/Store-V2/store.db" "spotlight"
put "$card/.fseventsd/0000000000000001" "fsevents"
put "$card/.DS_Store" "finder"
put "$card/._.tmp_update" "appledouble"
put "$card/._Roms" "appledouble"
put "$card/App/._Broken" "appledouble"
put "$card/Emu/GB/.DS_Store" "finder"
put "$card/Themes/Silky/._config.json" "appledouble"
put "$card/Screenshots/.DS_Store" "finder"
put "$card/Roms/GB/._Game One.gb" "appledouble"
put "$card/Saves/CurrentProfile/.DS_Store" "finder"
put "$card/BIOS/._gba_bios.bin" "appledouble"
user_before=$(user_folders_listing)
rescue r y
expect_status 0
left=$(macos_files_outside_user_folders)
[ -z "$left" ] || fail "still on the card: $left"
expect_good_system_folders
[ "$(user_folders_listing)" = "$user_before" ] || fail "Roms, Saves or BIOS changed"

begin "leaves the user's folders alone whatever their letter case"
make_card "NO NAME"
rescue s
mv "$card/Roms" "$card/r" && mv "$card/r" "$card/ROMS"
mv "$card/Saves" "$card/s" && mv "$card/s" "$card/saves"
mv "$card/BIOS" "$card/b" && mv "$card/b" "$card/bios"
put "$card/ROMS/GB/._Game One.gb" "appledouble"
put "$card/saves/.DS_Store" "finder"
put "$card/bios/.DS_Store" "finder"
user_before=$(listing "$card/ROMS" && listing "$card/saves" && listing "$card/bios")
rescue r y
expect_status 0
[ "$(listing "$card/ROMS" && listing "$card/saves" && listing "$card/bios")" = "$user_before" ] ||
    fail "ROMS, saves or bios changed"

begin "asks before overwriting a saved copy and keeps it on a no"
make_card "NO NAME"
keep_good_system_folders
rescue s
put "$card/.tmp_update/bin/tree" "bad tree"
copy_before=$(listing "$copy")
rescue s n
expect_status 0
expect_says "Overwrite"
expect_says "Nothing was changed"
[ "$(listing "$copy")" = "$copy_before" ] || fail "the saved copy changed after answering no"
rescue s
[ "$(listing "$copy")" = "$copy_before" ] || fail "the saved copy changed without an answer"
rescue r y
expect_good_system_folders

begin "overwrites the saved copy on a yes"
make_card "NO NAME"
rescue s
expect_silent_on "Overwrite"
put "$card/.tmp_update/bin/tree" "newer good tree"
rm -rf "$card/App/Tweaks"
keep_good_system_folders
rescue s y
expect_status 0
expect_says "Saved"
break_onion_and_keep_playing
rescue r y
expect_good_system_folders
[ ! -e "$card/App/Tweaks" ] || fail "App/Tweaks came back from the copy that was overwritten"

begin "refuses to save a card that has no Onion on it"
make_card "NO NAME"
rescue s
rm -rf "$card/.tmp_update"
copy_before=$(listing "$copy")
rescue s y
expect_status 1
expect_says "no Onion"
[ "$(listing "$copy")" = "$copy_before" ] || fail "the saved copy changed"

begin "restores a card whose Onion is gone"
make_card "NO NAME"
keep_good_system_folders
rescue s
rm -rf "$card/.tmp_update" "$card/miyoo" "$card/App"
rescue r y
expect_status 0
expect_good_system_folders

begin "stops when more than one SD card is mounted"
make_card "NO NAME"
first_card=$card
make_card "OTHER CARD"
rescue s
before=$(listing "$volumes")
rescue r y
expect_status 1
expect_says "More than one"
expect_says "$first_card"
expect_says "$card"
[ "$(listing "$volumes")" = "$before" ] || fail "a card changed"
[ ! -e "$copy" ] || fail "a copy was saved"

begin "says which macOS files it could not remove"
make_card "NO NAME"
keep_good_system_folders
rescue s
break_onion_and_keep_playing
put "$card/Screenshots/.DS_Store" "finder"
chmod a-w "$card/Screenshots"
rescue r y
chmod u+w "$card/Screenshots"
expect_status 1
expect_says "could not be removed"
expect_says "Screenshots/.DS_Store"
expect_good_system_folders

begin "shows whether there is a saved copy"
make_card "NO NAME"
rescue q
expect_says "Saved copy: none yet"
rescue s
rescue q
expect_says "Saved copy: Onion v4.4.0.1, saved 20"
expect_says "$copy"

begin "is ready for a double click on a stock macOS"
[ -x "$script" ] || fail "sd-rescue.command is not executable"
[ "$(head -n 1 "$script")" = "#!/bin/bash" ] || fail "it does not run under the bash macOS ships"
/bin/bash -n "$script" || fail "/bin/bash cannot parse it"
if git -C "$here" rev-parse --is-inside-work-tree > /dev/null 2>&1; then
    mode=$(git -C "$here" ls-files -s sd-rescue.command | cut -d ' ' -f 1)
    [ "$mode" = "100755" ] || fail "git holds it with mode '$mode', not 100755"
fi

###########################################################

if [ "$failures" -eq 0 ]; then
    echo "sd-rescue: all checks passed"
else
    echo "sd-rescue: $failures check(s) failed"
    exit 1
fi
