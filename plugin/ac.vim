" ac: complete the word before the cursor from your own word lists.
" https://github.com/carbonscott/ac
"
" Alt-/ in Insert mode opens Vim's menu with ac's matches. In Normal mode it
" appends after the cursor and does the same. Options, set before this loads:
"   g:ac_command      the ac program (default: bin/ac next to this plugin)
"   g:ac_key          the key (default '<M-/>'; keep it the same as tmux's @ac-key)
"   g:ac_no_mappings  set to 1 to map the key yourself to ac#complete()
"   g:ac_run_timeout  seconds a program entry may run (default 0: no limit)
if exists('g:loaded_ac')
  finish
endif
let g:loaded_ac = 1

if !exists('g:ac_command')
  let g:ac_command = expand('<sfile>:p:h:h') . '/bin/ac'
  if !executable(g:ac_command)
    let g:ac_command = 'ac'
  endif
endif
let s:key = get(g:, 'ac_key', '<M-/>')

" Terminal Vim receives Alt-/ as Esc then /. Teach it the key (Neovim knows).
if !has('nvim') && !has('gui_running') && s:key ==# '<M-/>'
  execute "set <M-/>=\e/"
  if !&ttimeout
    set ttimeout ttimeoutlen=50
  endif
endif

if !get(g:, 'ac_no_mappings', 0)
  execute 'inoremap <silent> ' . s:key . ' <C-r>=ac#complete()<CR>'
  execute 'nnoremap <silent> ' . s:key . ' a<C-r>=ac#complete()<CR>'
endif
