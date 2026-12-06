# ac

Autocomplete from your own lists, at the cursor, in any terminal app: single
words, or whole texts of many lines.

Press **Alt-/** after `TERM_THEME=` and a menu of your themes opens under the
word. Pick one and the rest of the word is typed in for you. Type `;;` and
press Alt-/, and you pick from your text snippets instead, with each one's text
shown beside the menu; the pick replaces `;;` with the whole text, paragraphs
and all. The same key works in bash, in Vim and Neovim, and in command-line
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

**[Mock-ups](https://carbonscott.github.io/ac/mockups/)**: [word completion](https://carbonscott.github.io/ac/mockups/anywhere-autocomplete/), [text snippets](https://carbonscott.github.io/ac/mockups/text-snippets/) · **[Proofs that it works, end to end](https://carbonscott.github.io/ac/proofs/)**

## Install

```sh
git clone https://github.com/carbonscott/ac.git ~/codes/ac
cd ~/codes/ac
./install.sh --example
```

The installer links `ac` and `ac-popup` into `~/.local/bin`, creates the
store in `~/.config/ac` (`--example` fills it with a list of 44 terminal themes
and three text snippets, so you can try it at once), adds one `run-shell` line to `~/.tmux.conf`, and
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

For bash outside tmux, add this to `~/.bashrc` (needs bash 4+):

```sh
source ~/codes/ac/shell/ac.bash
```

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
        └── lorem.txt          and the first line is its note
```

```
ac add LIST WORD [#RRGGBB] [NOTE...]   add a word, or change its colour or note
ac add LIST NAME < FILE                set an entry's text, in a folder list
ac edit LIST NAME                      write an entry's text in $EDITOR; makes
                                       LIST a folder list if it is new
ac show LIST NAME                      print an entry's text
ac rm LIST NAME                        remove an entry
ac ls [LIST]                           show the lists, or the entries in one
ac rules                               show the rules, numbered
ac rule add LIST CONTEXT               offer LIST after text matching CONTEXT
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
newlines written `%0A`, tabs `%09` and `%` itself `%25`. It exits 0 when a rule
matched (even if no entry did) and 1 when none did, which makes it easy to
call from other tools.

Plain text was chosen over JSON or SQLite so the lists can carry comments, be
read on every key press by `awk` in a few milliseconds, and show one changed
line in a git diff. To keep the lists in a dotfiles repo, set `AC_HOME`, or
symlink the files: `ac add` and `ac rm` write through symlinks.

## How it works

```
Alt-/ ──► tmux binding (ac.tmux)
            ├─ pane runs vim/nvim ─► key goes to the editor ─► plugin/ac.vim
            │                                                  └─ ac complete ─► Vim's menu
            └─ anything else ──────► bin/ac-popup
                                      ├─ capture-pane: the text before the cursor
                                      ├─ ac complete --menu
                                      ├─ fzf in display-popup, under the word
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
`g:ac_command`, `g:ac_key`, `g:ac_no_mappings` (see `plugin/ac.vim`).

On macOS, Terminal and iTerm2 type `÷` for Option-/ unless the profile sends
Option as Meta (Terminal: Settings, Profiles, Keyboard, "Use Option as Meta
key").

## Requirements

| | Needs | Tested with | For |
|---|---|---|---|
| bash | 3.2+ | 3.2 (macOS), 5.2, 5.3 | `ac` and `ac-popup` |
| tmux | 3.2+ (`display-popup`) | 3.4, 3.6, 3.8 (macOS) | Alt-/ outside Vim |
| fzf | | 0.67, 0.74, 0.75 | the menu when there are several matches |
| Vim / Neovim | Vim 8.2+, Neovim 0.5+ (`autocmd ++once`) | Vim 9.1, Neovim 0.9, 0.11, 0.12 | the editor plugin |
| bash | 4.0+ (`READLINE_LINE`) | 5.2, 5.3 | only `shell/ac.bash`, for bash outside tmux |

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
bash, joined into one line for the Python CLI, and put in by Vim and Neovim. CI runs it all on Ubuntu, and on macOS under
its own bash 3.2. `proof/` holds the scripts behind the
[proof pages](https://carbonscott.github.io/ac/proofs/).

## Uninstall

```sh
rm ~/.local/bin/ac ~/.local/bin/ac-popup
rm ~/.local/share/nvim/site/pack/ac/start/ac ~/.vim/pack/ac/start/ac
# delete the run-shell line for ac.tmux from ~/.tmux.conf
# your lists stay in ~/.config/ac until you remove them
```
