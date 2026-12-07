#!/usr/bin/env bash
# One recorded take of computed snippets (programs) working end to end.
#
#   proof/computed-snippets/run.sh OUT_DIR
#
# Installs ac into a throwaway home (OUT_DIR/home) and types into a real
# terminal, as a person would: asciinema records a login shell inside a bare
# tmux (no ac binding), and that shell starts the "user's" tmux, so tmux's key
# bindings fire for real. A demo git repo with three fixed commits gives
# known answers for the programs. One step uses the real Claude Code, with
# the real home for its login, and sends it one message (model haiku).
# Writes OUT_DIR/demo.cast, chapters.txt, shots/*.ansi (pane snapshots with
# colours) and readback.json.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
OUT=$(mkdir -p "${1:?usage: run.sh OUT_DIR}" && cd "$1" && pwd)
H=$OUT/home
REAL_HOME=$HOME

# --- the throwaway home --------------------------------------------------------
rm -rf "$H" "$OUT/shots" "$OUT/sock" "$OUT/chapters.txt" "$OUT/demo.cast" "$OUT/readback.json"
mkdir -p "$H/codes" "$H/bin" "$H/samples" "$H/work/apollo" "$OUT/shots" "$OUT/sock"
ln -s "$repo" "$H/codes/ac"
printf '#!/bin/sh\nexec vim.basic "$@"\n' > "$H/bin/vim" && chmod +x "$H/bin/vim"   # real Vim (vim is Neovim here)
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
printf "export CLAUDE_DIR='%s' CLAUDE_CWD='%s'\n" "$REAL_HOME/.claude/projects" "$H/work/apollo" >> "$H/.bashrc"
printf '. ~/.bashrc\n' > "$H/.bash_profile"
touch "$H/.hushlogin" "$H/.sudo_as_admin_successful"
printf 'source $VIMRUNTIME/defaults.vim\nset laststatus=2\n' > "$H/.vimrc"
cat > "$H/.tmux.conf" <<'EOF'
set -s escape-time 10
set -g default-terminal tmux-256color
set -as terminal-features ',tmux-256color:RGB'
set -g status-style 'bg=#e8a860,fg=#171412'
set -g status-left '[#S] '
set -g status-right ' %H:%M %d-%b-%y '
set -g display-time 2500
EOF
# The programs this take adds with ac add --run (uuid is written in Vim).
cat > "$H/samples/calc.py" <<'EOF'
#!/usr/bin/env python3
# arithmetic, as in ;;calc:17*23
import re, sys
e = sys.argv[1].replace("^", "**")
if not re.fullmatch(r"[0-9.+*/%() -]+", e):
    sys.exit("calc: only numbers and + - * / % ^ ( )")
print(eval(e))
EOF
cat > "$H/samples/ts.py" <<'EOF'
#!/usr/bin/env python3
# epoch seconds to a local date: ;;ts:1796600000
import sys, datetime
t = datetime.datetime.fromtimestamp(int(sys.argv[1])).astimezone()
print(t.strftime("%Y-%m-%d %H:%M:%S %Z"))
EOF
printf '# the git branch here\ngit branch --show-current\n' > "$H/samples/branch.sh"
printf '# the last three commits here\ngit log --oneline -3\n' > "$H/samples/log.sh"
printf '# $PROJECT, and the folder it runs in\nprintf "%%s in %%s\\n" "${PROJECT:-no PROJECT}" "${PWD/#$HOME/\\~}"\n' > "$H/samples/where.sh"
printf '# never finishes: shows the 5 s limit\nsleep 30\n' > "$H/samples/slow.sh"
# A demo repo whose commits, and so their hashes, are fixed.
(
    cd "$H/work/apollo" && git init -q -b feature/login
    export GIT_AUTHOR_NAME=Ada GIT_AUTHOR_EMAIL=ada@example.org GIT_COMMITTER_NAME=Ada GIT_COMMITTER_EMAIL=ada@example.org
    n=0
    for msg in "Add the login form" "Check email addresses before sending" "Show a spinner while signing in"; do
        n=$((n + 1)); printf '%s\n' "$msg" >> CHANGES
        git add CHANGES
        GIT_AUTHOR_DATE="2026-12-0${n}T09:00:00Z" GIT_COMMITTER_DATE="2026-12-0${n}T09:00:00Z" git commit -q -m "$msg"
    done
)
printf 'set -g status off\nset -g default-terminal tmux-256color\nset -as terminal-features ",tmux-256color:RGB"\n' > "$OUT/rec.conf"

export TMUX_TMPDIR=$OUT/sock LANG=C.UTF-8
unset TMUX TMUX_PANE
R() { tmux -L acrec "$@"; }
D() { tmux -L acdemo "$@"; }
cleanup() { D kill-server 2> /dev/null; R kill-server 2> /dev/null; }
trap cleanup EXIT

# --- driving the terminal ------------------------------------------------------
key() { R send-keys -t rec "$@"; }
typ() { # as if typed, a key at a time; tmux would read a lone ; as a separator
    local s=$1 i c
    for ((i = 0; i < ${#s}; i++)); do
        c=${s:i:1}
        if [ "$c" = ';' ]; then R send-keys -t rec -l -- '\;'; else R send-keys -t rec -l -- "$c"; fi
        sleep 0.02
    done
    sleep 0.2
}
screen() { R capture-pane -p -t rec; }
cur() { local cy; cy=$(R display -p -t rec '#{cursor_y}'); R capture-pane -p -t rec -S "$cy" -E "$cy" | sed 's/ *$//'; }
fail() { echo "run.sh: timed out waiting for: $1" >&2; echo "--- screen:" >&2; screen >&2; exit 1; }
see() { local i=0; while [ $i -lt ${2:-150} ]; do screen | grep -qF -- "$1" && return 0; sleep 0.1; i=$((i + 1)); done; fail "$1"; }
gone() { local i=0; while [ $i -lt 150 ]; do screen | grep -qF -- "$1" || return 0; sleep 0.1; i=$((i + 1)); done; fail "gone: $1"; }
line() { local i=0; while [ $i -lt 150 ]; do case "$(cur)" in *"$1") return 0 ;; esac; sleep 0.1; i=$((i + 1)); done; fail "cursor line ending '$1' (have '$(cur)')"; }
prompt() { line '$'; }
run() { typ "$1"; key Enter; prompt; sleep "${2:-1}"; }
settle() { # wait until the screen has not changed for 2 s (at most 60 s)
    local a b i=0; a=$(screen)
    while [ $i -lt 30 ]; do sleep 2; b=$(screen); [ "$a" = "$b" ] && return 0; a=$b; i=$((i + 1)); done
}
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
run 'git -C ~/codes/ac log -1 --format="ac at %h: %s"'
run 'tmux -V; fzf --version | cut -d" " -f1; nvim --version | head -1; vim --version | head -1; bash --version | head -1; python3 --version; claude-real --version' 2
snap versions
key C-l; prompt

chapter "Install; a demo repo with three fixed commits"
run 'cd ~/codes/ac && ./install.sh --example > /dev/null && cd' 1.5
typ 'tmux -L acdemo new -s demo'; key Enter
see '[demo]'; prompt; sleep 0.5
run 'cd ~/work/apollo && git log --oneline && git branch --show-current' 1.5
key C-l; prompt

chapter "Programs in the store: ac add --run, ac edit --run, ac ls, ac run"
run 'ls ~/samples; cat ~/samples/calc.py' 1.5
run 'for f in ~/samples/*; do n=${f##*/}; ac add --run text-snippets "${n%.*}" < "$f"; done' 1.5
key C-l; prompt
typ 'ac edit --run text-snippets uuid'; key Enter; see 'uuid.txt'; sleep 0.6
key i; typ '# a new random id'; key Enter; typ 'uuidgen | tr A-Z a-z'
sleep 0.5; key Escape; sleep 0.4
snap edit-run
typ ':wq'; key Enter; prompt; sleep 0.8
key C-l; prompt
run 'ac ls text-snippets' 1
run "ac run text-snippets calc '17*23'" 0.8
run 'ac run text-snippets branch' 1.2
snap store
key C-l; prompt

chapter "A CLI with no completion: a program with an argument runs at once"
typ 'python3 ~/codes/ac/test/mytool.py'; key Enter; line 'mytool>'; sleep 0.5
typ 'total: ;;calc:17*23'; line 'mytool> total: ;;calc:17*23'; sleep 0.5
key M-/; line 'mytool> total: 391'; sleep 0.8
snap tool-calc
key Enter; see "received: 'total: 391'"; line 'mytool>'; sleep 0.5

chapter "The menu marks programs with ▶, and the preview says where they run"
typ ';;'; line 'mytool> ;;'
key M-/; see 'bash-script'; sleep 0.8
typ 'br'; see 'runs when picked'; sleep 1.2
snap tool-menu
key Enter; gone '┌'; line 'mytool> feature/login'; sleep 0.8
key Enter; see "received: 'feature/login'"; line 'mytool>'; sleep 0.4
typ 'notes: ;;log'; line 'mytool> notes: ;;log'
key M-/; see 'Show a spinner'; sleep 1
snap tool-log
key Enter; see "received: 'notes: "; line 'mytool>'; sleep 0.6

chapter "Failures: a bad argument shows why; a program that never ends is stopped at 5 s"
typ 'when: ;;ts:abc'; line 'mytool> when: ;;ts:abc'
key M-/; see 'ac: ts failed'; sleep 0.3
snap tool-fail
sleep 2.6
key BSpace; key BSpace; key BSpace; typ '1796600000'; line 'mytool> when: ;;ts:1796600000'
key M-/; line 'mytool> when: 2026-12-06 23:33:20 UTC'; sleep 0.8
key Enter; see "received: 'when: 2026"; line 'mytool>'; sleep 0.4
typ ';;slow'; line 'mytool> ;;slow'
key M-/; see 'timed out after 5 s' 100; sleep 0.3
snap tool-timeout
sleep 2.6
run_left=$(ps -eo args | grep -c '[s]leep 30$')
key C-u; key C-d; prompt; sleep 0.4
key C-l; prompt

chapter "bash in tmux: the popup runs programs without the pane's exports"
run 'export PROJECT=apollo-prod' 0.4
typ "echo ';;where"; line "\$ echo ';;where"
key M-/; line "\$ echo 'no PROJECT in ~/work/apollo"; sleep 0.8
snap bash-popup
typ "' > ~/where-popup.txt"; key Enter; prompt; sleep 0.5

chapter "Source ac.bash: now this shell takes Alt-/, and programs see its exports"
run 'source ~/codes/ac/shell/ac.bash' 0.5
run 'echo "this shell: $$, the pane'"'"'s @ac-bash: $(tmux show -pv @ac-bash)" | tee ~/handoff-pid.txt' 0.8
typ "echo ';;where"; line "\$ echo ';;where"
key M-/; line "\$ echo 'apollo-prod in ~/work/apollo"; sleep 0.8
snap bash-handoff
typ "' > ~/where-shell.txt"; key Enter; prompt; sleep 0.4
run 'cat ~/where-popup.txt ~/where-shell.txt' 1.2
key C-l; prompt
typ "printf '%s\\n' \";;"; line ';;'
key M-/; see 'bash-script'; sleep 0.6
typ 'log'; see 'runs when picked'; sleep 1.2
snap bash-menu
key Enter; see 'Show a spinner'; sleep 0.6
typ '" > ~/bash-log.txt'; key Enter; prompt; sleep 0.3
run 'diff <(git log --oneline -3) ~/bash-log.txt && echo "same as git log"' 1.2
snap bash-same
key C-l; prompt

chapter "Vim 9.1: one program runs at once; from the menu it runs when taken"
typ 'vim NOTES.md'; key Enter; see 'NOTES.md'; sleep 0.8
key i; typ 'Release notes for ;;branch'; sleep 0.3
key M-/; see 'Release notes for feature/login'; sleep 0.6
key Enter; key Enter; typ ';;'; sleep 0.3
key M-/; see 'lorem'; sleep 0.5
key Down; sleep 0.25; key Down; sleep 0.25; key Down; sleep 0.25; key Down; see 'runs when picked'; sleep 1
snap vim-menu
key C-y; see 'Show a spinner'; sleep 0.6
key Enter; typ 'Tagged at ;;ts:abc'; sleep 0.3
key M-/; see 'ac: ts failed'; sleep 0.8
snap vim-fail
key BSpace; key BSpace; key BSpace; typ '1796600000'
key M-/; see 'Tagged at 2026-12-06 23:33:20 UTC'; sleep 0.8
key Escape; sleep 0.3
snap vim-done
typ ':wq'; key Enter; prompt; key C-l; prompt

chapter "Neovim 0.9: ;;now and ;;uuid, each the only match"
typ 'nvim stamp.txt'; key Enter; see 'stamp.txt'; sleep 0.8
key i; typ 'Built ;;now'; sleep 0.3
key M-/; see 'Built 20'; sleep 0.5
key Enter; typ 'id: ;;uuid'; sleep 0.3
key M-/; sleep 1; key Escape; sleep 0.3
snap nvim-done
typ ':wq'; key Enter; prompt
run 'cat stamp.txt' 1
key C-l; prompt

chapter "Claude Code: ;;log puts the repo's last commits into its prompt"
typ 'claude-real --model haiku'; key Enter
i=0                                     # a new folder asks to be trusted first
while [ $i -lt 300 ] && ! screen | grep -q 'shift+tab'; do
    if screen | grep -q 'trust this folder'; then sleep 0.5; key Down; sleep 0.3; key Enter; sleep 1; fi
    sleep 0.1; i=$((i + 1))
done
see 'shift+tab'; sleep 2
typ 'Count the commits listed below and reply with only that number: ;;log'; sleep 0.4
key M-/; see 'Add the login form'; sleep 1
snap claude-pasted
key Enter; i=0
while [ $i -lt 600 ] && ! screen | grep -q '⏺'; do sleep 0.1; i=$((i + 1)); done
settle
snap claude-reply
key C-c; sleep 0.4; key C-c; prompt; sleep 0.5
key C-l; prompt

chapter "bash outside tmux: ac.bash runs a program in the line"
key C-b; key d; see '[detached'; prompt; sleep 0.5; key C-l; prompt
run 'source ~/codes/ac/shell/ac.bash; cd ~/work/apollo' 0.5
typ 'echo ;;calc:6*7'; line '$ echo ;;calc:6*7'
key M-/; line '$ echo 42'; sleep 0.6
typ ' > ~/outside.txt'; sleep 0.3
snap outside
key Enter; prompt; sleep 0.3
key C-l; prompt

chapter "Read-back, with no ac code"
typ "RUN_LEFT=$run_left PROOF_OUT=~ python3 -I ~/codes/ac/proof/computed-snippets/readback.py"; key Enter
see ' PASS'; prompt; sleep 1.5
snap readback
cp "$H/readback.json" "$OUT/readback.json"
key C-l; prompt

chapter "The full test suite"
typ '~/codes/ac/test/run.sh 2>&1 | grep -E "^# |^not ok"'; key Enter
i=0; while [ $i -lt 2500 ] && ! screen | grep -qE '# (all passed|FAILED)'; do sleep 0.2; i=$((i + 1)); done
prompt; sleep 1.5
snap suite
chapter "End"
typ 'exit'; key Enter
sleep 1.5
echo "done: $(ls "$OUT/shots" | grep -c ansi) snapshots; cast $(wc -c < "$OUT/demo.cast") bytes"
