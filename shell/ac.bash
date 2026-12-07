# ac for bash. Source it from ~/.bashrc:
#   source /path/to/ac/shell/ac.bash
# Alt-/ completes the word before the cursor; several matches open fzf in
# place of the prompt. An entry with several lines of text goes into the line
# whole; bash runs nothing until you press Enter. An entry that is a program
# is run here, in this shell's folder and with its variables, and what it
# prints goes into the line; if it fails, its message is printed instead.
# While it runs, Ctrl-C or Esc stop it (the line stays), and after 1 s a note
# counts its seconds. A menu (an executable .menu entry) prints choices, which
# fzf offers; the one picked goes into the line. A slow menu gets the same note.
# Inside tmux, the popup hands this shell the key while it waits at its
# prompt (it stores its PID in the pane option @ac-bash); in any other
# program in the pane, tmux's popup answers as before.
# To keep tmux's popup in bash too, source this only outside tmux:
#   [ -z "$TMUX" ] && source /path/to/ac/shell/ac.bash
# Needs bash 4 or later (READLINE_LINE); on older bash it does nothing.
[ "${BASH_VERSINFO[0]:-0}" -ge 4 ] || return 0 2> /dev/null

# Run a command of ac's: a program, or a lookup that may run a menu. Print
# its output, or say why not on stderr (if it says) and fail with its exit
# code. The terminal's signal keys are off while it runs, so Ctrl-C reaches
# this loop and not bash, which would drop the line; keys are read with dd,
# as bash's own read -n turns them back on. bash clears its line while a
# bind -x command runs, so after 1 s the note repeats the line, then counts.
# With no NAME, the note names the menu the lookup runs.
_ac_wait() { # name line-up-to-the-cursor command...
    local name=$1 d tty=/dev/tty old k t0 el i=0 shown='' runner of='' note w=$((${COLUMNS:-80} - 1)) text rc err
    local -a sp=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
    set -- "$2" "${@:3}"
    d=$(mktemp -d "${TMPDIR:-/tmp}/ac.XXXXXX") || return 1
    (
        trap 'kill -TERM "$c" 2> /dev/null' TERM
        AC_APP=bash AC_STATUS=$d/name "${@:2}" > "$d/out" 2> "$d/err" &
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
        [ -n "$name" ] || name=$(cat "$d/name" 2> /dev/null)
        if [ "$k" = $'\003' ] || { [ "$k" = $'\033' ] && [ -z "$(dd bs=2 count=1 2> /dev/null < "$tty")" ]; }; then
            kill -TERM "$runner" 2> /dev/null; wait "$runner" 2> /dev/null
            stty "$old" < "$tty" 2> /dev/null
            printf '\r\033[K' > "$tty"
            printf 'ac: stopped %s; nothing typed\n' "${name:-the menu}" >&2
            rm -rf "$d"; return 1
        fi
        i=$((i + 1))
        if [ -n "$t0" ]; then el=$(((${EPOCHREALTIME/[.,]/} - t0) / 1000000)); else el=$((i / 10)); fi
        if [ "$el" -ge 1 ]; then
            note="  ${sp[i % 10]} ${name:-a menu} · $el s$of · Ctrl-C stops it"
            text=$1
            [ $((${#text} + ${#note})) -le "$w" ] || text="…${text:$((${#text} + ${#note} + 1 - w))}"
            printf '\r%s\033[33m%s\033[0m\033[K' "$text" "${note:0:$w}" > "$tty"
            shown=1
        fi
    done
    stty "$old" < "$tty" 2> /dev/null
    [ -n "$shown" ] && printf '\r\033[K' > "$tty"
    wait "$runner" 2> /dev/null
    rc=$(cat "$d/rc")
    if [ "$rc" != 0 ]; then
        err=$(tail -1 "$d/err")
        [ -n "$err" ] && printf '%s\n' "$err" >&2
        rm -rf "$d"; return "$rc"
    fi
    cat "$d/out"
    rm -rf "$d"
}

# The fields of the first line of $out: PRE NAME DISPLAY [TRIGGER LIST TEXT [KIND ARG]]
_ac_fields() {
    local first=${out%%$'\n'*}
    pre=$(printf '%s\n' "$first" | cut -f1)
    trig=$(printf '%s\n' "$first" | cut -f4)
    list=$(printf '%s\n' "$first" | cut -f5)
    argf=$(printf '%s\n' "$first" | cut -f8)     # ":ARG" after a program's name, or empty
    n=$(printf '%s\n' "$out" | wc -l)
}

# Set pick to one line of $out, less its PRE: one match of one line, or a
# program, at once; else from fzf. Fails if Esc closed it.
_ac_choose() {
    local before
    pick=''
    if [ "$n" -eq 1 ]; then
        pick=$(printf '%s\n' "$out" | cut -f2-)
        if [ "$(printf '%s\n' "$pick" | cut -f6)" != run ]; then    # a program runs at once
            case $(printf '%s\n' "$pick" | cut -f5) in *%0A*) pick='' ;; esac   # several lines: show them first
        fi
        [ -n "$pick" ] && return 0
    fi
    # bash clears the line before running a bind -x command, and fzf draws
    # on that row, so fzf's prompt shows the text before the word instead.
    before=$start$trig
    [ ${#before} -le 40 ] || before="…${before:$((${#before} - 39))}"
    local -a preview=()
    if printf '%s\n' "$out" | cut -f6 | grep -q .; then
        preview=(--height=16 "--preview=case {6} in run) printf '\\033[33m▶ runs when picked, in %s\\033[0m\\n\\n' \"\$AC_DIR\" ;; menu) printf '\\033[36m≡ a menu: picked, it runs in %s and offers what it prints\\033[0m\\n\\n' \"\$AC_DIR\" ;; esac; $(printf '%q' "$(command -v ac)") show $list {1}" --preview-window=right,60%,wrap)
    fi
    pick=$(printf '%s\n' "$out" | cut -f2- |
        AC_DIR=${PWD/#$HOME/\~} SHELL=/bin/sh fzf --ansi --height=12 --reverse --no-info --tiebreak=index -d '\t' --with-nth 2 \
            --prompt="${before:-> }" --query="$pre" "${preview[@]}")
    [ -n "$pick" ]
}

_ac_readline() {
    local line=${READLINE_LINE:0:READLINE_POINT} out pre trig list argf n pick name text kind gone start
    out=$(_ac_wait '' "$line" ac complete --menu "$line") && [ -n "$out" ] || return 0
    _ac_fields
    gone=$((${#trig} + ${#pre} + ${#argf}))   # the typed text the pick replaces
    start=${line:0:$((${#line} - gone))}      # the line before it
    _ac_choose || return 0
    # The pick's line: NAME DISPLAY [TRIGGER LIST TEXT [KIND ARG]]
    name=$(printf '%s\n' "$pick" | cut -f1)
    text=$(printf '%s\n' "$pick" | cut -f5)
    kind=$(printf '%s\n' "$pick" | cut -f6)
    if [ "$kind" = menu ]; then
        # A menu picked from a list: ask again as if its name had been typed
        # in full, and offer its choices. What was typed goes.
        out=$(_ac_wait "$name" "$line" ac complete --menu "$start$trig$name") && [ -n "$out" ] || return 0
        _ac_fields
        _ac_choose || return 0
        name=$(printf '%s\n' "$pick" | cut -f1)
        text=$(printf '%s\n' "$pick" | cut -f5)
        kind=$(printf '%s\n' "$pick" | cut -f6)
    fi
    if [ "$kind" = run ]; then
        text=$(_ac_wait "$name" "$line" env AC_LINE="$start" ac run "$list" "$name" ${argf:+"${argf#:}"}) || return 0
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
