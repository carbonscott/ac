#!/usr/bin/env bash
# Install ac. Safe to rerun: anything already in place is reported and left alone.
#
#   ./install.sh [--example] [--no-tmux] [--no-vim]
#
#   --example    start a new store with the example lists (themes, bg, text-snippets)
#   --no-tmux    do not add the run-shell line to tmux.conf
#   --no-vim     do not link the Vim/Neovim plugin
#
#   AC_BIN_DIR=~/.local/bin      where to link ac and ac-popup
#   AC_TMUX_CONF=~/.tmux.conf    which tmux config to edit
#   AC_HOME=~/.config/ac         where the word lists live

root=$(cd "$(dirname "$0")" && pwd)
BIN_DIR=${AC_BIN_DIR:-$HOME/.local/bin}
TMUX_CONF=${AC_TMUX_CONF:-$HOME/.tmux.conf}
example='' do_tmux=1 do_vim=1
for arg; do
    case $arg in
        --example) example=--example ;;
        --no-tmux) do_tmux=0 ;;
        --no-vim) do_vim=0 ;;
        -h | --help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "install.sh: unknown option $arg (see --help)" >&2; exit 2 ;;
    esac
done

problems=0
# Paths under the home folder are shown as ~/...
short() { local s=$1 t='~'; [ "${#HOME}" -gt 1 ] && s=${s//"$HOME"\//$t/}; printf '%s' "$s"; }
say()  { printf '  %s\n' "$(short "$1")"; }
warn() { printf '  ! %s\n' "$(short "$1")" >&2; problems=$((problems + 1)); }
at_least() { awk -v a="$1" -v b="$2" 'BEGIN { split(a, x, "."); split(b, y, "."); exit !(x[1] > y[1] || (x[1] == y[1] && x[2] + 0 >= y[2] + 0)) }'; }
link() { # target link-path label
    if [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ]; then
        say "$3: already linked ($2)"
    elif [ -e "$2" ] || [ -L "$2" ]; then
        warn "$3: $2 exists and is not ac's; left alone"
    else
        mkdir -p "$(dirname "$2")" && ln -s "$1" "$2" && say "$3: linked $2"
    fi
}

echo "ac installer"

echo
echo "needs"
if command -v tmux > /dev/null; then
    v=$(tmux -V | sed 's/[^0-9.]//g')
    if at_least "$v" 3.2; then say "tmux $v"; else warn "tmux $v is older than 3.2, which the popup needs"; fi
else
    warn "tmux not found: Alt-/ outside Vim needs it (or use shell/ac.bash in bash)"
fi
if command -v fzf > /dev/null; then
    say "fzf $(fzf --version | cut -d' ' -f1)"
else
    warn "fzf not found: needed to pick between several matches"
fi

echo
echo "commands"
for c in ac ac-popup; do link "$root/bin/$c" "$BIN_DIR/$c" "$c"; done
case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) warn "$BIN_DIR is not on PATH; add it to run ac from the shell" ;;
esac

echo
echo "word lists"
store=$("$root/bin/ac" path)
if [ -f "$store/rules" ]; then
    say "store already at $store"
else
    "$root/bin/ac" init $example | while IFS= read -r line; do say "$line"; done
fi

echo
echo "tmux"
if [ $do_tmux -eq 0 ]; then
    say "skipped (--no-tmux)"
elif [ -f "$TMUX_CONF" ] && grep -qF "$root/ac.tmux" "$TMUX_CONF"; then
    say "already in $TMUX_CONF"
else
    printf "\n# ac: Alt-/ completes the word before the cursor (github.com/carbonscott/ac)\nrun-shell '%s/ac.tmux'\n" "$root" >> "$TMUX_CONF" &&
        say "added a run-shell line for $root/ac.tmux to $TMUX_CONF"
    say "running servers need: tmux source-file $TMUX_CONF"
fi

echo
echo "Vim and Neovim"
if [ $do_vim -eq 0 ]; then
    say "skipped (--no-vim)"
else
    found=0
    if command -v nvim > /dev/null; then
        link "$root" "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/ac/start/ac" "Neovim plugin"
        found=1
    fi
    if command -v vim > /dev/null && vim --version 2> /dev/null | head -1 | grep -q '^VIM - Vi IMproved'; then
        link "$root" "$HOME/.vim/pack/ac/start/ac" "Vim plugin"
        found=1
    fi
    [ $found -eq 1 ] || say "no vim or nvim found"
fi

echo
echo "bash outside tmux (optional)"
case $root in
    *[[:space:]\'\"]*) say "add to ~/.bashrc:  source '$root/shell/ac.bash'" ;;
    *) say "add to ~/.bashrc:  source $root/shell/ac.bash" ;;
esac

echo
if [ $problems -eq 0 ]; then
    echo "Done. In tmux or Vim, type TERM_THEME= or ;; and press Alt-/ (with the example lists)."
else
    echo "Finished with $problems problem(s) noted above."
fi
