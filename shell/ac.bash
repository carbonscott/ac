# ac for bash. Source it from ~/.bashrc:
#   source /path/to/ac/shell/ac.bash
# Alt-/ completes the word before the cursor; several matches open fzf in
# place of the prompt. An entry with several lines of text goes into the line
# whole; bash runs nothing until you press Enter. An entry that is a program
# is run here, in this shell's folder and with its variables, and what it
# prints goes into the line; if it fails, its message is printed instead.
# Inside tmux, the popup hands this shell the key while it waits at its
# prompt (it stores its PID in the pane option @ac-bash); in any other
# program in the pane, tmux's popup answers as before.
# To keep tmux's popup in bash too, source this only outside tmux:
#   [ -z "$TMUX" ] && source /path/to/ac/shell/ac.bash
# Needs bash 4 or later (READLINE_LINE); on older bash it does nothing.
[ "${BASH_VERSINFO[0]:-0}" -ge 4 ] || return 0 2> /dev/null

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
        err=$(mktemp "${TMPDIR:-/tmp}/ac.XXXXXX") || return 0
        if ! text=$(AC_LINE=${line:0:$((${#line} - gone))} AC_APP=bash ac run "$list" "$name" ${argf:+"${argf#:}"} 2> "$err"); then
            printf '%s\n' "$(tail -1 "$err")" >&2
            rm -f "$err"
            return 0
        fi
        rm -f "$err"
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
