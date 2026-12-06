#!/usr/bin/env bash
# Record one unedited take of ac working end to end, for the proof page.
#
#   proof/end-to-end/run.sh OUT_DIR
#
# Installs ac into a throwaway home (OUT_DIR/home), then types into a real
# terminal, as a person would: asciinema records a login shell inside a
# bare tmux (no ac binding), and that shell starts the "user's" tmux. Keys go
# in through the recording terminal, so tmux key bindings fire for real.
# Writes OUT_DIR/demo.cast, chapters.txt, shots/*.ansi (pane snapshots with
# colours) and readback.json.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
OUT=$(mkdir -p "${1:?usage: run.sh OUT_DIR}" && cd "$1" && pwd)
H=$OUT/home

# --- the throwaway home --------------------------------------------------------
rm -rf "$H" "$OUT/shots" "$OUT/sock" "$OUT/chapters.txt" "$OUT/demo.cast" "$OUT/readback.json"
mkdir -p "$H/codes" "$H/bin" "$OUT/shots" "$OUT/sock"
ln -s "$repo" "$H/codes/ac"
# `vim` in this home is real Vim (on this host the vim command is Neovim).
printf '#!/bin/sh\nexec vim.basic "$@"\n' > "$H/bin/vim" && chmod +x "$H/bin/vim"
cat > "$H/.bashrc" <<'EOF'
case ${TMUX-} in *acrec*) unset TMUX TMUX_PANE ;; esac   # the recorder's tmux is not "ours"
export PATH="$HOME/bin:$HOME/.local/bin:$PATH" LANG=C.UTF-8
PS1='\[\e[2m\]\D{%H:%M:%S}\[\e[0m\] \w \$ '
HISTFILE=$HOME/.bash_history HISTTIMEFORMAT='%F %T ' PROMPT_COMMAND='history -a'
EOF
printf '. ~/.bashrc\n' > "$H/.bash_profile"
touch "$H/.hushlogin" "$H/.sudo_as_admin_successful"   # no login banners
cat > "$H/.tmux.conf" <<'EOF'
set -s escape-time 10
set -g default-terminal tmux-256color
set -as terminal-features ',tmux-256color:RGB'
set -g status-style 'bg=#e8a860,fg=#171412'
set -g status-left '[#S] '
set -g status-right ' %H:%M %d-%b-%y '
set -g display-time 2000
EOF
printf 'set -g status off\nset -g default-terminal tmux-256color\nset -as terminal-features ",tmux-256color:RGB"\n' > "$OUT/rec.conf"

export TMUX_TMPDIR=$OUT/sock LANG=C.UTF-8
unset TMUX TMUX_PANE
R() { tmux -L acrec "$@"; }
D() { tmux -L acdemo "$@"; }
cleanup() { D kill-server 2> /dev/null; R kill-server 2> /dev/null; }
trap cleanup EXIT

# --- driving the terminal ------------------------------------------------------
key() { R send-keys -t rec "$@"; }
typ() { local s=$1 i; for ((i = 0; i < ${#s}; i++)); do R send-keys -t rec -l -- "${s:i:1}"; sleep 0.035; done; }
screen() { R capture-pane -p -t rec; }
cur() { local cy; cy=$(R display -p -t rec '#{cursor_y}'); R capture-pane -p -t rec -S "$cy" -E "$cy" | sed 's/ *$//'; }
fail() { echo "run.sh: timed out waiting for: $1" >&2; echo "--- screen:" >&2; screen >&2; exit 1; }
see() { local i=0; while [ $i -lt 150 ]; do screen | grep -qF -- "$1" && return 0; sleep 0.1; i=$((i + 1)); done; fail "$1"; }
gone() { local i=0; while [ $i -lt 150 ]; do screen | grep -qF -- "$1" || return 0; sleep 0.1; i=$((i + 1)); done; fail "gone: $1"; }
line() { local i=0; while [ $i -lt 150 ]; do case "$(cur)" in *"$1") return 0 ;; esac; sleep 0.1; i=$((i + 1)); done; fail "cursor line ending '$1' (have '$(cur)')"; }
prompt() { line '$'; }
run() { typ "$1"; sleep 0.3; key Enter; prompt; sleep "${2:-1.2}"; }
chapter() { printf '%s\t%s\n' "$(date +%s.%N)" "$1" >> "$OUT/chapters.txt"; sleep 0.4; }
snap() { # name: what the viewer sees right now, with colours and the cursor
    R capture-pane -p -e -t rec > "$OUT/shots/$1.ansi"
    printf '%s %s %s\n' "$(date +%s)" "$(date '+%H:%M:%S %Z')" "$(R display -p -t rec '#{cursor_x} #{cursor_y}')" > "$OUT/shots/$1.meta"
}

# --- start recording -----------------------------------------------------------
R -f "$OUT/rec.conf" new-session -d -s rec -x 110 -y 30 \
    "cd '$H' && HOME='$H' asciinema rec -q --overwrite -c 'bash --login' '$OUT/demo.cast'"
sleep 1.5; prompt

chapter "Where and what: host, user, time, commit, versions"
run "date '+%Y-%m-%d %H:%M:%S %Z'; hostname; whoami"
run 'echo "HOME=$HOME"   # a throwaway home for this run'
run 'git -C ~/codes/ac log -1 --format="ac at %h: %s"'
run 'tmux -V; fzf --version | cut -d" " -f1; nvim --version | head -1; vim --version | head -1; bash --version | head -1' 2
key C-l; prompt

chapter "Install into the throwaway home"
run 'cd ~/codes/ac && ./install.sh --example' 2.5
snap install
run 'tail -2 ~/.tmux.conf' 1.5
key C-l; prompt

chapter "Start tmux; the store is ac's own folder"
typ 'tmux -L acdemo new -s demo'; key Enter
see '[demo]'; prompt; sleep 0.5
run 'ac rules' 1
run 'ac ls' 1.5
chapter "Edit the store with ac itself"
run "ac add themes harbour-night '#225588' dark, mine" 1
run 'ac ls themes | grep -E "^(WORD|harbour)"' 2
snap store
key C-l; prompt

chapter "bash: one match is typed at once"
typ 'export TERM_THEME=harb'; line 'TERM_THEME=harb'; sleep 0.6
key M-/; line 'TERM_THEME=harbour-night'; sleep 0.8
snap bash-one
key Enter; prompt
run 'echo "TERM_THEME is $TERM_THEME"' 1.2

chapter "bash: two matches open a popup under the word"
typ 'export BG_COLOR="'; line 'BG_COLOR="'; sleep 0.5
key M-/; see 'use light colours'; sleep 1
snap bash-popup
typ li; see '> li'; sleep 0.6; key Enter; gone '┌'; line 'BG_COLOR="light'; sleep 0.5
typ '"'; key Enter; prompt
run 'echo "BG_COLOR is $BG_COLOR"' 1.2
key C-l; prompt

chapter "A throwaway CLI with no completion of its own"
run 'cat ~/codes/ac/proof/end-to-end/mytool.py | head -3' 1.5
typ 'python3 ~/codes/ac/proof/end-to-end/mytool.py'; key Enter; line 'mytool>'; sleep 0.6
typ 'theme '; line 'mytool> theme'; sleep 0.5
key M-/; see 'light, Conway'; sleep 1.2
snap tool-popup
typ 'light coa'; see '> light coa'; sleep 1.2
snap tool-fuzzy
key Enter; gone '┌'; line 'mytool> theme coastal-linen'; sleep 0.8
key Enter; see "received: 'theme coastal-linen'"; line 'mytool>'; sleep 0.6
snap tool-typed

chapter "One match, no rule, Esc"
typ 'theme sonoran-d'; line 'theme sonoran-d'; sleep 0.5
key M-/; line 'mytool> theme sonoran-dusk'; sleep 0.8; key Enter; line 'mytool>'
typ 'hello'; line 'mytool> hello'; sleep 0.4
key M-/; see 'ac: nothing to complete here'; sleep 0.3
snap tool-norule
sleep 0.8; key Enter; line 'mytool>'
typ 'theme '; line 'mytool> theme'; key M-/; see 'light, Conway'; sleep 1
key Escape; gone '┌'; sleep 0.5; key Enter; see "received: 'theme '"; line 'mytool>'; sleep 0.8

chapter "At the bottom of the pane the popup opens above"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13; do key Enter; sleep 0.05; done
line 'mytool>'; sleep 0.5
typ 'theme '; line 'mytool> theme'; key M-/; see 'light, Conway'; sleep 0.6
typ nocturne; see '> nocturne'; sleep 1
snap tool-bottom
key Enter; gone '┌'; line 'mytool> theme nocturne-rose'; sleep 0.5; key Enter; line 'mytool>'; sleep 0.8
key C-d; prompt; key C-l; prompt

chapter "A split pane: the popup sits under the word"
key C-b; key %; sleep 0.8; prompt
typ 'python3 ~/codes/ac/proof/end-to-end/mytool.py'; key Enter; line 'mytool>'; sleep 0.5
typ 'theme mer'; line 'mytool> theme mer'; sleep 0.4
key M-/; see 'merino-light'; sleep 0.6
typ light; see '> merlight'; sleep 1
snap split
key Enter; gone '┌'; line 'mytool> theme merino-light'; sleep 0.5; key Enter; line 'mytool>'; sleep 1
key C-d; prompt; key C-d; sleep 0.8; prompt; key C-l; prompt

chapter "Neovim: tmux hands over the key; Vim's own menu"
typ 'nvim ~/demo-nvim.sh'; key Enter; see '0,0-1'; sleep 1
key i; typ 'export TERM_THEME=me'; see 'TERM_THEME=me'; sleep 0.5
key M-/; see 'light, Rex'; sleep 1.2
snap nvim-menu
key C-n; see 'TERM_THEME=merino-light'; sleep 0.8; key C-y; sleep 0.4
key Enter; typ 'export BG_COLOR=l'; sleep 0.4; key Escape; sleep 0.6
chapter "Neovim, Normal mode: Alt-/ appends, then completes"
key M-/; see 'BG_COLOR=light'; sleep 1
snap nvim-normal
key Escape; typ ':wq'; key Enter; prompt; sleep 0.5
run 'cat ~/demo-nvim.sh' 1.5
key C-l; prompt

chapter "Vim 9.1: the same plugin, the same menu"
typ 'vim ~/demo-vim.sh'; key Enter; see 'demo-vim.sh'; sleep 1
key i; typ 'export TERM_THEME=sil'; see 'TERM_THEME=sil'; sleep 0.5
key M-/; see 'light, Rex'; sleep 1
key C-n; see 'TERM_THEME=silver-point-light'; sleep 0.8
snap vim-menu
key C-y; sleep 0.3; key Escape; typ ':wq'; key Enter; prompt; sleep 0.5
run 'cat ~/demo-vim.sh' 1.5

chapter "bash outside tmux: shell/ac.bash"
key C-b; key d; see '[detached'; prompt; sleep 0.5
key C-l; prompt
run 'tmux -L acdemo ls   # detached: this shell is outside it' 1
run 'source ~/codes/ac/shell/ac.bash' 0.8
typ 'export TERM_THEME=s'; line 'TERM_THEME=s'; sleep 0.5
key M-/; see 'sunlit-parchment'; line 'TERM_THEME=s'; sleep 0.8
typ 'ilver-point-l'; line 'TERM_THEME=silver-point-l'; sleep 1
snap outside
key Enter; line 'TERM_THEME=silver-point-light'; sleep 0.6; key Enter; prompt
run 'echo "TERM_THEME is $TERM_THEME"' 1.2
key C-l; prompt

chapter "Read-back, with no ac code"
typ 'PROOF_OUT=~ python3 -I ~/codes/ac/proof/end-to-end/readback.py'; key Enter; see ' PASS'; prompt; sleep 2.5
snap readback
cp "$H/readback.json" "$OUT/readback.json"
key C-l; prompt

chapter "The full test suite: 114 checks"
typ '~/codes/ac/test/run.sh 2>&1 | grep -E "^# |^not ok"'; key Enter
i=0; while [ $i -lt 900 ] && ! screen | grep -qE '# (all passed|FAILED)'; do sleep 0.2; i=$((i + 1)); done
prompt; sleep 2
snap suite

chapter "End"
typ 'exit'; key Enter
i=0; while [ $i -lt 50 ] && R has-session -t rec 2> /dev/null; do sleep 0.1; i=$((i + 1)); done
echo "recorded: $OUT/demo.cast ($(wc -l < "$OUT/demo.cast") events), $(ls "$OUT/shots" | grep -c ansi) snapshots"
