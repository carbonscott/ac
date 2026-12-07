# ac for bash. Source it from ~/.bashrc:
#   source /path/to/ac/shell/ac.bash
# Alt-/ completes the word before the cursor; several matches open fzf in
# place of the prompt. An entry with several lines of text goes into the line
# whole; bash runs nothing until you press Enter. An entry that is a program
# is run here, in this shell's folder and with its variables, and what it
# prints goes into the line; if it fails, its message is printed instead.
# While it runs, Ctrl-C or Esc stop it (the line stays), and after 1 s a note
# counts its seconds.
# Inside tmux, the popup hands this shell the key while it waits at its
# prompt (it stores its PID in the pane option @ac-bash); in any other
# program in the pane, tmux's popup answers as before.
# To keep tmux's popup in bash too, source this only outside tmux:
#   [ -z "$TMUX" ] && source /path/to/ac/shell/ac.bash
# Needs bash 4 or later (READLINE_LINE); on older bash it does nothing.
[ "${BASH_VERSINFO[0]:-0}" -ge 4 ] || return 0 2> /dev/null

# Run a program; print what it printed, or say why not on stderr and fail.
# The terminal's signal keys are off while it runs, so Ctrl-C reaches this
# loop and not bash, which would drop the line; keys are read with dd, as
# bash's own read -n turns them back on. bash clears its line while a bind -x
# command runs, so after 1 s the note repeats the line, then counts.
_ac_wait() { # list name argf line-before-the-word line-up-to-the-cursor
    local d tty=/dev/tty old k t0 el i=0 shown='' runner of='' note w=$((${COLUMNS:-80} - 1)) text
    local -a sp=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
    d=$(mktemp -d "${TMPDIR:-/tmp}/ac.XXXXXX") || return 1
    (
        trap 'kill -TERM "$c" 2> /dev/null' TERM
        AC_LINE=$4 AC_APP=bash ac run "$1" "$2" ${3:+"${3#:}"} > "$d/out" 2> "$d/err" &
        c=$!
        wait "$c"; rc=$?
        kill -0 "$c" 2> /dev/null && { wait "$c"; rc=$?; }   # the trap cut the wait short
        echo "$rc" > "$d/rc.new" && mv "$d/rc.new" "$d/rc"
    ) > /dev/null 2>&1 &
    runner=$!
    [ "${AC_RUN_TIMEOUT:-0}" -gt 0 ] 2> /dev/null && of=" of $AC_RUN_TIMEOUT"
    old=$(stty -g < "$tty" 2> /dev/null)
    stty -isig -echo -icanon min 0 time 1 < "$tty" 2> /dev/null    # dd waits 0.1 s at most
    t0=${EPOCHREALTIME/[.,]/}
    while [ ! -e "$d/rc" ]; do
        k=$(dd bs=1 count=1 2> /dev/null < "$tty")
        if [ "$k" = $'\003' ] || { [ "$k" = $'\033' ] && [ -z "$(dd bs=2 count=1 2> /dev/null < "$tty")" ]; }; then
            kill -TERM "$runner" 2> /dev/null; wait "$runner" 2> /dev/null
            stty "$old" < "$tty" 2> /dev/null
            printf '\r\033[K' > "$tty"
            printf 'ac: stopped %s; nothing typed\n' "$2" >&2
            rm -rf "$d"; return 1
        fi
        i=$((i + 1))
        if [ -n "$t0" ]; then el=$(((${EPOCHREALTIME/[.,]/} - t0) / 1000000)); else el=$((i / 10)); fi
        if [ "$el" -ge 1 ]; then
            note="  ${sp[i % 10]} $2 · $el s$of · Ctrl-C stops it"
            text=$5
            [ $((${#text} + ${#note})) -le "$w" ] || text="…${text:$((${#text} + ${#note} + 1 - w))}"
            printf '\r%s\033[33m%s\033[0m\033[K' "$text" "${note:0:$w}" > "$tty"
            shown=1
        fi
    done
    stty "$old" < "$tty" 2> /dev/null
    [ -n "$shown" ] && printf '\r\033[K' > "$tty"
    wait "$runner" 2> /dev/null
    if [ "$(cat "$d/rc")" != 0 ]; then
        printf '%s\n' "$(tail -1 "$d/err")" >&2
        rm -rf "$d"; return 1
    fi
    cat "$d/out"
    rm -rf "$d"
}

_ac_readline() {
    local line=${READLINE_LINE:0:READLINE_POINT} out first pre trig list argf n before pick name text kind gone err
    out=$(ac complete --menu "$line") && [ -n "$out" ] || return 0
    # Each line: PRE NAME DISPLAY [TRIGGER LIST TEXT [KIND ARG]]
    first=${out%%$'\n'*}
    pre=$(printf '%s\n' "$first" | cut -f1)
    trig=$(printf '%s\n' "$first" | cut -f4)
    list=$(printf '%s\n' "$first" | cut -f5)
    argf=$(printf '%s\n' "$first" | cut -f8)     # ":ARG" after a program's name, or empty
    n=$(printf '%s\n' "$out" | wc -l)
    pick=''
    if [ "$n" -eq 1 ]; then
        pick=$(printf '%s\n' "$out" | cut -f2-)
        if [ "$(printf '%s\n' "$pick" | cut -f6)" != run ]; then    # a program runs at once
            case $(printf '%s\n' "$pick" | cut -f5) in *%0A*) pick='' ;; esac   # several lines: show them first
        fi
    fi
    if [ -z "$pick" ]; then
        # bash clears the line before running a bind -x command, and fzf draws
        # on that row, so fzf's prompt shows the text before the word instead.
        before=${line:0:$((${#line} - ${#trig} - ${#pre} - ${#argf}))}$trig
        [ ${#before} -le 40 ] || before="…${before:$((${#before} - 39))}"
        local -a preview=()
        if printf '%s\n' "$out" | cut -f6 | grep -q .; then
            preview=(--height=16 "--preview=[ {6} = run ] && printf '\\033[33m▶ runs when picked, in %s\\033[0m\\n\\n' \"\$AC_DIR\"; $(printf '%q' "$(command -v ac)") show $list {1}" --preview-window=right,60%,wrap)
        fi
        pick=$(printf '%s\n' "$out" | cut -f2- |
            AC_DIR=${PWD/#$HOME/\~} SHELL=/bin/sh fzf --ansi --height=12 --reverse --no-info -d '\t' --with-nth 2 \
                --prompt="${before:-> }" --query="$pre" "${preview[@]}")
    fi
    [ -n "$pick" ] || return 0
    # The pick's line: NAME DISPLAY [TRIGGER LIST TEXT [KIND ARG]]
    name=$(printf '%s\n' "$pick" | cut -f1)
    text=$(printf '%s\n' "$pick" | cut -f5)
    kind=$(printf '%s\n' "$pick" | cut -f6)
    gone=$((${#trig} + ${#pre} + ${#argf}))   # the typed text the pick replaces
    if [ "$kind" = run ]; then
        text=$(_ac_wait "$list" "$name" "$argf" "${line:0:$((${#line} - gone))}" "$line") || return 0
    elif [ -n "$text" ]; then
        text=${text//"%0A"/$'\n'}; text=${text//"%09"/$'\t'}; text=${text//"%25"/%}
    else
        text=$name
    fi
    READLINE_LINE=${READLINE_LINE:0:$((READLINE_POINT - gone))}$text${READLINE_LINE:READLINE_POINT}
    READLINE_POINT=$((READLINE_POINT - gone + ${#text}))
}
bind -x '"\e/": _ac_readline'

# Inside tmux, add this shell's PID to the pane's @ac-bash, which ac-popup
# reads; keep the last few, for shells started inside this one.
if [ -n "${TMUX-}" ] && [ -n "${TMUX_PANE-}" ]; then
    _ac_shells=$(tmux show-option -pqv -t "$TMUX_PANE" @ac-bash 2> /dev/null)
    _ac_shells=$(printf '%s\n' $_ac_shells $$ | tail -8 | paste -sd' ' -)
    tmux set-option -p -t "$TMUX_PANE" @ac-bash "$_ac_shells" 2> /dev/null
    unset _ac_shells
fi
