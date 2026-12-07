#!/usr/bin/env bash
# install.sh against a throwaway HOME: what it links and writes, and that a
# second run changes nothing.
. "$(dirname "$0")/lib.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T/home XDG_DATA_HOME= XDG_CONFIG_HOME= AC_HOME=
unset XDG_DATA_HOME XDG_CONFIG_HOME AC_HOME
mkdir -p "$HOME"
printf 'set -g prefix C-q\n' > "$HOME/.tmux.conf"
export PATH="$HOME/.local/bin:$PATH"

out=$("$ROOT/install.sh" --example 2>&1); check_rc "first run succeeds" 0 $?
check "ac is linked" "$ROOT/bin/ac" "$(readlink "$HOME/.local/bin/ac")"
check "ac-popup is linked" "$ROOT/bin/ac-popup" "$(readlink "$HOME/.local/bin/ac-popup")"
check "the example store is created" 44 "$("$HOME/.local/bin/ac" complete 'TERM_THEME=' | wc -l | tr -d ' ')"
check "...with the text-snippets folder list" "bash-script date-stamp lists lorem now ssh" "$("$HOME/.local/bin/ac" complete ';;' | cut -f2 | paste -sd' ' -)"
check "tmux.conf keeps what it had" "set -g prefix C-q" "$(head -1 "$HOME/.tmux.conf")"
check "tmux.conf gets one run-shell line" "run-shell '$ROOT/ac.tmux'" "$(grep run-shell "$HOME/.tmux.conf")"
if command -v nvim > /dev/null; then
    check "the Neovim plugin is linked" "$ROOT" "$(readlink "$HOME/.local/share/nvim/site/pack/ac/start/ac")"
else
    skipped "the Neovim plugin is linked" "no nvim"
fi
if command -v vim > /dev/null && vim --version | head -1 | grep -q '^VIM - Vi IMproved'; then
    check "the Vim plugin is linked" "$ROOT" "$(readlink "$HOME/.vim/pack/ac/start/ac")"
else
    [ ! -e "$HOME/.vim/pack" ] && ok "no Vim pack link when vim is not real Vim" || not_ok "no Vim pack link when vim is not real Vim"
fi

out=$("$ROOT/install.sh" --example 2>&1); check_rc "second run succeeds" 0 $?
check "...adds no second run-shell line" 1 "$(grep -c run-shell "$HOME/.tmux.conf")"
has "...reports the links as already there" "ac: already linked" "$out"
has "...leaves the store alone" "store already at" "$out"

rm "$HOME/.local/bin/ac-popup"; echo 'not ours' > "$HOME/.local/bin/ac-popup"
out=$("$ROOT/install.sh" 2>&1)
has "a file in the way is reported" "exists and is not ac's; left alone" "$out"
check "...and left alone" "not ours" "$(cat "$HOME/.local/bin/ac-popup")"

T2=$T/other; mkdir -p "$T2"
out=$(HOME=$T2 AC_TMUX_CONF=$T2/tmux.conf AC_BIN_DIR=$T2/bin "$ROOT/install.sh" --no-tmux --no-vim 2>&1)
[ ! -e "$T2/tmux.conf" ] && ok "--no-tmux leaves tmux.conf alone" || not_ok "--no-tmux leaves tmux.conf alone"
[ ! -e "$T2/.local/share/nvim" ] && ok "--no-vim links no plugin" || not_ok "--no-vim links no plugin"
check "AC_BIN_DIR is honoured" "$ROOT/bin/ac" "$(readlink "$T2/bin/ac")"
check "a plain init has rules but no lists" "0" "$(ls "$T2/.config/ac/lists" | wc -l | tr -d ' ')"
has "the linked ac finds the examples through the symlink" "created" "$(AC_HOME=$T/viasymlink "$HOME/.local/bin/ac" init --example)"

finish
