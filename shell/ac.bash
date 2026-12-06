# ac for bash outside tmux. Source it from ~/.bashrc:
#   source /path/to/ac/shell/ac.bash
# Alt-/ completes the word before the cursor; several matches open fzf in
# place of the prompt. Inside tmux, tmux's own Alt-/ binding answers first instead.
# An entry with several lines of text goes into the line whole; bash runs
# nothing until you press Enter.
# Needs bash 4 or later (READLINE_LINE); on older bash it does nothing.
[ "${BASH_VERSINFO[0]:-0}" -ge 4 ] || return 0 2> /dev/null

_ac_readline() {
    local line=${READLINE_LINE:0:READLINE_POINT} out first pre trig list n before pick text gone
    out=$(ac complete --menu "$line") && [ -n "$out" ] || return 0
    # Each line: PRE NAME DISPLAY [TRIGGER LIST TEXT]
    first=${out%%$'\n'*}
    pre=$(printf '%s\n' "$first" | cut -f1)
    trig=$(printf '%s\n' "$first" | cut -f4)
    list=$(printf '%s\n' "$first" | cut -f5)
    n=$(printf '%s\n' "$out" | wc -l)
    pick=''
    if [ "$n" -eq 1 ]; then
        pick=$(printf '%s\n' "$out" | cut -f2-)
        case $(printf '%s\n' "$pick" | cut -f5) in *%0A*) pick='' ;; esac   # several lines: show them first
    fi
    if [ -z "$pick" ]; then
        # bash clears the line before running a bind -x command, and fzf draws
        # on that row, so fzf's prompt shows the text before the word instead.
        before=${line:0:$((${#line} - ${#trig} - ${#pre}))}$trig
        [ ${#before} -le 40 ] || before="…${before:$((${#before} - 39))}"
        local -a preview=()
        if printf '%s\n' "$out" | cut -f6 | grep -q .; then
            preview=(--height=16 "--preview=$(printf '%q' "$(command -v ac)") show $list {1}" --preview-window=right,60%,wrap)
        fi
        pick=$(printf '%s\n' "$out" | cut -f2- |
            SHELL=/bin/sh fzf --ansi --height=12 --reverse --no-info -d '\t' --with-nth 2 \
                --prompt="${before:-> }" --query="$pre" "${preview[@]}")
    fi
    [ -n "$pick" ] || return 0
    # The pick's line: NAME DISPLAY [TRIGGER LIST TEXT]
    text=$(printf '%s\n' "$pick" | cut -f5)
    if [ -n "$text" ]; then
        text=${text//"%0A"/$'\n'}; text=${text//"%09"/$'\t'}; text=${text//"%25"/%}
    else
        text=$(printf '%s\n' "$pick" | cut -f1)
    fi
    gone=$((${#trig} + ${#pre}))          # the typed text the pick replaces
    READLINE_LINE=${READLINE_LINE:0:$((READLINE_POINT - gone))}$text${READLINE_LINE:READLINE_POINT}
    READLINE_POINT=$((READLINE_POINT - gone + ${#text}))
}
bind -x '"\e/": _ac_readline'
