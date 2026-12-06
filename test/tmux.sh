#!/usr/bin/env bash
# End to end, through a real tmux. An outer tmux server runs a client of an
# inner server, so keys sent to the outer pane reach the inner server as if
# typed, and its Alt-/ binding fires. Every program runs in the inner server.
. "$(dirname "$0")/lib.sh"
for need in tmux fzf python3; do
    command -v $need > /dev/null || { skipped "tmux tests" "no $need"; finish; exit; }
done
T=$(mktemp -d)
cleanup() { tmux -L out kill-server 2> /dev/null; tmux -L in kill-server 2> /dev/null; rm -rf "$T"; }
trap cleanup EXIT
unset TMUX TMUX_PANE
export TMUX_TMPDIR=$T HOME=$T/home AC_HOME=$T/store PATH="$ROOT/bin:$PATH"
mkdir -p "$HOME"
ac init --example > /dev/null
echo "# $(tmux -V), fzf $(fzf --version | cut -d' ' -f1), $(bash --version | head -1 | sed 's/ (.*//')"
command -v nvim > /dev/null && echo "# $(nvim --version | head -1)"

cat > "$T/in.conf" <<CONF
set -s escape-time 10
set -g base-index 0
run-shell '$ROOT/ac.tmux'
CONF
tmux -L in -f "$T/in.conf" new-session -d -s t -x 100 -y 24 -n base "sleep 99999"
tmux -L out -f /dev/null new-session -d -s o -x 100 -y 25 "tmux -L in attach -t t"
IN() { tmux -L in "$@"; }
key() { tmux -L out send-keys -t o "$@"; }       # as if typed
typ() { tmux -L out send-keys -t o -l "$1"; }    # literal text, as if typed
screen() { tmux -L out capture-pane -p -t o; }   # what the person sees
pane() { IN capture-pane -p -t "$1"; }
until_has() { # what pattern: wait up to 10 s for the text
    local i=0
    while [ $i -lt 100 ]; do "$1" ${3-} | grep -qF -- "$2" && return 0; sleep 0.1; i=$((i + 1)); done
    return 1
}
until_gone() { local i=0; while [ $i -lt 100 ]; do screen | grep -qF -- "$1" || return 0; sleep 0.1; i=$((i + 1)); done; return 1; }
cur() { # the line at the cursor of a pane, trailing spaces dropped
    local cy; cy=$(IN display -p -t "$1" '#{cursor_y}')
    IN capture-pane -p -t "$1" -S "$cy" -E "$cy" | sed 's/ *$//'
}
until_line() { # pane text: wait up to 10 s for the cursor line to read exactly this
    local i=0
    while [ $i -lt 100 ]; do [ "$(cur "$1")" = "$2" ] && return 0; sleep 0.1; i=$((i + 1)); done
    return 1
}
win() { IN new-window -t "t:" -n "$1" "$2"; IN select-window -t "t:$1"; }
until_has screen "[t]" || { not_ok "outer client attached"; finish; exit; }

# --- a third-party CLI: tmux popup ------------------------------------------
win tool "python3 $ROOT/test/mytool.py"
until_has screen "mytool> "
typ 'theme '; until_line t:tool 'mytool> theme'
key M-/
until_has screen "┌" && ok "Alt-/ opens the popup in a CLI with no completion" || not_ok "Alt-/ opens the popup in a CLI with no completion" "$(screen)"
until_has screen "light, Conway" && ok "the popup shows each word's note" || not_ok "the popup shows each word's note" "$(screen | grep -v '^ *$' | tail -4)"
until_has screen "light, Conway"; typ sodu; until_has screen "> sodu"
key Enter; until_gone "┌"
until_line t:tool "mytool> theme sonoran-dusk"
key Enter
until_has pane "received: 'theme sonoran-dusk'" t:tool && ok "a fuzzy pick is typed into the CLI" || not_ok "a fuzzy pick is typed into the CLI" "$(pane t:tool | grep -v '^ *$' | tail -3)"

typ 'theme sonoran-d'; until_line t:tool 'mytool> theme sonoran-d'
key M-/
until_line t:tool "mytool> theme sonoran-dusk" && ok "one match is typed at once" || not_ok "one match is typed at once" "$(screen | tail -4)"
screen | grep -qF "┌" && not_ok "...with no popup" || ok "...with no popup"
key Enter

typ 'hello'; until_line t:tool 'mytool> hello'
key M-/
until_has screen "ac: nothing to complete here" && ok "text no rule covers shows a message" || not_ok "text no rule covers shows a message" "$(screen | grep -v '^ *$' | tail -2)"
key Enter
until_has pane "received: 'hello'" t:tool && ok "...and types nothing" || not_ok "...and types nothing" "$(pane t:tool | grep -v '^ *$' | tail -2)"

typ 'theme '; until_line t:tool 'mytool> theme'
key M-/; until_has screen "┌"
key Escape; until_gone "┌"; key Enter
until_has pane "received: 'theme '" t:tool && ok "Esc closes the popup without typing" || not_ok "Esc closes the popup without typing" "$(pane t:tool | grep -v '^ *$' | tail -2)"

# At the bottom of the pane the popup opens above the cursor.
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do key Enter; done
until_line t:tool 'mytool>'
typ 'theme '; until_line t:tool 'mytool> theme'
key M-/; until_has screen "light, Conway"
rows=$(screen | awk '/┌/ { top = NR } /└/ { bot = NR } /mytool> theme *$/ { cur = NR } END { print top, bot, cur }')
set -- $rows
[ -n "${3-}" ] && [ "$2" -lt "$3" ] && ok "near the bottom the popup opens above the cursor" || not_ok "near the bottom the popup opens above the cursor" "popup rows $1-$2, cursor row ${3-none}"
key Enter; until_gone "┌"; until_line t:tool "mytool> theme parchment"; key Enter
until_has pane "received: 'theme parchment'" t:tool && ok "...and Enter takes the first match" || not_ok "...and Enter takes the first match" "$(pane t:tool | grep -v '^ *$' | tail -2)"

# In a split, the popup lines up with the word in the right-hand pane.
IN new-window -t "t:" -n split "sleep 99999"; IN split-window -h -l 70 -t t:split "python3 $ROOT/test/mytool.py"
IN select-window -t t:split
right=$(IN display -p -t t:split.1 '#{pane_id}')
until_line "$right" 'mytool>'
typ 'theme sa'; until_line "$right" 'mytool> theme sa'
expect=$(IN display -p -t "$right" '#{e|-:#{e|+:#{pane_left},#{cursor_x}},2}')
key M-/; until_has screen "saffron-nightfall"
col=$(screen | python3 -c 'import sys; print(next(l.index("┌") for l in sys.stdin if "┌" in l))')
check "in a split, the popup starts under the word" "$expect" "$col"
key Enter; until_gone "┌"; until_line "$right" "mytool> theme saffron-nightfall"; key Enter
until_has pane "received: 'theme saffron-nightfall'" "$right" && ok "...and types into the right pane" || not_ok "...and types into the right pane" "$(pane "$right" | grep -v '^ *$' | tail -2)"

# --- bash, through tmux ------------------------------------------------------
win sh "env PS1='$ ' bash --norc --noprofile"
until_has screen '$ '
typ 'export TERM_THEME=sono'; until_line t:sh '$ export TERM_THEME=sono'
key M-/; until_line t:sh '$ export TERM_THEME=sonoran-dusk'
key Enter; typ 'echo "got:$TERM_THEME"'; key Enter
until_has pane 'got:sonoran-dusk' t:sh && ok "bash: Alt-/ completes an export" || not_ok "bash: Alt-/ completes an export" "$(pane t:sh | grep -v '^ *$' | tail -3)"
typ 'export BG_COLOR="'; until_line t:sh '$ export BG_COLOR="'
key M-/; until_has screen "use light colours"
typ li; until_has screen "> li"; key Enter; until_gone "┌"; until_line t:sh '$ export BG_COLOR="light'
typ '"'; key Enter; typ 'echo "got:$BG_COLOR"'; key Enter
until_has pane 'got:light' t:sh && ok "bash: a quoted value, picked from two" || not_ok "bash: a quoted value, picked from two" "$(pane t:sh | grep -v '^ *$' | tail -3)"

# --- Vim and Neovim: tmux hands them the key; the plugin opens Vim's menu ----
editor_tests() { # name command
    local name=$1 cmd=$2 f="$T/$1.sh"
    : > "$f"
    win "$name" "$cmd -i NONE -n --cmd 'set rtp^=$ROOT' -c 'runtime plugin/ac.vim' '$f'"
    until_has screen "~"
    key i; typ 'export TERM_THEME=me'; until_has screen 'TERM_THEME=me'
    key M-/
    if until_has screen "merino-light"; then ok "$name: Alt-/ opens Vim's own menu"; else not_ok "$name: Alt-/ opens Vim's own menu" "$(screen | head -5)"; fi
    screen | grep -qF "┌" && not_ok "$name: ...not the tmux popup" || ok "$name: ...not the tmux popup"
    has "$name: ...with notes beside the words" "merino-light light, Rex" "$(screen | grep 'merino-light' | tail -1 | tr -s ' ')"
    printf '%s\n' "$(screen | tail -2 | head -1)" > "$T/$name.modeline"
    key C-n; key C-y; until_has screen "TERM_THEME=merino-light"; key Escape; typ ':wq'; key Enter
    sleep 0.5
    check "$name: picking the second match saves it" "export TERM_THEME=merino-light" "$(cat "$f")"

    printf 'export BG_COLOR=l\n' > "$f"
    win "$name-n" "$cmd -i NONE -n --cmd 'set rtp^=$ROOT' -c 'runtime plugin/ac.vim' '$f'"
    until_has screen "BG_COLOR=l"
    key '$'; key M-/; until_has screen "BG_COLOR=light"; key Escape; typ ':wq'; key Enter
    sleep 0.5
    check "$name: in Normal mode Alt-/ appends and completes" "export BG_COLOR=light" "$(cat "$f")"
}
if command -v nvim > /dev/null; then
    editor_tests nvim "nvim -u NONE"
else
    skipped "Neovim tests" "no nvim"
fi
vim=''
for v in vim.basic vim; do
    command -v $v > /dev/null && $v --version 2> /dev/null | head -1 | grep -q '^VIM - Vi IMproved' && { vim=$v; break; }
done
if [ -n "$vim" ]; then
    echo "# $($vim --version | head -1)"
    editor_tests vim "$vim -u NONE -N"
else
    skipped "Vim tests" "no real Vim"
fi

# --- bash outside tmux: shell/ac.bash ---------------------------------------
if [ "$(bash -c 'echo ${BASH_VERSINFO[0]}')" -lt 4 ]; then skipped "ac.bash tests" "bash older than 4"; finish; exit; fi
IN unbind-key -n M-/                       # as if tmux were not there
printf 'PS1="$ "\nsource %s/shell/ac.bash\n' "$ROOT" > "$T/bashrc"
win plain "bash --noprofile --rcfile '$T/bashrc'"
until_has screen '$ '
typ 'export TERM_THEME=sono'; until_line t:plain '$ export TERM_THEME=sono'
key M-/; until_line t:plain '$ export TERM_THEME=sonoran-dusk'
key Enter; typ 'echo "got:$TERM_THEME"'; key Enter
until_has pane 'got:sonoran-dusk' t:plain && ok "ac.bash: one match, no tmux binding" || not_ok "ac.bash: one match, no tmux binding" "$(pane t:plain | grep -v '^ *$' | tail -3)"
typ 'export TERM_THEME=s'; until_line t:plain '$ export TERM_THEME=s'
key M-/
until_has screen "sunlit-parchment" && ok "ac.bash: several matches open fzf" || not_ok "ac.bash: several matches open fzf" "$(screen | grep -v '^ *$' | tail -8)"
# bash clears its line before a bind -x command; fzf's prompt must show it
until_line t:plain 'export TERM_THEME=s' && screen | grep -q '^export TERM_THEME=s *$' && ok "ac.bash: the line being completed stays in view" || not_ok "ac.bash: the line being completed stays in view" "$(screen | grep -v '^ *$' | tail -8)"
typ 'ilver-point-l'; until_line t:plain 'export TERM_THEME=silver-point-l'; key Enter; until_line t:plain '$ export TERM_THEME=silver-point-light'
key Enter; typ 'echo "got:$TERM_THEME"'; key Enter
until_has pane 'got:silver-point-light' t:plain && ok "ac.bash: the pick lands in the line" || not_ok "ac.bash: the pick lands in the line" "$(pane t:plain | grep -v '^ *$' | tail -3)"
IN run-shell "$ROOT/ac.tmux"

for m in "$T"/*.modeline; do [ -f "$m" ] && printf '# %s mode line during the menu: %s\n' "$(basename "$m" .modeline)" "$(cat "$m")"; done
finish
