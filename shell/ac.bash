# ac for bash outside tmux. Source it from ~/.bashrc:
#   source /path/to/ac/shell/ac.bash
# Alt-/ completes the word before the cursor; several matches open fzf in
# place of the prompt. Inside tmux, tmux's own Alt-/ binding answers first instead.
# Needs bash 4 or later (READLINE_LINE); on older bash it does nothing.
[ "${BASH_VERSINFO[0]:-0}" -ge 4 ] || return 0 2> /dev/null

_ac_readline() {
    local line=${READLINE_LINE:0:READLINE_POINT} out pre word n before
    out=$(ac complete --menu "$line") && [ -n "$out" ] || return 0
    pre=${out%%$'\t'*}
    n=$(printf '%s\n' "$out" | wc -l)
    if [ "$n" -eq 1 ]; then
        word=$(printf '%s\n' "$out" | cut -f2)
    else
        # bash clears the line before running a bind -x command, and fzf draws
        # on that row, so fzf's prompt shows the text before the word instead.
        before=${line:0:$((${#line} - ${#pre}))}
        [ ${#before} -le 40 ] || before="…${before:$((${#before} - 39))}"
        word=$(printf '%s\n' "$out" | cut -f2- |
            fzf --ansi --height=12 --reverse --no-info -d '\t' --with-nth 2 \
                --prompt="${before:-> }" --query="$pre" | cut -f1)
    fi
    [ -n "$word" ] || return 0
    READLINE_LINE=${READLINE_LINE:0:READLINE_POINT}${word:${#pre}}${READLINE_LINE:READLINE_POINT}
    READLINE_POINT=$((READLINE_POINT + ${#word} - ${#pre}))
}
bind -x '"\e/": _ac_readline'
