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
export TMUX_TMPDIR=$T HOME=$T/home AC_HOME=$T/store PATH="$ROOT/bin:$PATH" MYTOOL_LOG=$T/mytool.log
mkdir -p "$HOME"
ac init --example > /dev/null
# Programs, for the run tests: plain sh, so they run wherever the tests do.
mkdir -p "$T/proj"
printf '#!/bin/sh\n# arithmetic: ;;sum:17*23\necho $(( $1 ))\n' | ac add --run text-snippets sum > /dev/null
printf 'printf "%%s in %%s" "${PROJECT:-no PROJECT}" "${PWD##*/}"\n' | ac add --run text-snippets where > /dev/null
printf 'printf "one\\ntwo\\nthree\\n"\n' | ac add --run text-snippets lines > /dev/null
printf 'echo "it broke" >&2; exit 3\n' | ac add --run text-snippets boom > /dev/null
printf 'sleep 30\n' | ac add --run text-snippets slow > /dev/null
printf 'sleep 3; echo napped\n' | ac add --run text-snippets nap > /dev/null
# Menus: the hosts in ~/.ssh/config; one slow; one that never ends; one that
# fails; one that prints the folder it runs in. And a rule that names one.
mkdir -p "$HOME/.ssh"
printf 'Host *\n    ServerAliveInterval 30\nHost build\n    HostName build.example.org\nHost gpu-a gpu-b\n    HostName gpu.lab.example.org\nHost dev-?\n    User me\nHost lab\n    HostName lab.example.org\n' > "$HOME/.ssh/config"
cat <<'EOF' | ac add --menu text-snippets ssh > /dev/null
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
printf '#!/bin/sh\n# slow, then two choices\nsleep 3; printf "alpha\\t\\tthe first\\nbeta\\n"\n' | ac add --menu text-snippets drowsy > /dev/null
printf '#!/bin/sh\n# never ends\nsleep 30\n' | ac add --menu text-snippets hang > /dev/null
printf '#!/bin/sh\necho "no hosts file" >&2; exit 2\n' | ac add --menu text-snippets broken > /dev/null
printf '#!/bin/sh\nprintf "%%s\\n" "${PWD##*/}"\n' | ac add --menu text-snippets cwd > /dev/null
printf '#!/bin/sh\n# its own order: the longer name first\nprintf "sync-all\\nsync\\n"\n' | ac add --menu text-snippets order > /dev/null
ac rule add text-snippets/ssh '(^|[[:space:]])ssh[[:space:]]+' > /dev/null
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
typ() { # literal text, as if typed; tmux reads a final ; as a separator
    case $1 in *';') tmux -L out send-keys -t o -l "${1%;}\\;" ;; *) tmux -L out send-keys -t o -l "$1" ;; esac
}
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
win() { IN new-window -t "t:" -n "$1" ${3:+-c "$3"} "$2"; IN select-window -t "t:$1"; }   # name command [folder]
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
key Enter; until_gone "┌"; until_line "$right" "mytool> theme sage"; key Enter
until_has pane "received: 'theme sage'" "$right" && ok "...and types into the right pane, the list's first match" || not_ok "...and types into the right pane, the list's first match" "$(pane "$right" | grep -v '^ *$' | tail -2)"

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

# --- text snippets through the popup ----------------------------------------
lorem=$(ac show text-snippets lorem)
lorem1=$(printf '%s\n' "$lorem" | awk '{ gsub(/^[ \t]+|[ \t]+$/, "") } $0 != "" { s = s (s == "" ? "" : " ") $0 } END { printf "%s", s }')
IN select-window -t t:tool
typ 'theme merino'; until_line t:tool 'mytool> theme merino'
key M-/; until_has screen "merino-dark"; typ dark; until_has screen "> merinodark"; key Enter; until_gone "┌"
until_line t:tool "mytool> theme merino-dark" && ok "a pick whose rest starts with - is typed" || not_ok "a pick whose rest starts with - is typed" "$(cur t:tool)"
key Enter; until_line t:tool 'mytool>'          # its prompt first, or the keys echo before it
typ 'stamp: ;;da'; until_line t:tool 'mytool> stamp: ;;da'
key M-/
until_line t:tool "mytool> stamp: date '+%Y-%m-%d %H:%M:%S %Z'" && ok "trigger, one match of one line: put in at once, ;; and all replaced" || not_ok "trigger, one match of one line: put in at once, ;; and all replaced" "$(cur t:tool)"
screen | grep -qF "┌" && not_ok "...with no popup" || ok "...with no popup"
key Enter; until_line t:tool 'mytool>'
typ ';;lo'; until_line t:tool 'mytool> ;;lo'
key M-/
until_has screen "Duis aute irure" && ok "one match of several lines opens the popup, with a preview" || not_ok "one match of several lines opens the popup, with a preview" "$(screen | grep -v '^ *$' | tail -8)"
key Enter; until_gone "┌"
until_has pane "laborum." t:tool
: > "$MYTOOL_LOG"; key Enter
until_has pane "received: 'Lorem" t:tool; sleep 0.3
check "a program not on the paste list gets the text joined into one line" "$lorem1" "$(cat "$MYTOOL_LOG")"
check "...as one input, not seven" 1 "$(wc -l < "$MYTOOL_LOG" | tr -d ' ')"
until_line t:tool 'mytool>'
typ ';;'; until_line t:tool 'mytool> ;;'
key M-/; until_has screen "bash-script"
has "the trigger alone lists every snippet" "date-stamp" "$(screen)"
has "...with each first line as its note" "#!/usr/bin/env bash" "$(screen | grep bash-script)"
key Escape; until_gone "┌"
check "...and Esc leaves the line as it was" "mytool> ;;" "$(cur t:tool)"
key C-u; key Enter

# --- programs through the popup ---------------------------------------------
typ 'total ;;sum:17*23'; until_line t:tool 'mytool> total ;;sum:17*23'
key M-/
until_line t:tool 'mytool> total 391' && ok "a program with an argument runs at once; its output replaces ;;sum:17*23" || not_ok "a program with an argument runs at once; its output replaces ;;sum:17*23" "$(cur t:tool)"
screen | grep -qF "┌" && not_ok "...with no popup" || ok "...with no popup"
key Enter
until_has pane "received: 'total 391'" t:tool && ok "...and the CLI reads it" || not_ok "...and the CLI reads it" "$(pane t:tool | grep -v '^ *$' | tail -2)"
until_line t:tool 'mytool>'
typ ';;lines'; until_line t:tool 'mytool> ;;lines'
key M-/
until_line t:tool 'mytool> one two three' && ok "output of several lines, into a program not on the paste list: joined" || not_ok "output of several lines, into a program not on the paste list: joined" "$(cur t:tool)"
: > "$MYTOOL_LOG"; key Enter
until_has pane "received: 'one two three'" t:tool; sleep 0.3
check "...and read as one input" "one two three" "$(cat "$MYTOOL_LOG")"
until_line t:tool 'mytool>'
typ ';;boom'; until_line t:tool 'mytool> ;;boom'
key M-/
until_has screen "ac: boom failed (exit 3): it broke" && ok "a failing program: tmux shows its exit and stderr" || not_ok "a failing program: tmux shows its exit and stderr" "$(screen | grep -v '^ *$' | tail -2)"
check "...and the typed text stays" "mytool> ;;boom" "$(cur t:tool)"
IN set -g @ac-run-timeout 1
key C-u; typ ';;slow'; until_line t:tool 'mytool> ;;slow'
key M-/
until_has screen "ac: slow timed out after 1 s" && ok "@ac-run-timeout 1: a slow program is stopped, with a message" || not_ok "@ac-run-timeout 1: a slow program is stopped, with a message" "$(screen | grep -v '^ *$' | tail -2)"
IN set -gu @ac-run-timeout

# A slow program: after 1 s a note under the word, which holds the keys.
key C-u; typ ';;nap'; until_line t:tool 'mytool> ;;nap'
key M-/; sleep 0.4
screen | grep -qF "Esc stop" && not_ok "no note in the first second" || ok "no note in the first second"
until_has screen "nap · 1 s · Esc stop · b background" && ok "after 1 s, a note under the word counts, with its keys" || not_ok "after 1 s, a note under the word counts, with its keys" "$(screen | grep -v '^ *$' | tail -3)"
until_line t:tool 'mytool> napped' && ok "no limit: it ran 3 s, then its output was typed" || not_ok "no limit: it ran 3 s, then its output was typed" "$(cur t:tool)"
until_gone "Esc stop" && ok "...and the note closed" || not_ok "...and the note closed" "$(screen | tail -3)"
key C-u
typ ';;slow'; until_line t:tool 'mytool> ;;slow'
key M-/; until_has screen "slow · 1 s"; key Escape
until_has screen "ac: stopped slow; nothing typed" && ok "Esc in the note stops the program" || not_ok "Esc in the note stops the program" "$(screen | tail -2)"
check "...and the typed word stays" "mytool> ;;slow" "$(cur t:tool)"
sleep 1.3; check "...with nothing left running" 0 "$(ps -eo args | grep -cx 'sleep 30')"
key C-u; typ ';;nap'; until_line t:tool 'mytool> ;;nap'
key M-/; until_has screen "b background"; key b
until_has screen "nap in the background" && ok "b: the count moves to the status line" || not_ok "b: the count moves to the status line" "$(screen | tail -2)"
screen | grep -qF "Esc stop" && not_ok "...and the note closes" || ok "...and the note closes"
until_line t:tool 'mytool> napped' && ok "...and with the line as it was, the output is typed when it ends" || not_ok "...and with the line as it was, the output is typed when it ends" "$(cur t:tool)"
key C-u; typ ';;nap'; until_line t:tool 'mytool> ;;nap'
key M-/; until_has screen "b background"; key b; until_has screen "in the background"
typ ' later'; until_line t:tool 'mytool> ;;nap later'
until_has screen "the line changed, so its output is in the paste buffer" && ok "b, then typing: nothing is typed when it ends" || not_ok "b, then typing: nothing is typed when it ends" "$(screen | tail -2)"
check "...the line is as you left it" "mytool> ;;nap later" "$(cur t:tool)"
check "...and the output is in tmux's paste buffer" "napped" "$(IN show-buffer)"
key C-u; typ ';;slow'; until_line t:tool 'mytool> ;;slow'
key M-/; until_has screen "b background"; key b; until_has screen "in the background"
key M-/
until_has screen "ac: stopped slow; nothing typed" && ok "Alt-/ again in that pane stops a program in the background" || not_ok "Alt-/ again in that pane stops a program in the background" "$(screen | tail -2)"
sleep 1.3; check "...with nothing left running" 0 "$(ps -eo args | grep -cx 'sleep 30')"
check "...and the pane option is gone" "" "$(IN show -pqv -t t:tool @ac-running)"
key C-u; typ ';;'; until_line t:tool 'mytool> ;;'
key M-/; until_has screen "bash-script"
has "the menu marks a program with ▶" "▶" "$(screen | grep ' boom ')"
typ 'whe'; until_has screen "> whe"
until_has screen "runs when picked, in" && ok "...and its preview says it runs when picked, and where" || not_ok "...and its preview says it runs when picked, and where" "$(screen | grep -v '^ *$' | head -8)"
key Enter; until_gone "┌"
here=$(IN display -p -t t:tool '#{pane_current_path}')
until_line t:tool "mytool> no PROJECT in ${here##*/}" && ok "picked from the menu, it runs in the pane's folder" || not_ok "picked from the menu, it runs in the pane's folder" "$(cur t:tool)"
key C-u; key Enter

# --- menus through the popup ------------------------------------------------
until_line t:tool 'mytool>'
typ 'ssh ;;ssh'; until_line t:tool 'mytool> ssh ;;ssh'
key M-/
until_has screen "gpu.lab.example.org" && ok "menu: ;;ssh runs it, and the popup offers its choices with their notes" || not_ok "menu: ;;ssh runs it, and the popup offers its choices with their notes" "$(screen | grep -v '^ *$' | tail -8)"
screen | grep -qE 'dev-\?|Host \*' && not_ok "...the hosts, not the patterns" || ok "...the hosts, not the patterns"
typ 'gb'; until_has screen "> gb"; key Enter; until_gone "┌"
until_line t:tool 'mytool> ssh gpu-b' && ok "...the pick replaces ;;ssh" || not_ok "...the pick replaces ;;ssh" "$(cur t:tool)"
key Enter
until_has pane "received: 'ssh gpu-b'" t:tool && ok "...and the CLI reads it" || not_ok "...and the CLI reads it" "$(pane t:tool | grep -v '^ *$' | tail -2)"
until_line t:tool 'mytool>'
typ 'ssh ;;ssh:bu'; until_line t:tool 'mytool> ssh ;;ssh:bu'
key M-/
until_line t:tool 'mytool> ssh build' && ok "menu: ;;ssh:bu narrows it to one, typed at once" || not_ok "menu: ;;ssh:bu narrows it to one, typed at once" "$(cur t:tool)"
screen | grep -qF "┌" && not_ok "...with no popup" || ok "...with no popup"
key C-u; typ 'ssh g'; until_line t:tool 'mytool> ssh g'
key M-/
until_has screen "> g" && ok "menu: after a rule that names it, the popup opens with the word as the query" || not_ok "menu: after a rule that names it, the popup opens with the word as the query" "$(screen | grep -v '^ *$' | tail -6)"
check "...and only the choices that start with it" "gpu-a gpu-b" "$(screen | grep -oE 'gpu-[ab] ' | tr -d ' ' | paste -sd' ' -)"
key Enter; until_gone "┌"
until_line t:tool 'mytool> ssh gpu-a' && ok "...and the pick completes the word" || not_ok "...and the pick completes the word" "$(cur t:tool)"
key C-u; typ ';;s'; until_line t:tool 'mytool> ;;s'
key M-/; until_has screen "hosts in ~/.ssh/config"
has "menu: in a list, a menu is marked ≡" "≡" "$(screen | grep ' ssh ')"
typ 'sh'; until_has screen "> ssh"; key Enter
until_has screen "build.example.org" && ok "...picked, it runs, and its choices open in its place" || not_ok "...picked, it runs, and its choices open in its place" "$(screen | grep -v '^ *$' | tail -8)"
typ 'lab'; until_has screen "> lab"; key Enter; until_gone "┌"
until_line t:tool 'mytool> lab' && ok "...and the choice replaces ;;s" || not_ok "...and the choice replaces ;;s" "$(cur t:tool)"
key C-u; typ ';;order:sy'; until_line t:tool 'mytool> ;;order:sy'
key M-/; until_has screen "> sy"; key Enter; until_gone "┌"
until_line t:tool 'mytool> sync-all' && ok "menu: with a query, equal matches keep the menu's order, not shortest first" || not_ok "menu: with a query, equal matches keep the menu's order, not shortest first" "$(cur t:tool)"
key C-u; typ ';;drowsy'; until_line t:tool 'mytool> ;;drowsy'
key M-/; sleep 0.4
screen | grep -qF "Esc stops it" && not_ok "menu: no note in the first second" || ok "menu: no note in the first second"
until_has screen "drowsy · 1 s · Esc stops it" && ok "menu: a slow one gets the note after 1 s" || not_ok "menu: a slow one gets the note after 1 s" "$(screen | grep -v '^ *$' | tail -3)"
screen | grep -qF "b background" && not_ok "...with no b: its choices are wanted now" || ok "...with no b: its choices are wanted now"
until_has screen "the first" && ok "...then its choices" || not_ok "...then its choices" "$(screen | grep -v '^ *$' | tail -6)"
key Enter; until_gone "┌"
until_line t:tool 'mytool> alpha' && ok "...and the pick is typed" || not_ok "...and the pick is typed" "$(cur t:tool)"
key C-u; typ ';;hang'; until_line t:tool 'mytool> ;;hang'
key M-/; until_has screen "hang · 1 s"; key Escape
until_has screen "ac: stopped hang; nothing typed" && ok "menu: Esc in the note stops one that never ends" || not_ok "menu: Esc in the note stops one that never ends" "$(screen | tail -2)"
check "...the word stays" "mytool> ;;hang" "$(cur t:tool)"
sleep 1.3; check "...with nothing left running" 0 "$(ps -eo args | grep -cx 'sleep 30')"
key C-u; typ ';;broken'; until_line t:tool 'mytool> ;;broken'
key M-/
until_has screen "ac: broken failed (exit 2): no hosts file" && ok "menu: a failing one: tmux shows why" || not_ok "menu: a failing one: tmux shows why" "$(screen | grep -v '^ *$' | tail -2)"
check "...and the typed text stays" "mytool> ;;broken" "$(cur t:tool)"
key C-u; typ ';;cwd'; until_line t:tool 'mytool> ;;cwd'
key M-/
until_line t:tool "mytool> ${here##*/}" && ok "menu: it runs in the pane's folder" || not_ok "menu: it runs in the pane's folder" "$(cur t:tool)"
key C-u; key Enter

win where "env PS1='$ ' bash --norc --noprofile" "$T/proj"
until_has screen '$ '
typ 'export PROJECT=apollo'; key Enter; key C-l; until_line t:where '$'
typ 'echo ;;where'; until_line t:where '$ echo ;;where'
key M-/
until_line t:where '$ echo no PROJECT in proj' && ok "bash through the popup: the program runs in the pane's folder, without the pane's exports" || not_ok "bash through the popup: the program runs in the pane's folder, without the pane's exports" "$(cur t:where)"
key C-u
typ "printf '%s' \";;lines"; until_line t:where "\$ printf '%s' \";;lines"
key M-/; until_has screen "three"
typ "\" > '$T/lines.txt'"; key Enter; until_has pane '$ ' t:where; sleep 0.3
if [ "$(bash -c 'echo $((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1]))')" -ge 501 ]; then
    check "...and output of several lines is pasted whole" "one|two|three" "$(paste -sd'|' - < "$T/lines.txt")"
else
    check "...and output of several lines is joined for this older bash" "one two three" "$(cat "$T/lines.txt")"
fi

# bash 5.1 and later take a bracketed paste whole; older bash gets one line.
win snip "env PS1='$ ' bash --norc --noprofile"
until_has screen '$ '
bv=$(bash -c 'echo $((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1]))')     # the pane runs this bash
typ "printf '%s' \";;lo"; until_line t:snip "\$ printf '%s' \";;lo"
key M-/; until_has screen "Duis aute irure"; key Enter; until_gone "┌"
until_has screen "laborum."
typ "\" > '$T/bash-paste.txt'"; key Enter
until_has pane '$ ' t:snip; sleep 0.3
if [ "${bv:-0}" -ge 501 ]; then
    check "bash $bv: the text is pasted whole, every line kept" "$lorem" "$(cat "$T/bash-paste.txt" | tr '\r' '\n')"
    check "...and nothing ran before Enter" 0 "$(pane t:snip | grep -c 'command not found')"
else
    check "bash $bv: older bash gets the text joined into one line" "$lorem1" "$(cat "$T/bash-paste.txt")"
fi
IN set -g @ac-paste-apps 'none'
key C-l; until_line t:snip '$'
typ "printf '%s' \";;lo"; until_line t:snip "\$ printf '%s' \";;lo"
key M-/; until_has screen "Duis aute irure"; key Enter; until_gone "┌"; until_has screen "laborum."
typ "\" > '$T/bash-join.txt'"; key Enter; until_has pane '$ ' t:snip; sleep 0.3
check "@ac-paste-apps 'none': joined, even in bash" "$lorem1" "$(cat "$T/bash-join.txt")"
IN set -gu @ac-paste-apps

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

    : > "$f"
    win "$name-t" "$cmd -i NONE -n --cmd 'set rtp^=$ROOT' -c 'runtime plugin/ac.vim' -c \"call writefile([&completeopt], '$T/$name.cot0')\" '$f'"
    until_has screen "~"
    key i; typ 'Notes: ;;lo'; until_has screen 'Notes: ;;lo'
    key M-/
    until_has screen "lorem" && ok "$name: a snippet trigger opens Vim's menu" || not_ok "$name: a snippet trigger opens Vim's menu" "$(screen | head -5)"
    if [ "$name" = vim ] || nvim --version 2> /dev/null | head -1 | grep -qE 'v0\.(1[0-9]|[2-9][0-9])|v[1-9]'; then
        until_has screen "Duis aute" && ok "$name: ...with the text in a popup beside it" || not_ok "$name: ...with the text in a popup beside it" "$(screen | head -12)"
    fi
    printf '%s\n' "$(screen | head -12)" > "$T/$name.snipmenu"
    key Enter; sleep 0.3
    key Escape; typ ":call writefile([&completeopt], '$T/$name.cot')"; key Enter
    typ ':wq'; key Enter; sleep 0.5
    check "$name: Enter puts in every line, in place of ;;lo" "Notes: $lorem" "$(cat "$f")"
    check "$name: ...and puts completeopt back" "$(cat "$T/$name.cot0")" "$(cat "$T/$name.cot")"

    printf 'say  end\n' > "$f"
    win "$name-u" "$cmd -i NONE -n --cmd 'set rtp^=$ROOT' -c 'runtime plugin/ac.vim' '$f'"
    until_has screen "say  end"
    key 0; key f; key Space; key a; typ ';;da'; until_has screen 'say ;;da end'
    key M-/; until_has screen "date-stamp" || not_ok "$name: the menu opened mid-line" "$(screen | head -4)"
    key C-y; sleep 0.3
    typ 'X'; key Escape; typ ':wq'; key Enter; sleep 0.5
    check "$name: CTRL-Y: one line of text mid-line, the cursor after it" "say date '+%Y-%m-%d %H:%M:%S %Z'X end" "$(cat "$f")"

    : > "$f"
    win "$name-r" "env PROJECT=$name $cmd -i NONE -n --cmd 'set rtp^=$ROOT' -c 'runtime plugin/ac.vim' '$f'" "$T/proj"
    until_has screen "~"
    key i; typ 'n = ;;sum:6*7'; until_has screen 'n = ;;sum:6*7'
    key M-/; until_has screen 'n = 42' && ok "$name: one program runs at once, its output in place of ;;sum:6*7" || not_ok "$name: one program runs at once, its output in place of ;;sum:6*7" "$(screen | head -3)"
    typ ', ;;whe'; until_has screen 'n = 42, ;;whe'
    key M-/; until_has screen "n = 42, $name in proj" && ok "$name: ...in Vim's folder, with Vim's variables" || not_ok "$name: ...in Vim's folder, with Vim's variables" "$(screen | head -3)"
    key Enter; typ ';;l'; until_has screen ';;l'
    key M-/; until_has screen "lorem"
    has "$name: the menu marks a program run" "run" "$(screen | grep -E '(^|[^a-z])lines ' | head -1)"
    key C-y; until_has screen "three" && ok "$name: a program picked from the menu: its lines put in" || not_ok "$name: a program picked from the menu: its lines put in" "$(screen | head -6)"
    key Enter; typ ';;boom'; until_has screen ';;boom'
    key M-/
    until_has screen "ac: boom failed (exit 3): it broke" && ok "$name: a failing program: Vim shows why" || not_ok "$name: a failing program: Vim shows why" "$(screen | tail -3)"
    key Escape; typ ':wq'; key Enter; sleep 0.5
    check "$name: the saved file: outputs in place, and the failed word left as typed" "n = 42, $name in proj|one|two|three|;;boom" "$(paste -sd'|' - < "$f")"

    : > "$f"
    win "$name-s" "$cmd -i NONE -n --cmd 'set rtp^=$ROOT' -c 'runtime plugin/ac.vim' '$f'"
    until_has screen "~"
    key i; typ 'a ;;nap'; until_has screen 'a ;;nap'
    key M-/
    until_has screen "ac: nap · 1 s · Ctrl-C stops it" && ok "$name: a slow program: the message line counts" || not_ok "$name: a slow program: the message line counts" "$(screen | tail -2)"
    until_has screen "a napped" && ok "$name: ...no limit: its output is put in after 3 s" || not_ok "$name: ...no limit: its output is put in after 3 s" "$(screen | head -2)"
    key Enter; typ 'b ;;slow'; until_has screen 'b ;;slow'
    key M-/; until_has screen "ac: slow · 1 s"; key C-c
    until_has screen "ac: stopped slow; nothing typed" && ok "$name: Ctrl-C stops it" || not_ok "$name: Ctrl-C stops it" "$(screen | tail -2)"
    sleep 1.3; check "$name: ...with nothing left running" 0 "$(ps -eo args | grep -cx 'sleep 30')"
    typ ' still in Insert mode'; key Escape; typ ':wq'; key Enter; sleep 0.5
    check "$name: ...the word stays, and Insert mode too" "a napped|b ;;slow still in Insert mode" "$(paste -sd'|' - < "$f")"

    : > "$f"
    win "$name-m" "$cmd -i NONE -n --cmd 'set rtp^=$ROOT' -c 'runtime plugin/ac.vim' '$f'"
    until_has screen "~"
    key i; typ 'ssh ;;ssh:bu'; until_has screen 'ssh ;;ssh:bu'
    key M-/; until_has screen 'ssh build' && ok "$name: menu: one choice left is put in at once" || not_ok "$name: menu: one choice left is put in at once" "$(screen | head -3)"
    key Enter; typ 'ssh ;;ssh'; until_has screen 'ssh ;;ssh'
    key M-/
    until_has screen "gpu.lab.example.org" && ok "$name: menu: ;;ssh opens Vim's menu with its choices" || not_ok "$name: menu: ;;ssh opens Vim's menu with its choices" "$(screen | head -8)"
    key C-n; key C-y; until_has screen 'ssh gpu-a'
    key Enter; typ ';;s'; until_has screen ';;s'
    key M-/; until_has screen "hosts in"
    has "$name: menu: in a list, a menu is marked menu" "menu" "$(screen | grep 'hosts in' | head -1)"
    key C-n; key C-y
    until_has screen "build.example.org" && ok "$name: ...picked, its choices open" || not_ok "$name: ...picked, its choices open" "$(screen | head -8)"
    key C-y; sleep 0.3
    key Enter; typ ';;drowsy'; until_has screen ';;drowsy'
    key M-/
    until_has screen "ac: drowsy · 1 s · Ctrl-C stops it" && ok "$name: menu: a slow one: the message line counts" || not_ok "$name: menu: a slow one: the message line counts" "$(screen | tail -2)"
    until_has screen "the first" && ok "$name: ...then its choices" || not_ok "$name: ...then its choices" "$(screen | head -8)"
    key C-y; sleep 0.3
    key Enter; typ ';;hang'; until_has screen ';;hang'
    key M-/; until_has screen "ac: hang · 1 s"; key C-c
    until_has screen "ac: stopped hang; nothing typed" && ok "$name: menu: Ctrl-C stops one that never ends" || not_ok "$name: menu: Ctrl-C stops one that never ends" "$(screen | tail -2)"
    sleep 1.3; check "$name: ...with nothing left running" 0 "$(ps -eo args | grep -cx 'sleep 30')"
    key Escape; typ ':wq'; key Enter; sleep 0.5
    check "$name: the saved file: each pick in place of what was typed" "ssh build|ssh gpu-a|build|alpha|;;hang" "$(paste -sd'|' - < "$f")"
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
key C-l; until_line t:plain '$'
typ 'printf "%s" ";;lo'; until_line t:plain '$ printf "%s" ";;lo'
key M-/
until_has screen "Duis aute irure" && ok "ac.bash: a snippet of several lines opens fzf with a preview" || not_ok "ac.bash: a snippet of several lines opens fzf with a preview" "$(screen | grep -v '^ *$' | tail -8)"
key Enter; until_has screen "laborum."
typ "\" > '$T/plain.txt'"; key Enter; until_has pane '$ ' t:plain; sleep 0.3
check "ac.bash: the whole text goes into the line, ;;lo replaced" "$lorem" "$(cat "$T/plain.txt")"
key C-l; until_line t:plain '$'
typ 'echo ;;sum:6*7'; until_line t:plain '$ echo ;;sum:6*7'
key M-/; until_line t:plain '$ echo 42' && ok "ac.bash: a program runs, its output in the line" || not_ok "ac.bash: a program runs, its output in the line" "$(cur t:plain)"
key C-u; typ ';;boom'; until_line t:plain '$ ;;boom'
key M-/
until_has screen "ac: boom failed (exit 3): it broke" && ok "ac.bash: a failing program prints why" || not_ok "ac.bash: a failing program prints why" "$(screen | grep -v '^ *$' | tail -3)"
until_line t:plain '$ ;;boom' && ok "...and the line stays as typed" || not_ok "...and the line stays as typed" "$(cur t:plain)"
key C-u; key C-l; until_line t:plain '$'
typ 'echo ;;nap'; until_line t:plain '$ echo ;;nap'
key M-/
until_has screen "echo ;;nap  " && until_has screen "nap · 1 s · Ctrl-C stops it" && ok "ac.bash: a slow program: the line, then a count" || not_ok "ac.bash: a slow program: the line, then a count" "$(screen | grep -v '^ *$' | tail -3)"
until_line t:plain '$ echo napped' && ok "ac.bash: ...no limit: its output goes into the line after 3 s" || not_ok "ac.bash: ...no limit: its output goes into the line after 3 s" "$(cur t:plain)"
key C-u; typ 'echo ;;slow'; until_line t:plain '$ echo ;;slow'
key M-/; until_has screen "slow · 1 s"; key C-c
until_has screen "ac: stopped slow; nothing typed" && ok "ac.bash: Ctrl-C stops it" || not_ok "ac.bash: Ctrl-C stops it" "$(screen | grep -v '^ *$' | tail -3)"
until_line t:plain '$ echo ;;slow' && ok "ac.bash: ...and bash keeps the line" || not_ok "ac.bash: ...and bash keeps the line" "$(cur t:plain)"
sleep 1.3; check "ac.bash: ...with nothing left running" 0 "$(ps -eo args | grep -cx 'sleep 30')"
key C-u; key C-l; until_line t:plain '$'
typ 'echo ;;ssh:bu'; until_line t:plain '$ echo ;;ssh:bu'
key M-/; until_line t:plain '$ echo build' && ok "ac.bash: menu: one choice left goes into the line at once" || not_ok "ac.bash: menu: one choice left goes into the line at once" "$(cur t:plain)"
key C-u; typ 'echo ;;ssh'; until_line t:plain '$ echo ;;ssh'
key M-/
until_has screen "gpu.lab.example.org" && ok "ac.bash: menu: fzf offers its choices" || not_ok "ac.bash: menu: fzf offers its choices" "$(screen | grep -v '^ *$' | tail -8)"
typ 'lab'; key Enter; until_line t:plain '$ echo lab' && ok "ac.bash: ...the pick replaces ;;ssh" || not_ok "ac.bash: ...the pick replaces ;;ssh" "$(cur t:plain)"
key C-u; typ 'echo ;;s'; until_line t:plain '$ echo ;;s'
key M-/; until_has screen "hosts in"
typ 'sh'; key Enter
until_has screen "build.example.org" && ok "ac.bash: menu: picked from the list, its choices open" || not_ok "ac.bash: menu: picked from the list, its choices open" "$(screen | grep -v '^ *$' | tail -8)"
typ 'gpu-b'; key Enter; until_line t:plain '$ echo gpu-b' && ok "ac.bash: ...and the choice replaces ;;s" || not_ok "ac.bash: ...and the choice replaces ;;s" "$(cur t:plain)"
key C-u; typ 'echo ;;order:sy'; until_line t:plain '$ echo ;;order:sy'
key M-/; until_has screen "sync-all"; key Enter
until_line t:plain '$ echo sync-all' && ok "ac.bash: menu: equal matches keep the menu's order" || not_ok "ac.bash: menu: equal matches keep the menu's order" "$(cur t:plain)"
key C-u; typ 'echo ;;drowsy'; until_line t:plain '$ echo ;;drowsy'
key M-/
until_has screen "drowsy · 1 s · Ctrl-C stops it" && ok "ac.bash: menu: a slow one: the line, then a count" || not_ok "ac.bash: menu: a slow one: the line, then a count" "$(screen | grep -v '^ *$' | tail -3)"
until_has screen "the first"; key Enter
until_line t:plain '$ echo alpha' && ok "ac.bash: ...then its choices" || not_ok "ac.bash: ...then its choices" "$(cur t:plain)"
key C-u; typ 'echo ;;hang'; until_line t:plain '$ echo ;;hang'
key M-/; until_has screen "hang · 1 s"; key C-c
until_has screen "ac: stopped hang; nothing typed" && ok "ac.bash: menu: Ctrl-C stops one that never ends" || not_ok "ac.bash: menu: Ctrl-C stops one that never ends" "$(screen | grep -v '^ *$' | tail -3)"
until_line t:plain '$ echo ;;hang' && ok "ac.bash: ...and bash keeps the line" || not_ok "ac.bash: ...and bash keeps the line" "$(cur t:plain)"
sleep 1.3; check "ac.bash: ...with nothing left running" 0 "$(ps -eo args | grep -cx 'sleep 30')"
key C-u
IN run-shell "$ROOT/ac.tmux"

# --- bash in tmux with ac.bash: the popup hands that shell the key ----------
win hand "bash --noprofile --rcfile '$T/bashrc'" "$T/proj"
until_has screen '$ '
check "ac.bash in tmux stores its PID in the pane option @ac-bash" "$(IN display -p -t t:hand '#{pane_pid}')" "$(IN show -pqv -t t:hand @ac-bash)"
typ 'export PROJECT=apollo'; key Enter; key C-l; until_line t:hand '$'
typ 'echo ;;where'; until_line t:hand '$ echo ;;where'
key M-/
until_line t:hand '$ echo apollo in proj' && ok "...so Alt-/ reaches that shell: the program sees its exports and its folder" || not_ok "...so Alt-/ reaches that shell: the program sees its exports and its folder" "$(cur t:hand)"
key C-u; typ 'export TERM_THEME=s'; until_line t:hand '$ export TERM_THEME=s'
key M-/; until_has screen "sunlit-parchment"
screen | grep -qF "┌" && not_ok "...and its menu is fzf in the shell, not tmux's popup" "$(screen | head -4)" || ok "...and its menu is fzf in the shell, not tmux's popup"
key Escape; until_line t:hand '$ export TERM_THEME=s'; key C-u; until_line t:hand '$'
typ "python3 $ROOT/test/mytool.py"; key Enter; until_line t:hand 'mytool>'
typ 'n ;;sum:2+2'; until_line t:hand 'mytool> n ;;sum:2+2'
key M-/
until_line t:hand 'mytool> n 4' && ok "a program started from that shell still gets ac-popup" || not_ok "a program started from that shell still gets ac-popup" "$(cur t:hand)"
key C-d

for m in "$T"/*.modeline; do [ -f "$m" ] && printf '# %s mode line during the menu: %s\n' "$(basename "$m" .modeline)" "$(cat "$m")"; done
finish
