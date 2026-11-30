# Observable surface of `setState`

Written from `src/setState/setState.c` and the two shared files it reaches, `src/common/system/state.h` and `src/common/utils/apps.h`, as the Fork adopted them (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

Two scripts call it. `runtime.sh` runs `setState "$startup_tab"` at boot, before MainUI starts, when the startup tab is not the main menu. The Expert shortcut app runs `./bin/setState 4`. No script gives it an app.

Every case sources `device.sh`, which stands in for the device's two paths.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: usage on stdout, exit 1, the state is left as it was | `no-arguments` |
| The first argument is the tab: 0 main menu, 1 recents, 2 favorites, 3 games, 4 expert, 5 apps | `main-menu`, `tabs` |
| The tab is read as `atoi` reads it: blanks, a sign, digits up to the first byte that is none; no digits is 0 | `number-as-atoi-reads-it` |
| A number that is no tab, a number too large for an `int` among them: nothing is written or removed, exit 0 | `unknown-tab` |
| With no second argument the list of the tab starts at its first entry and is taken to hold ten, whatever is installed | `tabs`, `tabs-with-apps-installed` |
| A second argument, when it is the last one, is the folder name of an app: the list starts at that app's place among the installed apps and holds as many entries as there are apps | `app-position` |
| The app is used with every tab, not only with the apps tab | `app-position-in-other-tabs` |
| An app that is not installed, or an empty name: the first place, among the apps there are | `app-not-installed`, `no-apps` |
| With a third argument or more, the second is ignored and the apps are not looked at | `extra-arguments` |
| It has no options: an argument that starts with `-` is a number like any other | `unknown-tab`, `number-as-atoi-reads-it` |

## Files read and written

| Item | Cases |
| --- | --- |
| Writes `/tmp/state.json`: one line with no newline at its end, the main menu's entry and the tab's | `tabs` |
| The main menu's entry is the one of a main menu without the Recents and Expert tabs, whatever the settings on the SD card say: the program never loads them | `tabs`; that the settings are not read: `writes-nothing-else` shows no file is created, and the manual session runs it with both tabs shown |
| Each tab has its own page size: a list starts at the position while a page is left from it, else at the last page, which is before the first entry when the entries are fewer than a page | `app-position`, `app-position-in-other-tabs`, `no-apps` |
| A state that is there is replaced whole | `replaces-the-state` |
| A state that cannot be opened for writing: nothing happens, exit 0 | `state-cannot-be-written` |
| Tab 0 removes `/tmp/state.json`, a file or an empty directory; no error when there is none or when it cannot be removed | `main-menu`, `main-menu-state-is-a-directory` |
| With an app named, reads the entries of `/mnt/SDCARD/App`, in the order the filesystem gives them; that order is the app's place | `app-position`, `hundred-apps` |
| An installed app is an entry the directory reports as a directory, other than `.` and `..`, that holds a `config.json` which is a file or a link to one. Other entries have no place and are not counted | `entries-that-are-not-apps` |
| The folder is looked for by the first 128 bytes of its name | `long-app-names` |
| Names are bytes and need not be UTF-8 | `names-that-are-not-utf8` |
| `/mnt/SDCARD/App` missing or not a directory: no apps | `no-apps` |
| Writes nothing else and prints nothing | `writes-nothing-else` |
| The state reaches the disk before the program ends (`fsync`) | **unverified**: nothing a case can see tells a synced file from one that is not. The Port syncs as the C does. |
| Reads the `label` of each app's `config.json` | **unverified**, and not ported: the C reads it into memory and `setState` never uses it, so nothing it does depends on what `config.json` holds. `entries-that-are-not-apps` has apps with an empty config and one that is not JSON. |
| More than 100 apps installed | An Intended difference: see `intended-differences.md`. `hundred-apps` covers the most the C has room for. |
| A filesystem that does not report the kind of its entries: no entry is an app | **unverified**: the tmpfs the checks run on reports it, and so does the FAT32 of the SD card. The Port asks the directory alone, as the C does. |
| The order of the apps on the SD card's FAT32 | **unverified** on the development machine: the order is the filesystem's. The manual session names an app on the device. |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| The usage is the only thing it prints, on stdout | `no-arguments`, `writes-nothing-else` |
| A write to stdout that fails is not an error | `closed-stdout` |
| Nothing on stderr, unless built with debug logging | **unverified**: stderr is log, and the checks never compare it. |

## Screens

None. What it writes decides the screen MainUI opens on: the manual session looks at that.

## Signals

| Item | Cases |
| --- | --- |
| It handles no signal: every one keeps its default action | **unverified**: the program ends in an instant and reads no input, so there is nothing to interrupt. The C installs no handler. The Port installs one, for `SIGPIPE` alone: the shared entry point uses it to give that signal back the default action Rust takes away. |

## Exit codes

| Item | Cases |
| --- | --- |
| 1 with no arguments | `no-arguments`, `closed-stdout` |
| 0 otherwise, whatever happened to the state | every other case |
