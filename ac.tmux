#!/usr/bin/env bash
# Bind ac's key in tmux. In tmux.conf:   run-shell /path/to/ac/ac.tmux
# Change the key first if you like:      set -g @ac-key 'M-/'
# Vim and Neovim get the key themselves, so their plugin opens Vim's own menu.
# Every other program gets ac-popup.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
key=$(tmux show-option -gqv @ac-key)
key=${key:-M-/}
tmux bind-key -n "$key" if-shell -F '#{m:*vim*,#{pane_current_command}}' \
    "send-keys $key" \
    "run-shell -b \"'$root/bin/ac-popup' '#{pane_id}' '#{client_name}'\""
