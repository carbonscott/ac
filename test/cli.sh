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
check "init --example: 3 rules" 3 "$(ac rules | tail -n +2 | wc -l | tr -d ' ')"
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
has "rules are numbered" "  5  other        =" "$(ac rules)"
out=$(ac rule rm 4); has "rule rm N" "removed rule 4: bg x=" "$out"
check "...leaves the others" "1 2 3 4" "$(ac rules | tail -n +2 | awk '{print $1}' | paste -sd' ' -)"
ac rule rm 99 > /dev/null 2>&1; check_rc "rule rm of a missing rule" 2 $?
ac rule rm 4 > /dev/null
ac rule add nolist 'zz:' > /dev/null
has "rules flags a list with no file" "(no list nolist yet)" "$(ac rules)"
check "a rule whose list has no file prints nothing, exit 0" "0" "$(ac complete 'zz:a'; echo $?)" ; ac rule rm 4 > /dev/null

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
