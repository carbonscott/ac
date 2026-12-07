#!/usr/bin/env bash
# One recorded take of computed menus working end to end.
#
#   proof/computed-menus/run.sh OUT_DIR
#
# Installs ac into a throwaway home (OUT_DIR/home) and types into a real
# terminal, as a person would: asciinema records a login shell inside a bare
# tmux (no ac binding), and that shell starts the "user's" tmux, so tmux's key
# bindings fire for real. The menus have known outcomes: ssh reads a sample
# ~/.ssh/config; branch lists a throwaway git repo's branches, newest first;
# deploys sleeps 3 s, then prints three targets, one with a colour; hang never
# ends; inventory reads a file that is not there. Writes OUT_DIR/demo.cast,
# chapters.txt, shots/*.ansi (pane snapshots with colours), readback.json, and
# in the home the files the read-back checks.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
OUT=$(mkdir -p "${1:?usage: run.sh OUT_DIR}" && cd "$1" && pwd)
H=$OUT/home

# --- the throwaway home --------------------------------------------------------
rm -rf "$H" "$OUT/shots" "$OUT/sock" "$OUT/chapters.txt" "$OUT/demo.cast" "$OUT/readback.json"
mkdir -p "$H/codes" "$H/bin" "$H/samples" "$H/work" "$H/.ssh" "$OUT/shots" "$OUT/sock"
ln -s "$repo" "$H/codes/ac"
printf '#!/bin/sh\nexec vim.basic "$@"\n' > "$H/bin/vim" && chmod +x "$H/bin/vim"   # real Vim (vim is Neovim here)
cat > "$H/.bashrc" <<'EOF'
case ${TMUX-} in *acrec*) unset TMUX TMUX_PANE ;; esac   # the recorder's tmux is not "ours"
export PATH="$HOME/bin:$HOME/.local/bin:$PATH" LANG=C.UTF-8 EDITOR=vim MYTOOL_LOG=$HOME/mytool.log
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
set -g display-time 4000
EOF
# A sample ssh config: six hosts, and the patterns and Match block a menu must skip.
cat > "$H/.ssh/config" <<'EOF'
Host *
    ServerAliveInterval 30

Host build
    HostName build.example.org
    User ci

Host gpu-a gpu-b
    HostName gpu.lab.example.org

Host bastion
    HostName 203.0.113.7

Host dev-?
    User me

Host scratch
    User me

Match host *.internal
    User ops

Host lab
    HostName lab.example.org
EOF
cat > "$H/samples/ssh.menu" <<'EOF'
#!/bin/sh
# hosts in ~/.ssh/config
awk '
  function flush(note,  i) { for (i = 1; i <= n; i++) print h[i] "\t\t" note; n = 0 }
  tolower($1) == "host"     { flush(""); for (i = 2; i <= NF; i++) if ($i !~ /[*?!]/) h[++n] = $i }
  tolower($1) == "match"    { flush("") }
  tolower($1) == "hostname" { flush($2) }
  END                       { flush("") }
' ~/.ssh/config
EOF
cat > "$H/samples/branch.menu" <<'EOF'
#!/bin/sh
# branches here, newest first
git for-each-ref --sort=-committerdate \
  --format='%(refname:short)%09%09%(committerdate:relative)' refs/heads
EOF
cat > "$H/samples/deploys.menu" <<'EOF'
#!/bin/sh
# deploy targets; slow, as a remote query is (here, sleep 3)
sleep 3
printf 'staging\t\tthe test cluster\nproduction\t#d95f43\tcareful: real users\ncanary\t\t5%% of traffic\n'
EOF
printf '#!/bin/sh\n# never ends\nsleep 600\n' > "$H/samples/hang.menu"
printf '#!/bin/sh\n# hosts in ~/inventory.txt\nawk '"'"'{ print $1 }'"'"' ~/inventory.txt\n' > "$H/samples/inventory.menu"
# A throwaway repository: main, then fix/typo, then feature/login, an hour apart.
(
    export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=demo GIT_AUTHOR_EMAIL=demo@example.org GIT_COMMITTER_NAME=demo GIT_COMMITTER_EMAIL=demo@example.org
    cd "$H/work" && git init -q -b main apollo && cd apollo || exit 1
    now=$(date +%s)
    for b in main:3 fix/typo:2 feature/login:1; do
        name=${b%:*} ago=${b#*:}
        [ "$name" = main ] || git switch -q -c "$name" main
        echo "$name" > "${name//\//-}.txt"; git add -A
        GIT_AUTHOR_DATE="@$((now - ago * 3600))" GIT_COMMITTER_DATE="@$((now - ago * 3600))" git commit -q -m "$name"
    done
    git switch -q main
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
line() { local i=0; while [ $i -lt ${2:-150} ]; do case "$(cur)" in *"$1") return 0 ;; esac; sleep 0.1; i=$((i + 1)); done; fail "cursor line ending '$1' (have '$(cur)')"; }
prompt() { line '$'; }
run() { typ "$1"; key Enter; prompt; sleep "${2:-1}"; }
chapter() { printf '%s\t%s\n' "$(date +%s.%N)" "$1" >> "$OUT/chapters.txt"; sleep 0.4; }
snap() { # name: what the viewer sees right now, with colours and the cursor
    R capture-pane -p -e -t rec > "$OUT/shots/$1.ansi"
    printf '%s %s %s\n' "$(date +%s)" "$(date '+%H:%M:%S %Z')" "$(R display -p -t rec '#{cursor_x} #{cursor_y}')" > "$OUT/shots/$1.meta"
}
left() { # name: how many of the never-ending menu's processes are left
    sleep 1.3; printf '%s %s\n' "$1" "$(ps -eo args | grep -cx 'sleep 600')" >> "$H/left.txt"
}
stamp() { printf '%s %s\n' "$1" "$(date +%s.%N)" >> "$H/times.txt"; }

# --- start recording -----------------------------------------------------------
R -f "$OUT/rec.conf" new-session -d -s rec -x 110 -y 34 \
    "cd '$H' && HOME='$H' asciinema rec -q --overwrite -c 'bash --login' '$OUT/demo.cast'"
sleep 1.5; prompt

chapter "Where and what: host, user, time, commit, versions"
run "date '+%Y-%m-%d %H:%M:%S %Z'; hostname; whoami"
run 'git -C ~/codes/ac log -1 --format="ac at %h: %s"'
run 'tmux -V; fzf --version | cut -d" " -f1; nvim --version | head -1; vim --version | head -1; bash --version | head -1' 2
snap versions
key C-l; prompt

chapter "Install; five menus: ssh hosts, git branches, a slow one, one that never ends, one that fails; two rules"
run 'cd ~/codes/ac && ./install.sh --example > /dev/null && cd ~/work' 1.5
run 'for f in ~/samples/*.menu; do n=${f##*/}; ac add --menu text-snippets "${n%.menu}" < "$f"; done' 1
run "ac rule add text-snippets/ssh '(^|[[:space:]])ssh[[:space:]]+'; ac rule add text-snippets/branch '(^|[[:space:]])git[[:space:]]+(switch|checkout)[[:space:]]+'" 1
run 'ac ls text-snippets; ac rules | tail -3' 1.5
snap store
key C-l; prompt
run 'ac run text-snippets ssh | cat -A | head -4' 1
snap raw
key C-l; prompt
typ 'tmux -L acdemo new -s demo -n cli'; key Enter
see '[demo]'; prompt; sleep 0.5
D new-window -d -t demo:1 -n repo -c "$H/work/apollo"
typ 'python3 ~/codes/ac/test/mytool.py'; key Enter; line 'mytool>'; sleep 0.5

chapter "A Python CLI: ;;ssh runs the menu, and the popup offers the hosts in ~/.ssh/config"
typ 'connect: ;;ssh'; line 'mytool> connect: ;;ssh'
key M-/; see 'gpu.lab.example.org'; sleep 0.6
snap tool-ssh
typ 'gb'; see '> gb'; sleep 0.5
snap tool-ssh-gb
key Enter; gone '┌'; line 'mytool> connect: gpu-b'; sleep 0.6
snap tool-ssh-done
key Enter; see "received: 'connect: gpu-b'"; line 'mytool>'; sleep 0.4
typ 'quick: ;;ssh:bu'; line 'mytool> quick: ;;ssh:bu'
key M-/; line 'mytool> quick: build'; sleep 0.8
snap tool-narrow
key Enter; see "received: 'quick: build'"; line 'mytool>'; sleep 0.4

chapter "The ;; list marks menus ≡; picking one opens its choices in its place"
typ 'jump: ;;'; line 'mytool> jump: ;;'
key M-/; see 'hosts in ~/.ssh/config'; sleep 0.6
snap tool-list
typ 'ssh'; see '> ssh'; sleep 0.4; key Enter
see 'build.example.org'; sleep 0.6
snap tool-list-open
typ 'lab'; see '> lab'; key Enter; gone '┌'; line 'mytool> jump: lab'; sleep 0.4
key Enter; see "received: 'jump: lab'"; line 'mytool>'; sleep 0.4

chapter "A slow menu: the note counts, Esc only; then its choices, one with a colour"
typ 'env: ;;deploys'; line 'mytool> env: ;;deploys'
stamp deploys-start; key M-/
see 'deploys · 2 s'; sleep 0.3
snap tool-slow-note
see 'the test cluster' 100; stamp deploys-end; sleep 0.6
snap tool-slow-choices
typ 'stag'; see '> stag'; key Enter; gone '┌'; line 'mytool> env: staging'; sleep 0.4
key Enter; see "received: 'env: staging'"; line 'mytool>'; sleep 0.4

chapter "Esc stops a menu that never ends; a failing one says why; the word stays"
typ 'wait: ;;hang'; line 'mytool> wait: ;;hang'
key M-/; see 'hang · 2 s'; key Escape; see 'ac: stopped hang; nothing typed'; sleep 0.3
snap tool-hang
left tool
key Enter; see "received: 'wait: ;;hang'"; line 'mytool>'; sleep 0.4
typ 'hosts: ;;inventory'; line 'mytool> hosts: ;;inventory'
key M-/; see 'ac: inventory failed'; sleep 0.4
snap tool-fail
key Enter; see "received: 'hosts: ;;inventory'"; line 'mytool>'; sleep 0.4
key C-d; prompt

chapter "bash: rules that name a menu, after ssh and git switch; the example lists.menu after ac ls"
key C-b; key n; sleep 0.8; key C-l; prompt
run 'git branch' 0.8
typ 'echo ssh g'; line '$ echo ssh g'
key M-/; see 'gpu-b'; see '> g'; sleep 0.6
snap bash-ssh
key Enter; gone '┌'; line '$ echo ssh gpu-a'; typ ' > ~/picks.txt'; key Enter; prompt; sleep 0.4
typ 'git switch f'; line '$ git switch f'
key M-/; see 'fix/typo'; sleep 0.6
snap bash-git
key Enter; gone '┌'; line '$ git switch feature/login'; key Enter; see "Switched to branch 'feature/login'"; prompt; sleep 0.6
snap bash-git-done
run 'git branch --show-current > ~/branch.txt' 0.4
typ 'ac ls t'; line '$ ac ls t'
key M-/; see '44 words'; sleep 0.6
snap bash-lists
key Enter; gone '┌'; line '$ ac ls text-snippets'; typ ' | tee ~/ls.txt'; key Enter; prompt; sleep 1
snap bash-ls
key C-l; prompt

chapter "Vim 9.1: one choice at once; Vim's menu; a menu from the list; a slow one counts"
typ 'vim NOTES.md'; key Enter; see 'NOTES.md'; sleep 0.8
key i; typ 'Build box: ;;ssh:bu'; key M-/; see 'Build box: build'; key Enter
typ 'GPU: ;;ssh'; key M-/; see 'gpu.lab.example.org'; sleep 0.5
snap vim-ssh
key C-n; key C-y; see 'GPU: gpu-a'; key Enter
typ 'Branch: ;;b'; key M-/; see 'branches here'; sleep 0.5
snap vim-list
key C-n; key C-y; see 'hours ago'; sleep 0.5
snap vim-branches
key C-y; see 'Branch: feature/login'; key Enter
typ 'Env: ;;deploys'; key M-/; see 'ac: deploys · 1 s'; sleep 0.4
snap vim-slow
see 'the test cluster' 100; key C-y; see 'Env: staging'; sleep 0.4
snap vim-done
key Escape; typ ':wq'; key Enter; prompt; key C-l; prompt

chapter "Neovim 0.9: the same menu; Ctrl-C stops one that never ends"
typ 'nvim hosts.txt'; key Enter; see 'hosts.txt'; sleep 0.8
key i; typ 'GPU: ;;ssh:g'; key M-/; see 'gpu-b'; sleep 0.5
snap nvim-ssh
key C-n; key C-y; see 'GPU: gpu-b'; key Enter
typ 'Wait: ;;hang'; key M-/; see 'ac: hang · 2 s'; sleep 0.3
snap nvim-hang
key C-c; see 'ac: stopped hang; nothing typed'; sleep 0.4
snap nvim-stop
typ ' kept'; sleep 0.4
left nvim
key Escape; typ ':wq'; key Enter; prompt; key C-l; prompt

chapter "bash with ac.bash: fzf in the shell; the slow note; Ctrl-C keeps the line"
run 'source ~/codes/ac/shell/ac.bash' 0.5
typ 'echo ;;ssh'; line '$ echo ;;ssh'
key M-/; see 'gpu.lab.example.org'; sleep 0.5
snap acbash-ssh
typ 'bas'; key Enter; line '$ echo bastion'; typ ' > ~/acbash.txt'; key Enter; prompt; sleep 0.3
typ 'echo ;;deploys'; line '$ echo ;;deploys'
key M-/; see 'deploys · 1 s · Ctrl-C stops it'; sleep 0.4
snap acbash-slow
see 'the test cluster' 100; key Enter; line '$ echo staging'; typ ' >> ~/acbash.txt'; key Enter; prompt; sleep 0.3
typ "echo ';;hang"; line "\$ echo ';;hang"
key M-/; see 'hang · 2 s'; key C-c; see 'ac: stopped hang; nothing typed'; line "\$ echo ';;hang"; sleep 0.4
typ "' > ~/acbash-kept.txt"
snap acbash-stop
key Enter; prompt
left acbash
key C-l; prompt
typ 'exit'; key Enter; sleep 0.8; prompt; key C-l; prompt

chapter "Read-back, with no ac code"
typ 'PROOF_OUT=~ OUT_DIR=~/.. python3 -I ~/codes/ac/proof/computed-menus/readback.py'; key Enter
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
