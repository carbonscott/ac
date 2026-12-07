#!/usr/bin/env bash
# The ac command on its own: lookups and editing the store. No tmux needed.
. "$(dirname "$0")/lib.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fresh() { export AC_HOME="$T/s$RANDOM$RANDOM"; ac init ${1-} > /dev/null; }
echo "# bash: ${AC_BASH:-bash} $("${AC_BASH:-bash}" -c 'echo $BASH_VERSION')"

# --- help, store setup -----------------------------------------------------
has "help lists the commands" "ac rule add LIST CONTEXT" "$(ac help)"
has "--version" "ac 0." "$(ac --version)"
export AC_HOME="$T/none"
out=$(ac complete x 2>&1); check_rc "complete with no store exits 2" 2 $?
has "...and says how to fix it" "run: ac init" "$out"
check "path prints the store" "$T/none" "$(ac path)"
ac init > /dev/null; check_rc "init creates a store" 0 $?
[ -f "$T/none/rules" ] && [ -d "$T/none/lists" ] && ok "init made rules and lists/" || not_ok "init made rules and lists/"
ac init > /dev/null 2>&1; check_rc "init refuses to overwrite" 2 $?
check "a blank store matches no rule" "1" "$(ac complete 'TERM_THEME=s'; echo $?)"
( unset AC_HOME XDG_CONFIG_HOME; HOME=$T/h; check "default store is ~/.config/ac" "$T/h/.config/ac" "$(ac path)" )
( unset AC_HOME; export XDG_CONFIG_HOME=$T/x; check "XDG_CONFIG_HOME is honoured" "$T/x/ac" "$(ac path)" )

# --- lookups -----------------------------------------------------------------
fresh --example
check "init --example: 5 rules" 5 "$(ac rules | tail -n +2 | wc -l | tr -d ' ')"
check "TERM_THEME=so" "so${TAB}sonoran-dusk${TAB}#e8a860${TAB}dark, Rex" "$(ac complete 'export TERM_THEME=so')"
out=$(ac complete 'export TERM_THEME=')
check "empty prefix lists all 44 themes" 44 "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
check "...each with an empty prefix field" 44 "$(printf '%s\n' "$out" | grep -c "^${TAB}")"
check "second rule: theme <word>" "merino-dark merino-light" "$(ac complete 'mytool> theme mer' | cut -f2 | paste -sd' ' -)"
check "third rule: BG_COLOR= with no colour column" "${TAB}dark${TAB}${TAB}Vim and tmux use dark colours" "$(ac complete 'BG_COLOR=' | head -1)"
check "double-quoted value" "li${TAB}light" "$(ac complete 'export BG_COLOR="li' | cut -f1,2)"
check "single-quoted value" "sonoran-dusk" "$(ac complete "TERM_THEME='sonoran-d" | cut -f2)"
ac complete 'ls -la' > /dev/null; check_rc "no rule matches: exit 1" 1 $?
check "...and prints nothing" "" "$(ac complete 'ls -la')"
out=$(ac complete 'TERM_THEME=zz'); check_rc "rule matches, no word does: exit 0" 0 $?
check "...and prints nothing" "" "$out"
ac complete 'TERM_THEME=so ' > /dev/null; check_rc "a space after the word ends it" 1 $?
ac complete add > /dev/null; check_rc "text that names a subcommand is just text" 1 $?
check "complete -- TEXT" "sonoran-dusk" "$(ac complete -- 'TERM_THEME=sono' | cut -f2)"
menu=$(ac complete --menu 'TERM_THEME=so')
has "--menu draws the colour chip" $'\033[48;2;232;168;96m' "$menu"
check "--menu keeps prefix and word first" "so${TAB}sonoran-dusk" "$(printf '%s\n' "$menu" | cut -f1,2)"
check "--menu pads words to the longest match" "merino-light  " "$(ac complete --menu 'theme merino' | tail -1 | cut -f3 | sed 's/^.*m  .\[0m //; s/.\[2m.*//')"

# --- rules -------------------------------------------------------------------
ac rule add bg 'x=' > /dev/null && ac add other w1 > /dev/null && ac rule add other '=' > /dev/null
check "first matching rule wins" "w1" "$(ac complete 'y=w' | cut -f2)"
check "...so TERM_THEME= still hits rule 1, not the catch-all" "whitby-bay" "$(ac complete 'TERM_THEME=w' | cut -f2)"
out=$(ac rule add bad '((' 2>&1); check_rc "invalid regex is refused" 2 $?
check "...and not written" 0 "$(grep -c '((' "$AC_HOME/rules")"
has "rules are numbered" "  7  other               =" "$(ac rules)"
out=$(ac rule rm 6); has "rule rm N" "removed rule 6: bg x=" "$out"
check "...leaves the others" "1 2 3 4 5 6" "$(ac rules | tail -n +2 | awk '{print $1}' | paste -sd' ' -)"
ac rule rm 99 > /dev/null 2>&1; check_rc "rule rm of a missing rule" 2 $?
ac rule rm 6 > /dev/null
ac rule add nolist 'zz:' > /dev/null
has "rules flags a list with no file" "(no list nolist yet)" "$(ac rules)"
check "a rule whose list has no file prints nothing, exit 0" "0" "$(ac complete 'zz:a'; echo $?)" ; ac rule rm 6 > /dev/null

# --- editing lists -----------------------------------------------------------
out=$(ac add themes harbour-night '#225588' dark, test)
check "add a word" "added harbour-night to themes" "$out"
check "...with colour and note" "harbour-night${TAB}#225588${TAB}dark, test" "$(grep '^harbour-night' "$AC_HOME/lists/themes.tsv")"
check "...that complete finds" "harbour-night" "$(ac complete 'TERM_THEME=harb' | cut -f2)"
out=$(ac add themes harbour-night 'dark, test, renamed note')
check "add again updates" "updated harbour-night in themes" "$out"
check "...keeps the colour when only the note is given" "harbour-night${TAB}#225588${TAB}dark, test, renamed note" "$(grep '^harbour-night' "$AC_HOME/lists/themes.tsv")"
ac add themes harbour-night '#000000' > /dev/null
check "...keeps the note when only the colour is given" "harbour-night${TAB}#000000${TAB}dark, test, renamed note" "$(grep '^harbour-night' "$AC_HOME/lists/themes.tsv")"
check "...and never duplicates" 1 "$(grep -c '^harbour-night' "$AC_HOME/lists/themes.tsv")"
ac add themes plain-word > /dev/null
check "a word alone has no trailing tabs" "plain-word" "$(grep '^plain-word' "$AC_HOME/lists/themes.tsv")"
ac add themes bad '#12' > /dev/null 2>&1; check_rc "a bad colour is refused" 2 $?
ac add themes '#hash' > /dev/null 2>&1; check_rc "a word starting with # is refused" 2 $?
ac add themes "a${TAB}b" > /dev/null 2>&1; check_rc "a word with a tab is refused" 2 $?
ac add 'a/b' w > /dev/null 2>&1; check_rc "a list name with / is refused" 2 $?
ac add themes > /dev/null 2>&1; check_rc "add with no word" 2 $?
out=$(ac add hosts build.example.org 'the build box')
has "a new list is created" "added build.example.org to hosts" "$out"
has "...with a hint when no rule offers it" "ac rule add hosts" "$out"
check "...and a header" "# word${TAB}colour${TAB}note" "$(head -1 "$AC_HOME/lists/hosts.tsv")"
ac rule add hosts 'ssh[[:space:]]+' > /dev/null
check "words with dots" "build.example.org" "$(ac complete 'ssh bu' | cut -f2)"
ac add paths '~/codes/ac' > /dev/null; ac rule add paths 'cd[[:space:]]+' > /dev/null
check "words with ~ and /" "~/codes/ac" "$(ac complete 'cd ~/co' | cut -f2)"
check "rm a word" "removed plain-word from themes" "$(ac rm themes plain-word)"
check "...it is gone" 0 "$(grep -c '^plain-word' "$AC_HOME/lists/themes.tsv")"
ac rm themes plain-word > /dev/null 2>&1; check_rc "rm a missing word" 2 $?
ac rm nolist w > /dev/null 2>&1; check_rc "rm from a missing list" 2 $?
out=$(ac ls)
has "ls shows each list's size and rules" "themes              45  1, 2" "$out"
has "ls shows lists without a rule" "other                1  none" "$out"
out=$(ac ls bg)
check "ls LIST shows an aligned table" "WORD   COLOUR  NOTE|dark           Vim and tmux use dark colours|light          Vim and tmux use light colours" "$(printf '%s\n' "$out" | paste -sd'|' -)"
ac ls nope > /dev/null 2>&1; check_rc "ls of a missing list" 2 $?

# --- folder lists, trigger rules, ac edit and ac show ------------------------
fresh --example
unset VISUAL EDITOR
decode() { local t=$1 nl=$'\n' tb=$'\t'; t=${t//"%0A"/$nl}; t=${t//"%09"/$tb}; t=${t//"%25"/%}; printf '%s' "$t"; }
has "the example store has a folder list, text-snippets" "text-snippets/       6  4, 5" "$(ac ls)"
has "...offered by a trigger rule" "  4  text-snippets       ;;   (trigger)" "$(ac rules)"
check "the trigger alone lists every entry" "bash-script date-stamp lists lorem now ssh" "$(ac complete ';;' | cut -f2 | paste -sd' ' -)"
check "trigger + prefix: PRE NAME COLOUR NOTE TRIGGER LIST" "da${TAB}date-stamp${TAB}${TAB}date '+%Y-%m-%d %H:%M:%S %Z'${TAB};;${TAB}text-snippets" "$(ac complete 'echo ;;da' | cut -f1-6)"
check "the note is the first line" "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor" "$(ac complete ';;lo' | cut -f4)"
for e in bash-script date-stamp lorem; do
    check "field 7 decodes to exactly what ac show prints: $e" "$(ac show text-snippets $e)" "$(decode "$(ac complete ";;$e" | cut -f7)")"
done
check "...which is the file less its trailing newline" "$(cat "$AC_HOME/lists/text-snippets/lorem.txt")" "$(ac show text-snippets lorem)"
check "...7 lines, a blank one between paragraphs" "7 4" "$(ac show text-snippets lorem | wc -l | tr -d ' ') $(ac show text-snippets lorem | grep -n '^$' | cut -d: -f1)"
check "% survives the encoding" "date '+%Y-%m-%d %H:%M:%S %Z'" "$(decode "$(ac complete ';;date' | cut -f7)")"
check "a word with no trigger keeps four fields" "4" "$(ac complete 'export TERM_THEME=so' | awk -F'\t' '{ print NF }')"
ac complete 'a;;b' > /dev/null; check_rc "a trigger inside a word does not fire" 1 $?
check "...but one after a quote does" "lorem" "$(ac complete 'say ";;lo' | cut -f2)"
check "...and one after = does" "lorem" "$(ac complete 'X=;;lo' | cut -f2)"
check "...and one after a no-break space, as in Claude Code's prompt" "lorem" "$(ac complete "$(printf '\342\235\257\302\240;;lo')" | cut -f2)"
out=$(ac complete ';;*'); check_rc "a glob character in the prefix is literal" 0 $?
check "...and matches nothing" "" "$out"
menu=$(ac complete --menu ';;b')
check "--menu: PRE NAME, then TRIGGER LIST after the display" "b${TAB}bash-script${TAB};;${TAB}text-snippets" "$(printf '%s\n' "$menu" | cut -f1,2,4,5)"
has "--menu shows the note" "#!/usr/bin/env bash" "$(printf '%s\n' "$menu" | cut -f3)"
check "ac show for a word prints the word" "sonoran-dusk" "$(ac show themes sonoran-dusk)"
ac show text-snippets nope > /dev/null 2>&1; check_rc "ac show of a missing entry" 2 $?
ac show nolist x > /dev/null 2>&1; check_rc "ac show of a missing list" 2 $?

printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/editor.log"\nfor f; do :; done\nprintf "Check the logs first\\nthen the config\\n" > "$f"\n' "$T" > "$T/ed"; chmod +x "$T/ed"
out=$(EDITOR="$T/ed" ac edit notes first)
has "ac edit makes a new folder list" "added first to notes" "$out"
has "...with a hint when no rule offers it" "ac rule add --trigger notes" "$out"
check "...one file per entry, NAME.txt" "Check the logs first|then the config" "$(paste -sd'|' - < "$AC_HOME/lists/notes/first.txt")"
has "ac ls marks folder lists with /" "notes/               1  none" "$(ac ls)"
check "ac ls LIST: names, kinds and notes" "NAME   KIND  NOTE|first  text  Check the logs first" "$(ac ls notes | paste -sd'|' -)"
out=$(VISUAL="$T/ed --wait" EDITOR=false ac edit notes first)
check "ac edit again saves in place, VISUAL first, with its arguments" "saved first in notes|--wait $AC_HOME/lists/notes/first.txt" "$out|$(tail -1 "$T/editor.log")"
out=$(EDITOR=true ac edit notes empty); check "an entry left empty is not saved" "nothing saved: the text was empty" "$out"
[ ! -e "$AC_HOME/lists/notes/empty.txt" ] && ok "...and leaves no file" || not_ok "...and leaves no file"
out=$(EDITOR=true ac edit brandnew x)
[ ! -e "$AC_HOME/lists/brandnew" ] && ok "...nor an empty new list" || not_ok "...nor an empty new list"
EDITOR="$T/ed" ac edit themes x > /dev/null 2>&1; check_rc "ac edit refuses a file list" 2 $?
EDITOR="$T/ed" ac edit notes 'bad/name' > /dev/null 2>&1; check_rc "ac edit refuses a name with /" 2 $?
printf 'Review this diff.\n\nSay what breaks.\n\n\n' > "$T/review.md"
out=$(ac add notes review < "$T/review.md"); check "ac add LIST NAME < FILE, for a folder list" "added review to notes" "$out"
check "...trailing blank lines dropped" "Review this diff.||Say what breaks." "$(ac show notes review | paste -sd'|' -)"
out=$(printf 'v2\n' | ac add notes review); check "...again updates it" "updated review in notes" "$out"
ac add notes x '#123456' note < "$T/review.md" > /dev/null 2>&1; check_rc "...but takes no colour or note" 2 $?
out=$(ac add notes y < /dev/null 2>&1); check_rc "...and refuses empty text" 2 $?
out=$(ac add themes multi "$(printf 'one\ntwo')" 2>&1); check_rc "a file list refuses text with a newline" 2 $?
has "...and points to ac edit" "ac edit LIST NAME" "$out"
printf 'From the md file\r\nsecond\r\n' > "$AC_HOME/lists/notes/plan.md"
check "a hand-made entry with another extension" "plan" "$(ac complete --menu ';;pl' 2> /dev/null; ac rule add --trigger notes ,, > /dev/null; ac complete ',,pl' | cut -f2)"
check "...CR line ends dropped" "From the md file|second" "$(ac show notes plan | paste -sd'|' -)"
EDITOR="$T/ed" ac edit notes plan > /dev/null
check "ac edit opens the file that is there, not NAME.txt" "$AC_HOME/lists/notes/plan.md" "$(tail -1 "$T/editor.log")"
touch "$AC_HOME/lists/notes/.plan.md.swp" "$AC_HOME/lists/notes/plan.md~"
check "dot files and backups are not entries" "first plan review" "$(ac complete ',,' | cut -f2 | paste -sd' ' -)"
has "rule add --trigger writes LIST:trigger TEXT" "notes:trigger ,," "$(cat "$AC_HOME/rules")"
for bad in 'a b' '"' '' 'x=' 'a\b'; do
    ac rule add --trigger notes "$bad" > /dev/null 2>&1; rc=$?; check_rc "a trigger cannot be $(printf %q "$bad")" 2 $rc
done
ac rule add --trigger themes @@ > /dev/null
check "a trigger rule on a file list" "so${TAB}sonoran-dusk${TAB}#e8a860${TAB}dark, Rex${TAB}@@${TAB}themes${TAB}" "$(ac complete '@@so')"
check "rm an entry of a folder list" "removed first from notes" "$(ac rm notes first)"
[ ! -e "$AC_HOME/lists/notes/first.txt" ] && ok "...its file is gone" || not_ok "...its file is gone"
ac rm notes first > /dev/null 2>&1; check_rc "...and a second rm fails" 2 $?
mkdir -p "$AC_HOME/lists/big"; i=0
while [ $i -lt 300 ]; do printf 'entry %d\nmore text\n' $i > "$AC_HOME/lists/big/e$i.txt"; i=$((i + 1)); done
ac rule add --trigger big '::' > /dev/null
start=$(date +%s); n=$(ac complete '::' | wc -l | tr -d ' '); secs=$(( $(date +%s) - start ))
check "a folder list of 300 entries" 300 "$n"
[ "$secs" -le 2 ] && ok "...listed in ${secs}s" || not_ok "...listed in ${secs}s"

# --- programs: entries whose file is executable ------------------------------
fresh --example
P=$AC_HOME/lists/text-snippets
[ -x "$P/now.sh" ] && ok "init --example keeps the run bit of now.sh" || not_ok "init --example keeps the run bit of now.sh"
check "ac ls LIST marks a program run, its note skipping a leading #" "now          run   the date and time, now" "$(ac ls text-snippets | grep '^now')"
check "a text entry stays text" "date-stamp   text  date '+%Y-%m-%d %H:%M:%S %Z'" "$(ac ls text-snippets | grep '^date-stamp')"
check "complete: a program adds KIND run and an empty ARG" "now${TAB};;${TAB}text-snippets${TAB}run${TAB}" "$(ac complete ';;no' | cut -f2,5,6,8,9)"
check "...nine fields" 9 "$(ac complete ';;no' | awk -F'\t' '{ print NF }')"
check "...and text entries keep seven" 7 "$(ac complete ';;lo' | awk -F'\t' '{ print NF }')"
has "--menu marks a program with ▶" "▶" "$(ac complete --menu ';;no' | cut -f3)"
ac complete --menu ';;lo' | cut -f3 | grep -q '▶' && not_ok "...and text without it" || ok "...and text without it"
printf '#!/bin/sh\n# add, subtract, multiply: ;;sum:17*23\necho $(( $1 ))\n' > "$T/sum.sh"
out=$(ac add --run text-snippets sum < "$T/sum.sh"); check "ac add --run" "added sum to text-snippets, as a program" "$out"
[ -x "$P/sum.txt" ] && ok "...sets the run bit" || not_ok "...sets the run bit"
check "the note skips the #! line and a leading #" "add, subtract, multiply: ;;sum:17*23" "$(ac complete ';;su' | cut -f4)"
printf '#!/usr/bin/env -S uv run --script\n# /// script\n# dependencies = ["pandas"]\n# ///\n# summary statistics: ;;stats:3,1,2\nprint(1)\n' | ac add --run text-snippets uvstats > /dev/null
check "a uv script's note skips its /// script block" "summary statistics: ;;stats:3,1,2" "$(ac complete ';;uvst' | cut -f4)"
ac rm text-snippets uvstats > /dev/null
check ";;sum:17*23: PRE is the name, ARG the text after the colon" "su${TAB}sum${TAB}:17*23" "$(ac complete ';;su:17*23' | cut -f1,2,9)"
check "...an empty ARG is still an ARG" ":" "$(ac complete ';;sum:' | cut -f9)"
check "...and only the first colon splits" ":a:b" "$(ac complete ';;sum:a:b' | cut -f9)"
out=$(ac complete ';;lo:x'); check_rc "with an ARG, text entries do not match: exit 0" 0 $?
check "...and print nothing" "" "$out"
check "with an ARG, every program and menu matches an empty name" "lists now ssh sum" "$(ac complete ';;:5' | cut -f2 | paste -sd' ' -)"
ac add hosts db.example.org:5432 > /dev/null; ac rule add hosts 'psql[[:space:]]+' > /dev/null
check "a file list does not split at a colon" "db.example.org:5432" "$(ac complete 'psql db.example.org:54' | cut -f2)"
: > "$P/aaa.txt"; printf 'x\n' > "$P/zzz.txt"
check "an empty file before a program does not shift the kinds" "now:run sum:run zzz:" "$(ac complete ';;' | awk -F'\t' '$2 ~ /^(now|sum|zzz)$/ { printf "%s%s:%s", s, $2, $8; s = " " }')"
rm -f "$P/aaa.txt" "$P/zzz.txt"

check "ac run: the program's output, \$1 the argument" "391" "$(ac run text-snippets sum '17*23')"
now=$(ac run text-snippets now)
case $now in 20[0-9][0-9]-[01][0-9]-[0-3][0-9]\ [0-2][0-9]:[0-5][0-9]:[0-5][0-9]\ *) ok "ac run now: a file with no #! line runs, and prints the date" ;; *) not_ok "ac run now: a file with no #! line runs, and prints the date" "got $now" ;; esac
printf 'echo "${BASH_VERSION:+bash}"\n' | ac add --run text-snippets which > /dev/null
check "...and bash runs it" "bash" "$(ac run text-snippets which)"
printf '#!/usr/bin/awk -f\nBEGIN { print "awk got " ARGV[1] }\n' | ac add --run text-snippets awky > /dev/null
check "the #! line picks the program" "awk got 7" "$(ac run text-snippets awky 7)"
printf 'printf "%%s|%%s|%%s|" "$PWD" "$AC_LINE" "$#"; read x; echo "stdin[$x]"; echo; echo\n' | ac add --run text-snippets ctx > /dev/null
mkdir -p "$T/here"
check "it runs in the caller's folder, sees its variables, reads an empty stdin; trailing newlines go" "$T/here|say |0|stdin[]" "$(cd "$T/here" && echo typed | AC_LINE='say ' ac run text-snippets ctx)"
printf 'echo partial; echo "first problem" >&2; echo "the cause" >&2; exit 3\n' | ac add --run text-snippets boom > /dev/null
out=$(ac run text-snippets boom 2>&1); check_rc "a failing program: exit 1" 1 $?
check "...one line: the exit code and stderr's last line, no output" "ac: boom failed (exit 3): the cause" "$out"
printf 'exit 0\n' | ac add --run text-snippets quiet > /dev/null
out=$(ac run text-snippets quiet 2>&1); rc=$?
check "a program that prints nothing fails" "ac: quiet printed nothing|1" "$out|$rc"
printf 'sleep 30 & sleep 30\n' | ac add --run text-snippets slow > /dev/null
start=$(date +%s); out=$(AC_RUN_TIMEOUT=1 ac run text-snippets slow 2>&1); rc=$?; secs=$(( $(date +%s) - start ))
check "AC_RUN_TIMEOUT=1: a slow program is stopped" "ac: slow timed out after 1 s|1" "$out|$rc"
[ "$secs" -le 3 ] && ok "...within ${secs}s" || not_ok "...within ${secs}s"
sleep 0.3
check "...with its children" 0 "$(ps -eo args | grep -cx 'sleep 30')"
printf 'sleep 5.5; echo "late but here"\n' | ac add --run text-snippets late > /dev/null
start=$(date +%s); out=$(ac run text-snippets late 2>&1); rc=$?; secs=$(( $(date +%s) - start ))
check "no limit by default: a program of 5.5 s finishes" "late but here|0" "$out|$rc"
[ "$secs" -ge 5 ] && ok "...after ${secs}s" || not_ok "...after ${secs}s"
check "AC_RUN_TIMEOUT=0 is no limit too" "391" "$(AC_RUN_TIMEOUT=0 ac run text-snippets sum '17*23')"
for sig in TERM INT; do
    # ac itself in the background, with job control on, so INT is not ignored
    set -m
    if [ -n "${AC_BASH-}" ]; then "$AC_BASH" "$ROOT/bin/ac" run text-snippets slow > "$T/stopped.out" 2>&1 &
    else "$ROOT/bin/ac" run text-snippets slow > "$T/stopped.out" 2>&1 &
    fi
    p=$!
    set +m
    sleep 0.5; kill -$sig $p; wait $p; rc=$?
    check "$sig stops ac run, and it says so" "ac: slow was stopped|1" "$(cat "$T/stopped.out")|$rc"
    sleep 1.2
    check "...with the program's children" 0 "$(ps -eo args | grep -cx 'sleep 30')"
done
ac run text-snippets lorem > /dev/null 2>&1; check_rc "ac run refuses text" 2 $?
has "...and says how to make it a program" "ac edit --run text-snippets lorem" "$(ac run text-snippets lorem 2>&1)"
ac run themes sonoran-dusk > /dev/null 2>&1; check_rc "ac run refuses a file list" 2 $?
ac run text-snippets nope > /dev/null 2>&1; check_rc "ac run of a missing entry" 2 $?
AC_RUN_TIMEOUT=soon ac run text-snippets sum 1 > /dev/null 2>&1; check_rc "a bad AC_RUN_TIMEOUT is refused" 2 $?
ac add --run themes x < "$T/sum.sh" > /dev/null 2>&1; check_rc "ac add --run refuses a file list" 2 $?
out=$(ac add --run tools sum < "$T/sum.sh"); has "ac add --run starts a folder list" "added sum to tools, as a program" "$out"
has "...with a hint when no rule offers it" "ac rule add --trigger tools" "$out"
ac add --run tools2 x < /dev/null > /dev/null 2>&1; [ ! -e "$AC_HOME/lists/tools2" ] && ok "...but leaves no folder when the text is empty" || not_ok "...but leaves no folder when the text is empty"
out=$(EDITOR="$T/ed" ac edit --run notes2 first); has "ac edit --run" "added first to notes2, as a program" "$out"
[ -x "$AC_HOME/lists/notes2/first.txt" ] && ok "...sets the run bit" || not_ok "...sets the run bit"
has "help shows ac run" "ac run LIST NAME [ARG]" "$(ac help)"

# --- menus: executable .menu entries whose output is the choices -------------
fresh --example
P=$AC_HOME/lists/text-snippets
# The example store's ssh.menu reads ~/.ssh/config: here, a home of its own.
REAL_HOME=$HOME; export HOME=$T/mh
mkdir -p "$HOME/.ssh"
cat > "$HOME/.ssh/config" <<'EOF'
Host *
    ServerAliveInterval 30
Host build
    HostName build.example.org
Host gpu-a gpu-b
    HostName gpu.lab.example.org
Host dev-?
    User me
Host scratch
    User me
Match host *.internal
    User ops
Host lab
    HostName lab.example.org
EOF
[ -x "$P/ssh.menu" ] && ok "init --example: the example ssh.menu, with its run bit" || not_ok "init --example: the example ssh.menu, with its run bit" "$(ls -l "$P")"
ac rm text-snippets ssh > /dev/null
out=$(ac add --menu text-snippets ssh < "$ROOT/examples/lists/text-snippets/ssh.menu"); check "ac add --menu" "added ssh to text-snippets, as a menu" "$out"
[ -x "$P/ssh.menu" ] && ok "...writes NAME.menu with the run bit" || not_ok "...writes NAME.menu with the run bit" "$(ls -l "$P")"
check "ac ls LIST: its kind is menu, its note the line after #!" "ssh menu hosts in ~/.ssh/config and the files it includes" "$(ac ls text-snippets | grep '^ssh ' | tr -s ' ')"
check "in a list, a menu adds KIND menu and an empty ARG" "ssh${TAB};;${TAB}text-snippets${TAB}menu${TAB}" "$(ac complete ';;' | grep "^${TAB}ssh" | cut -f2,5,6,8,9)"
has "--menu marks a menu with ≡" "≡" "$(ac complete --menu ';;' | grep "${TAB}ssh${TAB}" | cut -f3)"
out=$(ac complete ';;ssh'); check_rc "named in full, the menu runs: exit 0" 0 $?
check "...and its lines are the choices, Host * and dev-? and Match left out" "build gpu-a gpu-b scratch lab" "$(printf '%s\n' "$out" | cut -f2 | paste -sd' ' -)"
check "...each as a word after a trigger: PRE NAME COLOUR NOTE TRIGGER LIST TEXT" "${TAB}build${TAB}${TAB}build.example.org${TAB};;ssh${TAB}text-snippets${TAB}" "$(printf '%s\n' "$out" | head -1)"
check "...a choice with no note has none" "${TAB}scratch${TAB}${TAB}${TAB};;ssh${TAB}text-snippets${TAB}" "$(printf '%s\n' "$out" | grep scratch)"
check ";;ssh:bu: the ARG narrows the choices, and ;;ssh: is what the pick replaces before it" "bu${TAB}build${TAB}${TAB}build.example.org${TAB};;ssh:${TAB}text-snippets${TAB}" "$(ac complete ';;ssh:bu')"
check ";;ssh:g" "gpu-a gpu-b" "$(ac complete ';;ssh:g' | cut -f2 | paste -sd' ' -)"
out=$(ac complete ';;ssh:zz'); check_rc "narrowed to nothing: exit 0" 0 $?
check "...and nothing printed" "" "$out"
check "the only match opens too, the typed text being the trigger" "build|;;ss" "$(ac complete ';;ss' | head -1 | cut -f2,5 | tr '\t' '|')"
printf 'ssh-keygen -t ed25519\n' | ac add text-snippets ssh-key > /dev/null
check "named in full, it opens even beside other matches" "build" "$(ac complete ';;ssh' | head -1 | cut -f2)"
check "...and with a name only begun, both are listed" "ssh-key: ssh:menu" "$(ac complete ';;ss' | awk -F'\t' '{ print $2 ":" $8 }' | sort | paste -sd' ' -)"
check "--menu: the choices with their notes" "build    build.example.org" "$(ac complete --menu ';;ssh' | head -1 | cut -f3 | sed 's/\x1b\[[0-9;]*m//g; s/^ *//')"
check "ac run on a menu prints what it printed" "build${TAB}${TAB}build.example.org" "$(ac run text-snippets ssh | head -1)"
mkdir -p "$T/ih/.ssh/conf.d"
printf 'Include conf.d/*.conf\nHost main\n    HostName main.example.org\nInclude ~/.ssh/extra missing.conf\n' > "$T/ih/.ssh/config"
printf 'Host alpha main\n    HostName alpha.example.org\n' > "$T/ih/.ssh/conf.d/a.conf"
printf 'Host beta\n' > "$T/ih/.ssh/conf.d/b.conf"
printf 'Host gamma *.gamma\n' > "$T/ih/.ssh/extra"
check "the example ssh.menu reads what Include names: from ~/.ssh, ~/, globs; a name once; a missing file skipped" \
    "main:main.example.org alpha:alpha.example.org beta: gamma:" \
    "$(HOME=$T/ih ac run text-snippets ssh | awk -F'\t' '{ printf "%s%s:%s", (NR > 1 ? " " : ""), $1, $3 }')"
out=$(HOME=$T/nossh ac complete ';;ssh' 2>&1); rc=$?
check "...and with no ~/.ssh/config, it fails, saying so" "3|ac: ssh failed (exit 1): no ~/.ssh/config to read" "$rc|$out"

out=$(ac rule add text-snippets/ssh '(^|[[:space:]])ssh[[:space:]]+'); check "a rule can name a menu" "added rule 6: offer text-snippets/ssh after (^|[[:space:]])ssh[[:space:]]+" "$out"
check "...then the word narrows its choices, as a plain word" "g${TAB}gpu-a${TAB}${TAB}gpu.lab.example.org" "$(ac complete 'ssh g' | head -1)"
check "...an empty word offers them all" 5 "$(ac complete 'ssh ' | wc -l | tr -d ' ')"
has "...ac rules lists it" "  6  text-snippets/ssh   (^|[[:space:]])ssh[[:space:]]+" "$(ac rules)"
has "...and ac ls counts it for its list" "text-snippets/       7  4, 5, 6" "$(ac ls)"
ac rule add text-snippets/now 'run[[:space:]]+' > /dev/null 2>&1; check_rc "a rule cannot name a program" 2 $?
has "...and says so" "ac edit --menu text-snippets now" "$(ac rule add text-snippets/now 'x' 2>&1)"
has "a rule may name a menu not written yet, with a note" "write one with: ac edit --menu text-snippets hosts" "$(ac rule add text-snippets/hosts 'scp[[:space:]]+')"
has "...ac rules flags it" "(no menu text-snippets/hosts yet)" "$(ac rules)"
out=$(ac complete 'scp x' 2>&1); rc=$?
check "...and complete there: exit 3, with why" "3|ac: there is no menu 'hosts' in text-snippets" "$rc|$out"
ac rule rm 7 > /dev/null
ac rule add 'bad/x/y' 'z' > /dev/null 2>&1; check_rc "a rule names LIST/NAME, no deeper" 2 $?

printf '#!/bin/sh\n# where it runs\nprintf "%%s\\t\\t%%s\\n" "${PWD##*/}" "line=[$AC_LINE] app=[$AC_APP] store=[$AC_HOME]"\n' | ac add --menu text-snippets ctx > /dev/null
mkdir -p "$T/menuhere"
check "a menu runs in the caller's folder, with AC_LINE, AC_APP and AC_HOME" "menuhere|line=[say ] app=[vim] store=[$AC_HOME]" "$(cd "$T/menuhere" && AC_APP=vim ac complete 'say ;;ctx' | cut -f2,4 | tr '\t' '|')"
check "...AC_LINE is what is before ;;ctx:ARG too" "line=[say ]" "$(ac complete 'say ;;ctx:' | cut -f4 | sed 's/ app=.*//')"
ac complete ';;ctx' > /dev/null; AC_STATUS=$T/status ac complete ';;ctx' > /dev/null
check "AC_STATUS: a front end learns the name of the menu that runs" "ctx" "$(cat "$T/status")"
printf '#!/bin/sh\n# broken\necho partial; echo "no config here" >&2; exit 2\n' | ac add --menu text-snippets broke > /dev/null
out=$(ac complete ';;broke' 2>&1); rc=$?
check "a failing menu: exit 3, its exit code and stderr's last line, no choices" "3|ac: broke failed (exit 2): no config here" "$rc|$out"
printf '#!/bin/sh\n# empty\nexit 0\n' | ac add --menu text-snippets none > /dev/null
out=$(ac complete ';;none' 2>&1); rc=$?
check "a menu that prints nothing: exit 3, and says so" "3|ac: none offered no choices" "$rc|$out"
printf '#!/bin/sh\n# comments and blanks\nprintf "# a comment\\n\\nreal\\n"\n' | ac add --menu text-snippets skip > /dev/null
check "a menu's comment and blank lines are not choices" "real" "$(ac complete ';;skip' | cut -f2)"
printf '#!/bin/sh\n# slow\nsleep 30 & sleep 30\n' | ac add --menu text-snippets slowm > /dev/null
out=$(AC_RUN_TIMEOUT=1 ac complete ';;slowm' 2>&1); rc=$?
check "AC_RUN_TIMEOUT stops a slow menu too" "3|ac: slowm timed out after 1 s" "$rc|$out"
sleep 1.3
set -m
if [ -n "${AC_BASH-}" ]; then "$AC_BASH" "$ROOT/bin/ac" complete ';;slowm' > "$T/menu-stop.out" 2>&1 &
else "$ROOT/bin/ac" complete ';;slowm' > "$T/menu-stop.out" 2>&1 &
fi
p=$!
set +m
sleep 0.5; kill -TERM $p; wait $p; rc=$?
check "TERM stops ac complete while a menu runs: exit 3, and it says so" "3|ac: slowm was stopped" "$rc|$(cat "$T/menu-stop.out")"
sleep 1.2
check "...with the menu's children" 0 "$(ps -eo args | grep -cx 'sleep 30')"

printf 'plain text\n' | ac add text-snippets kinds > /dev/null
check "ac add --menu turns text into a menu, renaming its file" "updated kinds in text-snippets, as a menu|kinds.menu" "$(printf '#!/bin/sh\necho a\n' | ac add --menu text-snippets kinds)|$(ls "$P" | grep '^kinds')"
check "ac add --run turns a menu into a program" "updated kinds in text-snippets, as a program|kinds.txt|run" "$(printf '#!/bin/sh\necho b\n' | ac add --run text-snippets kinds)|$(ls "$P" | grep '^kinds')|$(ac complete ';;kinds' | cut -f8)"
printf '#!/bin/sh\necho c\n' | ac add --menu text-snippets kinds > /dev/null; printf '#!/bin/sh\necho d\n' | ac add text-snippets kinds > /dev/null
check "plain ac add keeps a menu a menu" "kinds.menu|d" "$(ls "$P" | grep '^kinds')|$(ac complete ';;kinds' | cut -f2)"
chmod -x "$P/kinds.menu"
check "a .menu file with no run bit is text" "text" "$(ac ls text-snippets | awk '$1 == "kinds" { print $2 }')"
printf '#!/bin/sh\nprintf "x\\n"\n' > "$T/menu-src"; printf '#!/bin/sh\ncp "%s" "$1"\n' "$T/menu-src" > "$T/ed-menu"; chmod +x "$T/ed-menu"
out=$(VISUAL="$T/ed-menu" ac edit --menu tools2 pick); has "ac edit --menu" "added pick to tools2, as a menu" "$out"
[ -x "$AC_HOME/lists/tools2/pick.menu" ] && ok "...writes NAME.menu with the run bit" || not_ok "...writes NAME.menu with the run bit"
ac add --menu themes x < "$P/ssh.menu" > /dev/null 2>&1; check_rc "ac add --menu refuses a file list" 2 $?

check "the example lists.menu, after ac ls" "text-snippets themes tools2" "$(ac complete 'ac ls t' | cut -f2 | paste -sd' ' -)"
check "...with counts as notes" "44 words" "$(ac complete 'ac edit them' | cut -f4)"
has "help shows ac add --menu" "--run|--menu" "$(ac help)"
has "help shows a rule that names a menu" "ac rule add LIST/NAME CONTEXT" "$(ac help)"
export HOME=$REAL_HOME

# --- hand edits and symlinks -------------------------------------------------
printf '\n  # an indented comment\n\n' >> "$AC_HOME/rules"
printf '# another comment\n\nzebra-word\t#ffffff\n' >> "$AC_HOME/lists/themes.tsv"
check "comments and blank lines are skipped" "zebra-word" "$(ac complete 'TERM_THEME=zeb' | cut -f2)"
mkdir "$T/elsewhere"; mv "$AC_HOME/lists/bg.tsv" "$T/elsewhere/bg.tsv"; ln -s "$T/elsewhere/bg.tsv" "$AC_HOME/lists/bg.tsv"
ac add bg grey > /dev/null; ac rm bg dark > /dev/null
[ -L "$AC_HOME/lists/bg.tsv" ] && ok "a symlinked list stays a symlink after add and rm" || not_ok "a symlinked list stays a symlink after add and rm"
check "...and the edits land in the real file" "light grey" "$(grep -v '^#' "$T/elsewhere/bg.tsv" | cut -f1 | paste -sd' ' -)"

# --- speed -------------------------------------------------------------------
start=$(date +%s)
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do ac complete 'TERM_THEME=s' > /dev/null; done
secs=$(( $(date +%s) - start ))
[ "$secs" -le 3 ] && ok "20 lookups in ${secs}s" || not_ok "20 lookups took ${secs}s"

finish
