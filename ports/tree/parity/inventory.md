# Observable surface of `tree`

Written from `src/tree/tree.c` as the Fork adopted it (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

No script in `static/` or `src/` calls `tree`. It is installed in `.tmp_update/bin`, which is on `PATH` in the Terminal app and in a remote shell, so its callers are people and whatever they script.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: usage on stderr, exit 1, nothing on stdout | `no-arguments` |
| The first argument is the directory, whatever it looks like, and is printed as given on the first line | `directory`, `current-directory`, `trailing-slash`, `option-as-directory`, `empty-directory-name` |
| `-e "<names>"` leaves out directories with those names, at any depth, and never a file | `exclude-directories`, `include-and-exclude` |
| `-i "<extensions>"` keeps the regular files whose text after the last dot is in the list, compared exactly; a file with no dot is left out; directories and other kinds of entry are not filtered | `include-extensions`, `include-and-exclude` |
| A list is split on spaces only, and runs of spaces count once | `lists-split-on-spaces-only` |
| An option given again replaces the earlier list | `exclude-given-twice`, `include-given-twice` |
| A list with no names in it changes nothing | `exclude-then-empty-list`, `empty-include-list`, `include-given-twice` |
| `-e` or `-i` as the last argument: an error on stderr and exit 1, after the directory line is printed | `exclude-without-value`, `include-without-value` |
| `-e` and `-i` take the argument after them as their list whatever it looks like: `tree sd -e -i` leaves out the directories named `-i`, and no option is missing its value | `option-as-list` |
| Any other argument is ignored | `unknown-arguments` |

## Files read and written

| Item | Cases |
| --- | --- |
| Reads the entries of the directory and of every directory under it, opening each by its whole path | `directory`, `subdirectory-that-cannot-be-opened` |
| The directory it is given is opened through a link: a link to a directory is listed as that directory | `link-as-directory` |
| Every entry but `.` and `..` is listed, hidden ones included | `directory` |
| Entries are sorted by the value of their bytes | `directory`, `many-entries`, `names-that-are-not-utf8` |
| Names are bytes and need not be UTF-8 | `names-that-are-not-utf8` |
| The kind of an entry is the one the directory reports: a link to a directory found inside is not entered, and links, pipes and the like count as files | `directory`, `include-extensions`, `link-as-directory` |
| A directory that cannot be opened: a message on stderr, and it counts neither as a directory nor as a file | `missing-directory`, `file-as-directory`, `subdirectory-that-cannot-be-opened` |
| A directory with no entries prints nothing under it | `empty-directory`, `directory` |
| The last line counts the directories opened below the first one, and the files | every case that lists |
| Writes no file | `writes-no-file` |
| A filesystem that does not report the kind of its entries: nothing is entered or filtered | **unverified**: the tmpfs the checks run on reports it, and so does the FAT32 of the SD card. The Port asks the directory alone, as the C does. The manual session lists the SD card. |
| An entry that fails to read part way through a directory ends that directory silently | **unverified**: it cannot be provoked on the development machine. |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| Output to a pipe or a file leaves in whole buffers, the last one when the program ends | `piped-into-head`, `many-entries` |
| A write to stdout that fails is not an error | `stdout-that-cannot-be-written`, `closed-stdout` |
| A write to stderr that fails is not an error | `stderr-that-cannot-be-written` |
| What is written on stderr (usage, missing value, directory that cannot be opened) | **unverified**: stderr is log, and the checks never compare it. The Port writes the C's three texts, and each case that provokes one checks what goes with it: the status and what stdout holds. |
| Output to a terminal leaves line by line | **unverified**: the checks have no terminal. The manual session runs it in one. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| `SIGPIPE` kills it when it writes to a pipe nobody reads | `closed-pipe` |
| It handles no signal: every other one keeps its default action | **unverified**: a kill part way through a listing leaves no output to compare. The C installs no handler. The Port installs one, for `SIGPIPE` alone: the shared entry point uses it to give that signal back the default action Rust takes away. For every other signal neither does anything. |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 after a listing, also when the directory could not be opened | `directory`, `missing-directory`, `file-as-directory` |
| 1 with no directory or with an option missing its value | `no-arguments`, `exclude-without-value`, `include-without-value` |
| Killed by `SIGPIPE` (141 to a shell) | `closed-pipe` |
