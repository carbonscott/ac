# ac

Autocomplete from your own lists, at the cursor, in any terminal app: single
words, whole texts of many lines, or what a small program of yours prints.

Press **Alt-/** after `TERM_THEME=` and a menu of your themes opens under the
word. Pick one and the rest of the word is typed in for you. Type `;;` and
press Alt-/, and you pick from your text snippets instead, with each one's text
shown beside the menu; the pick replaces `;;` with the whole text, paragraphs
and all. A snippet whose file is executable is a program: pick it, and what it
prints goes in, so `;;now` puts in the date and time and `;;calc:17*23` puts
in `391`. A menu prints choices instead: `;;ssh` can offer the hosts in your
`~/.ssh/config`, and the one you pick is typed. The same key works in bash, in Vim and Neovim, and in command-line
tools that have no completion of their own, because tmux draws the menu and
puts the pick in.

```
mytool> theme
              ┌──────────────────────────────────────────┐
              │> light coa                               │
              │───────────────────────────────────────── │
              │▌    coastal-linen        light, Rex      │
              │▌    parchment            light, Conway   │
              └──────────────────────────────────────────┘
```

**[Mock-ups](https://carbonscott.github.io/ac/mockups/)**: [word completion](https://carbonscott.github.io/ac/mockups/anywhere-autocomplete/), [text snippets](https://carbonscott.github.io/ac/mockups/text-snippets/), [computed snippets](https://carbonscott.github.io/ac/mockups/computed-snippets/), [slow programs](https://carbonscott.github.io/ac/mockups/slow-note/), [computed menus](https://carbonscott.github.io/ac/mockups/computed-menus/) · **[Proofs that it works, end to end](https://carbonscott.github.io/ac/proofs/)**

## Install

```sh
git clone https://github.com/carbonscott/ac.git ~/codes/ac
cd ~/codes/ac
./install.sh --example
```

The installer links `ac` and `ac-popup` into `~/.local/bin`, creates the
store in `~/.config/ac` (`--example` fills it with a list of 44 terminal themes
and four snippets, one of them a program, so you can try it at once), adds one `run-shell` line to `~/.tmux.conf`, and
links the Vim/Neovim plugin into their package folders. It is safe to rerun:
anything already in place is reported and left alone.

Running tmux servers need the new line loaded:

```sh
tmux source-file ~/.tmux.conf
```

To override the defaults:

```sh
AC_BIN_DIR=~/bin AC_TMUX_CONF=~/.config/tmux/tmux.conf AC_HOME=~/dotfiles/ac ./install.sh
./install.sh --no-tmux --no-vim       # only the command and the store
```

For bash, add this to `~/.bashrc` (needs bash 4+):

```sh
source ~/codes/ac/shell/ac.bash
```

Outside tmux, this gives bash the key. Inside tmux, the popup hands Alt-/ to
this shell while it waits at its prompt, so a program you pick runs in the
shell itself, with the variables you exported; any other program in the pane
still gets tmux's popup. To keep tmux's popup in bash too, source it only
outside tmux: `[ -z "$TMUX" ] && source ~/codes/ac/shell/ac.bash`.

## Use

Type the start of a word and press **Alt-/**:

| Matches | What happens |
|---|---|
| one, of one line | it goes in at once |
| several, or one of several lines | a menu opens under the word: type to narrow it (it searches notes too), `enter` to pick, `esc` to cancel. Entries with text of their own show it in a preview on the right |
| none, or no rule covers the text | nothing is typed; tmux shows a short message |

In Vim and Neovim, tmux hands the key to the editor, and the plugin opens
Vim's own completion menu with each entry's note beside it, and, in Vim 8.2+
and Neovim 0.10+, a snippet's text in a popup. `enter` or `ctrl-y` puts the
whole text in. In Normal mode Alt-/ appends after the cursor first.

### Where several lines of text go

One line of text is typed. Several lines are pasted whole, as one block, into
programs that take a paste that way, and nothing runs until you press Enter.
Every other program gets the text joined into one line, so a newline never runs
a command or sends half a prompt. tmux cannot tell which programs take a paste
whole, so `ac` goes by the program's name, from this list:

```sh
# ~/.tmux.conf; the default is 'claude bash'
set -g @ac-paste-apps 'claude bash zsh fish'
```

`bash` on the list counts only when it is bash 5.1 or later, which takes a
paste whole; older bash, such as macOS's `/bin/bash` 3.2, would run each line,
so it gets one line. Set the list to `none` to always join. Outside tmux,
`shell/ac.bash` puts the whole text into bash's line itself.

## Your lists

`ac` keeps its own folder of plain text. It never reads another program's
config, and you never have to edit the files by hand. A list is a file with one
entry per line, or a folder with one file per entry:

```
~/.config/ac/              ($AC_HOME)
├── rules                  which list to offer, after which text
└── lists/
    ├── themes.tsv         a file list: name <TAB> colour <TAB> note
    ├── bg.tsv
    └── text-snippets/     a folder list: one file per entry
        ├── bash-script.txt    the file name, less .txt, is the entry's name
        ├── date-stamp.txt     the file holds its text
        ├── lorem.txt          and the first line is its note
        └── now.sh             executable: a program, whose output is the text
```

```
ac add LIST WORD [#RRGGBB] [NOTE...]   add a word, or change its colour or note
ac add [--run|--menu] LIST NAME < FILE set an entry's text, in a folder list;
                                       --run makes it a program, --menu a menu
ac edit [--run|--menu] LIST NAME       write an entry's text in $EDITOR; makes
                                       LIST a folder list if it is new
ac show LIST NAME                      print an entry's text
ac run LIST NAME [ARG]                 run an entry that is a program or a
                                       menu, here, and print what it printed
ac rm LIST NAME                        remove an entry
ac ls [LIST]                           show the lists, or the entries in one
ac rules                               show the rules, numbered
ac rule add LIST CONTEXT               offer LIST after text matching CONTEXT
ac rule add LIST/NAME CONTEXT          offer the choices of the menu NAME there
ac rule add --trigger LIST TEXT        offer LIST when a word starts with TEXT;
                                       the pick replaces TEXT too
ac rule rm N                           remove rule N
ac complete TEXT                       what Alt-/ would offer at the end of TEXT
ac init [--example]                    create the store
ac path                                print where the store is
```

To keep a text you use often, such as a prompt, give it a name in a folder
list:

```sh
ac edit text-snippets review        # write it in $EDITOR (or $VISUAL)
ac add text-snippets review < review.md      # or take it from a file
ac show text-snippets review        # print it
```

Then type `;;rev` and press Alt-/. The example store has the trigger rule
that does this, `text-snippets:trigger ;;`; `ac rule add --trigger LIST TEXT`
makes more. A trigger must start the word: at the start of the line, or after
a space, a quote or `=`. Any rule can offer a folder list, so
`ac rule add commit 'git commit -m "'` offers commit-message templates after
that text, with no trigger to type.

### Programs

An entry whose file is executable is a program. Pick it, and `ac run` runs it
and puts in what it printed, by the same rules as text: one line is typed,
several are pasted whole or joined. Its `#!` line picks the program, and a
file with none is run by bash. Its note in the menu is its first line after
the `#!`, less a leading `#`. The menu marks programs with ▶, and Vim's with
`run`; nothing runs until you pick.

```sh
ac edit --run text-snippets calc               # write it in $EDITOR; set the run bit
ac add --run text-snippets branch < branch.sh  # or take it from a file
chmod +x ~/.config/ac/lists/text-snippets/date-stamp.txt   # the same switch
ac run text-snippets calc '17*23'              # what Alt-/ would put in
```

| The program gets | |
|---|---|
| Folder | the pane's: `#{pane_current_path}` in tmux, Vim's current folder, the shell's `$PWD` |
| Argument | `$1`: the text after the first `:` of the word, so `;;calc:17*23` gives `17*23`. With an argument, only programs match |
| Environment | the caller's (tmux's own for the popup, so not what you exported in the pane), plus `AC_LINE`, the text before the word, and `AC_APP`, the program in the pane |
| Input | none: stdin is empty |
| Time | as long as it needs. You can stop it at any time (below), and a limit is a setting: `set -g @ac-run-timeout 30` in tmux, `let g:ac_run_timeout = 30` in Vim, `AC_RUN_TIMEOUT=30` for `ac run`; 0 is no limit |

A program that runs for more than a second, such as a uv script whose
packages are not yet installed, gets a note that counts its seconds:

| Where | The note | To stop it | To keep working |
|---|---|---|---|
| tmux's popup | one row under the word; it takes the keys | Esc | `b`: the program finishes in the background, its seconds in the status line; Alt-/ in that pane stops it |
| Vim, Neovim | the message line | Ctrl-C | |
| `shell/ac.bash` | the line, then the count | Ctrl-C or Esc | |

Stopping a program ends its children too. A program sent to the background
types its output when it ends only if the line is still as it was; if you
typed in it meanwhile, the output goes into tmux's paste buffer instead,
and prefix `]` pastes it.

Its output loses its trailing newlines, as `$(...)` does. If it exits with an
error, is stopped, runs out of time or prints nothing, nothing goes in, the word stays as
typed, and the last line of its stderr shows in tmux's status line, in Vim, or
above bash's prompt. In a pane running ssh, the program runs on this machine,
not the remote one. ac runs only the files in your own store that you marked;
what was typed reaches a program only as `$1` and `AC_LINE`, so treat both as
data.

### Menus

A program prints the text to put in; a menu prints the choices. An executable
entry whose name ends in `.menu` is a menu: ac runs it and offers each line it
prints as a choice, in the form of a line of a file list (the name, then
optionally a tab, a colour, a tab and a note). The choice you pick is typed.

```sh
ac edit --menu text-snippets ssh               # write NAME.menu in $EDITOR; set the run bit
ac add --menu text-snippets ssh < ssh.menu     # or take it from a file
ac run text-snippets ssh                       # the choices it prints
```

For example, `ssh.menu`, which the example store has: the hosts in
`~/.ssh/config` and in the files its `Include` lines name, each once, with
their addresses as notes. Patterns such as `Host *.lab` are left out, as you
cannot type them as a host.

```sh
#!/bin/sh
# hosts in ~/.ssh/config and the files it includes
cd ~/.ssh 2> /dev/null && [ -r config ] || { echo "no ~/.ssh/config to read" >&2; exit 1; }
# Include: a path is from ~/.ssh unless it starts with / or ~; globs expand.
files=config
for f in $(awk 'tolower($1) == "include" { for (i = 2; i <= NF; i++) { sub(/^~/, ENVIRON["HOME"], $i); print $i } }' config); do
    [ -r "$f" ] && files="$files $f"
done
# Each Host name but a pattern, once, with its HostName as the note.
awk '
  function flush(note,  i) { for (i = 1; i <= n; i++) if (!seen[h[i]]++) print h[i] "\t\t" note; n = 0 }
  FNR == 1                  { flush("") }
  tolower($1) == "host"     { flush(""); for (i = 2; i <= NF; i++) if ($i !~ /[*?!]/) h[++n] = $i }
  tolower($1) == "match"    { flush("") }
  tolower($1) == "hostname" { flush($2) }
  END                       { flush("") }
' $files
```

It follows `Include` one level deep: an `Include` inside an included file is
not read. A store made before it was an example can take it with
`ac add --menu text-snippets ssh < examples/lists/text-snippets/ssh.menu`.

| Type, then Alt-/ | What happens |
|---|---|
| `;;ssh`, the menu's name in full | it runs, and the menu offers its hosts |
| `;;ssh:bu` | only the choices that start with `bu`; one left is typed at once |
| `;;ss`, the only match | as `;;ssh` |
| `;;s`, among other entries | the list, the menu marked ≡ (in Vim, `menu`); pick it and its choices open in its place |
| `ssh g`, after `ac rule add text-snippets/ssh '(^\|[[:space:]])ssh[[:space:]]+'` | a rule that names the menu: its choices, narrowed by the word |

A menu runs as a program does: in the same folder and environment, with
`AC_HOME` set to the store, and its note is its first line after the `#!`.
It runs at every Alt-/, so its choices are never out of date. A slow one gets
the counting note, and Esc (Ctrl-C in Vim and `ac.bash`) stops it; there is no
`b`, as its choices are wanted now. If it fails or prints nothing, no menu
opens, and the reason shows as a program's does. Lines that start with `#`,
and blank ones, are not choices. The menu keeps the order it printed them in:
as you type to narrow it, equally good matches stay in that order, so a menu
that prints newest first stays so. A `.menu` file without the run bit is text.

The example store has another, `lists.menu`, which the rule
`text-snippets/lists (^|[[:space:]])ac[[:space:]]+(ls|show|edit|add|rm|run)[[:space:]]+`
offers after `ac ls ` and the other commands that take a list.

For example, to complete host names after `ssh `:

```sh
ac add hosts build.example.org 'the build box'
ac add hosts login.example.org
ac rule add hosts 'ssh[[:space:]]+'
ac complete 'ssh bu'        # bu  build.example.org    the build box
```

A rule is `LIST CONTEXT`. `CONTEXT` is a bash regular expression for the text
just before the word; `ac` adds the word pattern after it, and also allows an
opening quote, so `TERM_THEME="so` works. The first rule that matches wins.
The colour, if given, is drawn as a chip in the menu.

`ac complete` prints one line per match, tab-separated: the prefix typed so
far, the name, the colour, the note. A match from a trigger rule, or with text
of its own, adds three fields: the trigger, the list, and the text with its
newlines written `%0A`, tabs `%09` and `%` itself `%25`. A program or a menu
adds two more: `run` or `menu`, and the `:ARG` typed after its name, or
nothing. A menu that opens prints its choices as a file list's words, the
trigger field holding what the pick replaces before the word that narrows
them, such as `;;ssh:`. It exits 0 when a rule matched (even if no entry did),
1 when none did, and 3 when a menu failed or was stopped, its message on
stderr, which makes it easy to call from other tools.

Plain text was chosen over JSON or SQLite so the lists can carry comments, be
read on every key press by `awk` in a few milliseconds, and show one changed
line in a git diff. To keep the lists in a dotfiles repo, set `AC_HOME`, or
symlink the files: `ac add` and `ac rm` write through symlinks.

## How it works

```
Alt-/ ──► tmux binding (ac.tmux)
            ├─ pane runs vim/nvim ─► key goes to the editor ─► plugin/ac.vim
            │                                                  ├─ ac complete ─► Vim's menu; it runs a
            │                                                  │    menu named or offered by a rule
            │                                                  └─ a program: ac run, in Vim's folder
            └─ anything else ──────► bin/ac-popup
                                      ├─ a bash with ac.bash at its prompt: hand it the key
                                      ├─ capture-pane: the text before the cursor
                                      ├─ ac complete --menu, in the pane's folder; it runs
                                      │    a menu named or offered by a rule (after 1 s, a note)
                                      ├─ fzf in display-popup, under the word; a menu
                                      │    picked there: ask again, offer its choices
                                      ├─ a program: ac run, in the pane's folder; after 1 s
                                      │    a note under the word: Esc stops, b backgrounds
                                      ├─ send-keys BSpace: the trigger and name typed, if replaced
                                      └─ paste-buffer: one line typed; several
                                         lines pasted whole (-p) or joined
```

Because the popup works from what is on screen, it needs nothing from the
program in the pane. That is also its limit: it sees screen text, not the
program's buffer, so a word wrapped across two rows can confuse it. Vim gets
its own menu for this reason, and because text typed into Vim's Normal mode
would run as commands.

The key is set with `set -g @ac-key 'M-/'` before the `run-shell` line, and
`let g:ac_key = '<M-/>'` in Vim; keep the two the same. Vim options:
`g:ac_command`, `g:ac_key`, `g:ac_no_mappings` (see `plugin/ac.vim`), and
`g:ac_run_timeout`. `shell/ac.bash` binds Alt-/ only.

`shell/ac.bash`, sourced inside tmux, adds its shell's PID to the pane option
`@ac-bash`. The popup reads it, and hands the key on only while the terminal's
foreground process is that shell, which is while it waits at its prompt.

On macOS, Terminal and iTerm2 type `÷` for Option-/ unless the profile sends
Option as Meta (Terminal: Settings, Profiles, Keyboard, "Use Option as Meta
key").

## Requirements

| | Needs | Tested with | For |
|---|---|---|---|
| bash | 3.2+ | 3.2 (macOS), 5.2, 5.3 | `ac` and `ac-popup` |
| tmux | 3.2+ (`display-popup`) | 3.4, 3.6, 3.8 (macOS) | Alt-/ outside Vim |
| fzf | | 0.67, 0.74, 0.75 | the menu when there are several matches |
| Vim / Neovim | Vim 8.0.1486+ (`user_data` in completion items), Neovim 0.5+ | Vim 9.1, Neovim 0.9, 0.11, 0.12 | the editor plugin |
| bash | 4.0+ (`READLINE_LINE`) | 5.2, 5.3 | only `shell/ac.bash` |

## Tests

```sh
test/run.sh            # everything
test/run.sh cli        # only the ac command
```

`test/cli.sh` covers lookups, folder lists, trigger rules and every editing
command. `test/install.sh` runs
the installer against a throwaway home, twice. `test/tmux.sh` drives a real
tmux through a second tmux, so keys arrive as if typed, and checks the popup in
a throwaway Python CLI (`test/mytool.py`) and in bash, Vim's menu in Vim and
Neovim, Normal mode, a split pane, the bottom of the screen, and
`shell/ac.bash` without tmux; and for snippets, the whole text pasted into
bash, joined into one line for the Python CLI, and put in by Vim and Neovim;
and for programs, each front end running one with an argument, in its own
folder, failing and timing out, and bash in tmux handing the key to
`shell/ac.bash`; and for menus, each front end offering a menu's choices,
narrowed, opened from a list or by a rule, slow, stopped and failing. CI runs it all on Ubuntu, and on macOS under
its own bash 3.2. `proof/` holds the scripts behind the
[proof pages](https://carbonscott.github.io/ac/proofs/).

## Uninstall

```sh
rm ~/.local/bin/ac ~/.local/bin/ac-popup
rm ~/.local/share/nvim/site/pack/ac/start/ac ~/.vim/pack/ac/start/ac
# delete the run-shell line for ac.tmux from ~/.tmux.conf
# your lists stay in ~/.config/ac until you remove them
```
