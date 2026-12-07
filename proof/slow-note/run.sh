#!/usr/bin/env bash
# One recorded take of the slow-program note working end to end.
#
#   proof/slow-note/run.sh OUT_DIR
#
# Installs ac into a throwaway home (OUT_DIR/home) and types into a real
# terminal, as a person would: asciinema records a login shell inside a bare
# tmux (no ac binding), and that shell starts the "user's" tmux, so tmux's key
# bindings fire for real. The programs have known outcomes: a uv script that
# needs pandas, run first with an empty uv cache; report (8 s); nap (3 s);
# slow (never ends). Writes OUT_DIR/demo.cast, chapters.txt, shots/*.ansi
# (pane snapshots with colours), readback.json, and in the home the files the
# read-back checks: the CLI's log, saved files, timings and process counts.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
OUT=$(mkdir -p "${1:?usage: run.sh OUT_DIR}" && cd "$1" && pwd)
H=$OUT/home

# --- the throwaway home --------------------------------------------------------
rm -rf "$H" "$OUT/shots" "$OUT/sock" "$OUT/chapters.txt" "$OUT/demo.cast" "$OUT/readback.json"
mkdir -p "$H/codes" "$H/bin" "$H/samples" "$H/work" "$OUT/shots" "$OUT/sock"
ln -s "$repo" "$H/codes/ac"
printf '#!/bin/sh\nexec vim.basic "$@"\n' > "$H/bin/vim" && chmod +x "$H/bin/vim"   # real Vim (vim is Neovim here)
cat > "$H/.bashrc" <<'EOF'
case ${TMUX-} in *acrec*) unset TMUX TMUX_PANE ;; esac   # the recorder's tmux is not "ours"
export PATH="$HOME/bin:$HOME/.local/bin:$PATH" LANG=C.UTF-8 EDITOR=vim MYTOOL_LOG=$HOME/mytool.log
export UV_CACHE_DIR=$HOME/.cache/uv            # empty at the start: uv must install pandas
PS1='\[\e[2m\]\D{%H:%M:%S}\[\e[0m\] \w \$ '
EOF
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
set -g display-time 3000
EOF
cat > "$H/samples/stats.py" <<'EOF'
#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["pandas"]
# ///
# summary statistics of numbers: ;;stats:3,1,2
import sys, pandas as pd
s = pd.Series([float(x) for x in sys.argv[1].split(",")])
print(f"n={len(s)} mean={s.mean():.2f} sd={s.std():.2f}")
EOF
printf '# a report that takes 8 s\nsleep 8; echo "report: 3 builds green"\n' > "$H/samples/report.sh"
printf '# rests 3 s, then says so\nsleep 3; echo "rested 3 s"\n' > "$H/samples/nap.sh"
printf '# never ends\nsleep 600\n' > "$H/samples/slow.sh"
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
line() { local i=0; while [ $i -lt ${2:-150} ]; do case "$(cur)" in *"$1") return 0 ;; esac; sleep 0.1; i=$((i + 1)); done; fail "cursor line ending '$1' (have '$(cur)')"; }
prompt() { line '$'; }
run() { typ "$1"; key Enter; prompt; sleep "${2:-1}"; }
chapter() { printf '%s\t%s\n' "$(date +%s.%N)" "$1" >> "$OUT/chapters.txt"; sleep 0.4; }
snap() { # name: what the viewer sees right now, with colours and the cursor
    R capture-pane -p -e -t rec > "$OUT/shots/$1.ansi"
    printf '%s %s %s\n' "$(date +%s)" "$(date '+%H:%M:%S %Z')" "$(R display -p -t rec '#{cursor_x} #{cursor_y}')" > "$OUT/shots/$1.meta"
}
left() { # name: how many of the never-ending program's processes are left
    sleep 1.3; printf '%s %s\n' "$1" "$(ps -eo args | grep -cx 'sleep 600')" >> "$H/left.txt"
}
stamp() { printf '%s %s\n' "$1" "$(date +%s.%N)" >> "$H/times.txt"; }

# --- start recording -----------------------------------------------------------
R -f "$OUT/rec.conf" new-session -d -s rec -x 110 -y 30 \
    "cd '$H' && HOME='$H' asciinema rec -q --overwrite -c 'bash --login' '$OUT/demo.cast'"
sleep 1.5; prompt

chapter "Where and what: host, user, time, commit, versions"
run "date '+%Y-%m-%d %H:%M:%S %Z'; hostname; whoami"
run 'git -C ~/codes/ac log -1 --format="ac at %h: %s"'
run 'tmux -V; fzf --version | cut -d" " -f1; nvim --version | head -1; vim --version | head -1; bash --version | head -1; uv --version' 2
snap versions
key C-l; prompt

chapter "Install; four programs: a uv script needing pandas, report (8 s), nap (3 s), slow (never ends)"
run 'cd ~/codes/ac && ./install.sh --example > /dev/null && cd ~/work' 1.5
run 'for f in ~/samples/*; do n=${f##*/}; ac add --run text-snippets "${n%.*}" < "$f"; done' 1
run 'ac ls text-snippets; echo "uv cache: $UV_CACHE_DIR, $(ls -A "$UV_CACHE_DIR" 2> /dev/null | wc -l) files"' 1.5
snap store
key C-l; prompt
typ 'tmux -L acdemo new -s demo -n cli'; key Enter
see '[demo]'; prompt; sleep 0.5
D new-window -d -t demo:1 -n other -c "$H/work"
typ 'python3 ~/codes/ac/test/mytool.py'; key Enter; line 'mytool>'; sleep 0.5

chapter "A cold uv run: the note counts, there is no limit, and the output lands"
typ 'summary: ;;stats:3,1,2'; line 'mytool> summary: ;;stats:3,1,2'
stamp cold-start; key M-/
see 'stats · 2 s' 100; sleep 0.3
snap tool-cold-note
line 'mytool> summary: n=3 mean=2.00 sd=1.00' 900; stamp cold-end; sleep 1
snap tool-cold-done
key Enter; see "received: 'summary: n=3"; line 'mytool>'; sleep 0.4
typ 'again: ;;stats:3,1,2'; line 'mytool> again: ;;stats:3,1,2'
stamp warm-start; key M-/
line 'mytool> again: n=3 mean=2.00 sd=1.00'; stamp warm-end; sleep 0.8
snap tool-warm
key Enter; see "received: 'again: n=3"; line 'mytool>'; sleep 0.4

chapter "Esc stops a program that never ends; the word stays"
typ 'wait: ;;slow'; line 'mytool> wait: ;;slow'
key M-/; see 'slow · 2 s'; sleep 0.3
snap tool-slow-note
key Escape; see 'ac: stopped slow; nothing typed'; sleep 0.3
snap tool-esc
left esc
key Enter; see "received: 'wait: ;;slow'"; line 'mytool>'; sleep 0.4

chapter "b: the keys come back, the status line counts, and the output lands when it ends"
typ 'status: ;;report'; line 'mytool> status: ;;report'
stamp report-start; key M-/; see 'b background'; sleep 0.6
key b; see 'report in the background'; sleep 0.8
snap tool-bg
key C-b; key n; sleep 0.8                       # the status line shows the count, not the windows
typ 'echo "typing in another window while report runs"'; key Enter; sleep 1.2
snap other-window
key C-b; key p; sleep 0.5
line 'mytool> status: report: 3 builds green' 200; stamp report-end; sleep 0.3
snap tool-bg-done
key Enter; see "received: 'status: report"; line 'mytool>'; sleep 0.6

chapter "b, then typing on the line: the output waits in the paste buffer"
typ 'draft: ;;report'; line 'mytool> draft: ;;report'
key M-/; see 'b background'; sleep 0.4; key b; see 'report in the background'
typ ' (later)'; line 'mytool> draft: ;;report (later)'
see 'the line changed' 200; sleep 0.3
snap tool-buffer
key C-u; typ 'pasted: '; key C-b; key ']'; line 'mytool> pasted: report: 3 builds green'; sleep 0.8
snap tool-pasted
key Enter; see "received: 'pasted: report"; line 'mytool>'; sleep 0.4

chapter "Alt-/ again in that pane stops a program in the background"
typ 'stop: ;;slow'; line 'mytool> stop: ;;slow'
key M-/; see 'b background'; sleep 0.4; key b; see 'slow in the background'; sleep 1.5
key M-/; see 'ac: stopped slow; nothing typed'; sleep 0.3
snap tool-alt
left alt
key Enter; see "received: 'stop: ;;slow'"; line 'mytool>'; sleep 0.4
key C-d; prompt; key C-l; prompt

chapter "Vim 9.1: the message line counts; Ctrl-C stops, and Insert mode stays"
typ 'vim NOTES.md'; key Enter; see 'NOTES.md'; sleep 0.8
key i; typ 'Nap: ;;nap'; sleep 0.2
key M-/; see 'ac: nap · 1 s'; sleep 0.6
snap vim-note
see 'Nap: rested 3 s'; key Enter; typ 'Long: ;;slow'
key M-/; see 'ac: slow · 2 s'; key C-c; see 'ac: stopped slow; nothing typed'; sleep 0.4
snap vim-stop
typ ' kept'; sleep 0.4
left vim
key Escape; typ ':wq'; key Enter; prompt; key C-l; prompt

chapter "Neovim 0.9: the same count, and Ctrl-C"
typ 'nvim stamp.txt'; key Enter; see 'stamp.txt'; sleep 0.8
key i; typ 'Nap: ;;nap'; key M-/; see 'ac: nap · 1 s'; see 'Nap: rested 3 s'
key Enter; typ 'Long: ;;slow'; key M-/; see 'ac: slow · 2 s'; sleep 0.3
snap nvim-note
key C-c; see 'ac: stopped slow; nothing typed'; sleep 0.4
snap nvim-stop
typ ' kept'; sleep 0.4
left nvim
key Escape; typ ':wq'; key Enter; prompt; key C-l; prompt

chapter "bash with ac.bash: the line, then a count; Ctrl-C stops and bash keeps the line"
run 'source ~/codes/ac/shell/ac.bash' 0.5
typ "echo ';;nap"; line "\$ echo ';;nap"
key M-/; see 'nap · 1 s · Ctrl-C stops it'; sleep 0.4
snap bash-note
line "\$ echo 'rested 3 s"; typ "' > ~/bash-nap.txt"; key Enter; prompt; sleep 0.3
typ "echo ';;slow"; line "\$ echo ';;slow"
key M-/; see 'slow · 2 s'; key C-c; see 'ac: stopped slow; nothing typed'; line "\$ echo ';;slow"; sleep 0.4
typ "' > ~/bash-kept.txt"
snap bash-stop
key Enter; prompt
left bash
key C-l; prompt

chapter "A limit is still a setting: AC_RUN_TIMEOUT=2"
run 'AC_RUN_TIMEOUT=2 ac run text-snippets slow 2>&1 | tee ~/limit.txt' 2
left limit
snap limit
key C-l; prompt

chapter "Read-back, with no ac code"
typ 'PROOF_OUT=~ python3 -I ~/codes/ac/proof/slow-note/readback.py'; key Enter
see ' PASS'; prompt; sleep 1.5
snap readback
cp "$H/readback.json" "$OUT/readback.json"
key C-l; prompt

chapter "The full test suite"
typ '~/codes/ac/test/run.sh 2>&1 | grep -E "^# |^not ok"'; key Enter
i=0; while [ $i -lt 3000 ] && ! screen | grep -qE '# (all passed|FAILED)'; do sleep 0.2; i=$((i + 1)); done
prompt; sleep 1.5
snap suite
chapter "End"
typ 'exit'; key Enter
sleep 1.5
echo "done: $(ls "$OUT/shots" | grep -c ansi) snapshots; cast $(wc -c < "$OUT/demo.cast") bytes"
