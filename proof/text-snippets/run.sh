#!/usr/bin/env bash
# One take of text snippets working end to end, for the proof page.
#
#   proof/text-snippets/run.sh OUT_DIR
#
# Installs ac into a throwaway home (OUT_DIR/home), then types into a real
# terminal, as a person would: a login shell runs in a bare tmux (no ac
# binding), and that shell starts the "user's" tmux. Keys go in through that
# terminal, so tmux's key bindings fire for real. No screencast this time.
# One step uses the real Claude Code, with the real home for its login, and
# sends it one message (model haiku) so its own transcript can be read back.
# Writes OUT_DIR/shots/*.ansi (pane snapshots with colours), marks.txt,
# readback.json.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
OUT=$(mkdir -p "${1:?usage: run.sh OUT_DIR}" && cd "$1" && pwd)
H=$OUT/home
REAL_HOME=$HOME

# --- the throwaway home --------------------------------------------------------
rm -rf "$H" "$OUT/shots" "$OUT/sock" "$OUT/old" "$OUT/marks.txt" "$OUT/readback.json"
mkdir -p "$H/codes" "$H/bin" "$OUT/shots" "$OUT/sock" "$OUT/old"
ln -s "$repo" "$H/codes/ac"
printf '#!/bin/sh\nexec vim.basic "$@"\n' > "$H/bin/vim" && chmod +x "$H/bin/vim"   # real Vim (vim is Neovim here)
# Claude Code needs the real home for its login; nothing else in the take does.
cat > "$H/bin/claude-real" <<EOF
#!/bin/sh
exec env -i HOME='$REAL_HOME' PATH='$REAL_HOME/.local/bin:/usr/local/bin:/usr/bin:/bin' TERM="\$TERM" LANG=C.UTF-8 claude "\$@"
EOF
chmod +x "$H/bin/claude-real"
cat > "$H/.bashrc" <<'EOF'
case ${TMUX-} in *acrec*) unset TMUX TMUX_PANE ;; esac   # the recorder's tmux is not "ours"
export PATH="$HOME/bin:$HOME/.local/bin:$PATH" LANG=C.UTF-8 EDITOR=vim MYTOOL_LOG=$HOME/mytool.log
PS1='\[\e[2m\]\D{%H:%M:%S}\[\e[0m\] \w \$ '
EOF
# For the read-back: where Claude Code keeps its transcripts, and the folder it ran in.
printf "export CLAUDE_DIR='%s' CLAUDE_CWD='%s'\n" "$REAL_HOME/.claude/projects" "$H/work" >> "$H/.bashrc"
printf '. ~/.bashrc\n' > "$H/.bash_profile"
touch "$H/.hushlogin"
printf 'source $VIMRUNTIME/defaults.vim\nset laststatus=2\n' > "$H/.vimrc"   # a status line naming the file
cat > "$H/.tmux.conf" <<'EOF'
set -s escape-time 10
set -g default-terminal tmux-256color
set -as terminal-features ',tmux-256color:RGB'
set -g status-style 'bg=#e8a860,fg=#171412'
set -g status-left '[#S] '
set -g status-right ' %H:%M %d-%b-%y '
set -g display-time 2500
EOF
# A prompt for Claude Code whose answer can be checked word for word.
cat > "$H/echo-back.txt" <<'EOF'
Repeat this whole message back to me, word for word, inside one code block, and say nothing else.

This second paragraph comes after a blank line.
Its last word is zephyr.
EOF
# The "before" builds for the two fixes found while proving this.
git -C "$repo" show 9291098:bin/ac-popup > "$OUT/old/ac-popup"; chmod +x "$OUT/old/ac-popup"
ln -s "$repo/bin/ac" "$OUT/old/ac"
git -C "$repo" show a8c676d:bin/ac > "$OUT/old/ac-before-nbsp"; chmod +x "$OUT/old/ac-before-nbsp"
printf 'set -g status off\nset -g default-terminal tmux-256color\nset -as terminal-features ",tmux-256color:RGB"\n' > "$OUT/rec.conf"

export TMUX_TMPDIR=$OUT/sock LANG=C.UTF-8
unset TMUX TMUX_PANE
R() { tmux -L acrec "$@"; }
D() { tmux -L acdemo "$@"; }
cleanup() { D kill-server 2> /dev/null; R kill-server 2> /dev/null; }
trap cleanup EXIT

# --- driving the terminal ------------------------------------------------------
key() { R send-keys -t rec "$@"; }
typ() { # literal text; tmux would read a final ; as a command separator
    case $1 in *';') R send-keys -t rec -l -- "${1%;}\\;" ;; *) R send-keys -t rec -l -- "$1" ;; esac
    sleep 0.25
}
screen() { R capture-pane -p -t rec; }
cur() { local cy; cy=$(R display -p -t rec '#{cursor_y}'); R capture-pane -p -t rec -S "$cy" -E "$cy" | sed 's/ *$//'; }
fail() { echo "run.sh: timed out waiting for: $1" >&2; echo "--- screen:" >&2; screen >&2; exit 1; }
see() { local i=0; while [ $i -lt ${2:-150} ]; do screen | grep -qF -- "$1" && return 0; sleep 0.1; i=$((i + 1)); done; fail "$1"; }
gone() { local i=0; while [ $i -lt 150 ]; do screen | grep -qF -- "$1" || return 0; sleep 0.1; i=$((i + 1)); done; fail "gone: $1"; }
line() { local i=0; while [ $i -lt 150 ]; do case "$(cur)" in *"$1") return 0 ;; esac; sleep 0.1; i=$((i + 1)); done; fail "cursor line ending '$1' (have '$(cur)')"; }
prompt() { line '$'; }
run() { typ "$1"; key Enter; prompt; sleep "${2:-0.8}"; }
settle() { # wait until the screen has not changed for 2 s (at most 30 s)
    local a b i=0; a=$(screen)
    while [ $i -lt 30 ]; do sleep 2; b=$(screen); [ "$a" = "$b" ] && return 0; a=$b; i=$((i + 1)); done
}
mark() { printf '%s\t%s\n' "$(date +%s)" "$1" >> "$OUT/marks.txt"; }
snap() { # name: what the person sees right now, with colours and the cursor
    R capture-pane -p -e -t rec > "$OUT/shots/$1.ansi"
    printf '%s %s %s\n' "$(date +%s)" "$(date '+%H:%M:%S %Z')" "$(R display -p -t rec '#{cursor_x} #{cursor_y}')" > "$OUT/shots/$1.meta"
}

R -f "$OUT/rec.conf" new-session -d -s rec -x 110 -y 30 "cd '$H' && HOME='$H' bash --login"
sleep 1; prompt

mark "Where and what"
run "date '+%Y-%m-%d %H:%M:%S %Z'; hostname; whoami"
run 'git -C ~/codes/ac log -1 --format="ac at %h: %s"'
run 'tmux -V; fzf --version | cut -d" " -f1; nvim --version | head -1; vim --version | head -1; bash --version | head -1; claude --version' 2
key C-l; prompt

mark "Install; the example store has a folder list and a trigger rule"
run 'cd ~/codes/ac && ./install.sh --example > /dev/null && cd' 2
typ 'tmux -L acdemo new -s demo'; key Enter
see '[demo]'; prompt; sleep 0.5
run 'ac rules' 0.6
run 'ac ls' 0.6
run 'ac ls text-snippets' 0.8
snap store
key C-l; prompt

mark "Add snippets with ac itself: ac edit, ac add < file"
typ 'ac edit text-snippets standup'; key Enter; see 'standup.txt'; sleep 0.6
key i; typ 'Standup notes'; key Enter; key Enter; typ 'Yesterday: '; key Enter; typ 'Today: '; key Enter; typ 'Blocked on: '
sleep 0.6; key Escape; sleep 0.4
snap edit
typ ':wq'; key Enter; prompt; sleep 0.5
key C-l; prompt
run 'cat ~/echo-back.txt' 0.5
run 'ac add text-snippets echo-back < ~/echo-back.txt' 0.5
run 'ac show text-snippets standup' 0.5
run 'ac ls text-snippets' 1
snap added
key C-l; prompt

mark "A CLI that takes no paste: the text arrives as one line"
typ 'python3 ~/codes/ac/test/mytool.py'; key Enter; line 'mytool>'; sleep 0.5
typ ';;'; line 'mytool> ;;'
key M-/; see 'bash-script'; see 'standup'; sleep 1
snap tool-menu
typ 'lo'; see 'Duis aute'; sleep 0.8
key Enter; gone '┌'; see 'laborum.'; sleep 0.8
snap tool-joined
key Enter; see "received: 'Lorem"; line 'mytool>'; sleep 0.5
typ 'when: ;;da'; line 'when: ;;da'
key M-/; line "%S %Z'"; sleep 0.8
key Enter; see "received: \"when: date"; line 'mytool>'; sleep 0.6
snap tool-oneline

mark "The - fix, before and after"
key C-d; prompt; key C-l; prompt
typ 'python3 ~/codes/ac/test/mytool.py'; key Enter; line 'mytool>'; sleep 0.3
D bind-key -n M-/ run-shell -b "'$OUT/old/ac-popup' '#{pane_id}' '#{client_name}'"
typ 'theme merino'; line 'mytool> theme merino'
key M-/; see 'merino-dark'; typ 'dark'; see '> merinodark'; sleep 0.5; key Enter; gone '┌'; sleep 1
snap dash-before
key Enter; see "received: 'theme merino'"; line 'mytool>'
D run-shell "$repo/ac.tmux"
typ 'theme merino'; line 'mytool> theme merino'
key M-/; see 'merino-dark'; typ 'dark'; see '> merinodark'; sleep 0.5; key Enter; gone '┌'; line 'mytool> theme merino-dark'; sleep 0.6
snap dash-after
key Enter; see "received: 'theme merino-dark'"; line 'mytool>'; sleep 0.5
key C-d; prompt; key C-l; prompt

mark "bash 5.2 takes a paste whole"
typ "printf '%s\\n' \";;lo"; line ';;lo'
key M-/; see 'Duis aute'; sleep 1
snap bash-menu
key Enter; gone '┌'; see 'laborum.'; sleep 0.8
snap bash-pasted
typ '" > ~/bash-got.txt'; key Enter; prompt; sleep 0.5
run 'wc -l bash-got.txt; cmp <(ac show text-snippets lorem) bash-got.txt && echo "same bytes"' 1
snap bash-same
key C-l; prompt

mark "Vim 9.1: the text in a popup; Enter puts in every line"
typ 'vim ~/notes.md'; key Enter; see 'notes.md'; sleep 0.8
key i; typ '# Notes'; key Enter; key Enter; typ ';;lo'; sleep 0.3
key M-/; see 'Duis aute'; sleep 1
snap vim-menu
key Enter; sleep 0.6; key Escape; sleep 0.3
snap vim-done
typ ':wq'; key Enter; prompt; key C-l; prompt

mark "Neovim 0.9: the same menu; CTRL-Y takes the pick"
typ 'nvim ~/script.sh'; key Enter; see '0,0-1'; sleep 0.8
key i; typ ';;'; sleep 0.3
key M-/; see 'date-stamp'; sleep 0.6; key Down; sleep 0.8
snap nvim-menu
key C-y; sleep 0.6; key Escape; sleep 0.3
typ ':wq'; key Enter; prompt
run 'cat ~/script.sh' 1
snap nvim-done
key C-l; prompt

mark "Claude Code: before the no-break-space fix, and after"
mkdir -p "$H/work"
typ "cd ~/work && claude-real --model haiku"; key Enter
i=0                                     # a new folder asks to be trusted first
while [ $i -lt 300 ] && ! screen | grep -q 'shift+tab'; do
    if screen | grep -q 'trust this folder'; then sleep 0.5; key Down; sleep 0.3; key Enter; sleep 1; fi
    sleep 0.1; i=$((i + 1))
done
see 'shift+tab'; sleep 2
D set-environment -g AC_BIN "$OUT/old/ac-before-nbsp"
typ ';;ec'; sleep 0.5
key M-/; see 'ac: nothing to complete here'; sleep 0.3
snap claude-before
sleep 2.5; D set-environment -gu AC_BIN
key M-/; see 'zephyr'; sleep 1
snap claude-menu
key Enter; gone '┌'; see 'Pasted text'; sleep 1
snap claude-pasted
key Enter; i=0                         # the reply: Claude's marker, or zephyr a second time
while [ $i -lt 600 ] && ! screen | grep -q '⏺' && [ "$(screen | grep -c zephyr)" -lt 2 ]; do sleep 0.1; i=$((i + 1)); done
settle
snap claude-reply
key C-c; sleep 0.4; key C-c; prompt; sleep 0.5
key C-l; run 'cd' 0.3

mark "bash outside tmux: shell/ac.bash puts the text in the line"
key C-b; key d; see '[detached'; prompt; sleep 0.5; key C-l; prompt
run 'source ~/codes/ac/shell/ac.bash' 0.5
typ "printf '%s\\n' \";;st"; line ';;st'
key M-/; see 'Blocked on'; sleep 1
snap outside-menu
key Enter; see 'Blocked on:'; sleep 0.6
typ '" > ~/outside-got.txt'; key Enter; prompt; sleep 0.3
run 'cmp <(ac show text-snippets standup) outside-got.txt && echo "same bytes"' 1
snap outside-same
key C-l; prompt

mark "Read-back, with no ac code"
typ 'PROOF_OUT=~ python3 -I ~/codes/ac/proof/text-snippets/readback.py'; key Enter
see ' PASS'; prompt; sleep 1.5
snap readback
cp "$H/readback.json" "$OUT/readback.json"
key C-l; prompt

mark "The full test suite"
typ '~/codes/ac/test/run.sh 2>&1 | grep -E "^# |^not ok"'; key Enter
i=0; while [ $i -lt 1500 ] && ! screen | grep -qE '# (all passed|FAILED)'; do sleep 0.2; i=$((i + 1)); done
prompt; sleep 1.5
snap suite
mark "End"
typ 'exit'; key Enter
sleep 1
echo "done: $(ls "$OUT/shots" | grep -c ansi) snapshots in $OUT/shots"
