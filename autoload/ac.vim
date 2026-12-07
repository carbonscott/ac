" ac#complete(): ask ac about the text before the cursor and open Vim's
" completion menu with the matches. Use it from an Insert-mode mapping:
"   inoremap <silent> <M-/> <C-r>=ac#complete()<CR>
" An entry with text of its own (from a folder list) shows that text beside
" the menu where Vim can (Vim 8.2 and Neovim 0.10 or later). Accepting it with
" Enter or CTRL-Y puts in the whole text, every line of it, in place of what
" was typed, the trigger included.
" An entry that is a program (its file is executable) is run when picked, by
" ac run, in Vim's current folder, and what it prints is put in; the menu
" marks it "run". With one match it runs at once, with no menu. While it
" runs, the message line counts its seconds after the first, and Ctrl-C stops
" it. If it fails or is stopped, Vim shows why and what was typed stays.
" g:ac_run_timeout sets a limit in seconds; by default there is none.
" A menu (an executable .menu entry) prints choices: ac runs it when it is
" named in full, is the only match, or a rule names it, and the menu offers
" its choices; the one picked is put in, in place of what was typed. One
" choice goes in at once. A menu in a list is marked "menu", and picking it
" opens its choices. A slow menu gets the same count on the message line.
let s:picks = []
let s:cot = ''
let s:code = {'0A': "\n", '09': "\t", '25': '%'}

function! ac#complete() abort
  let l:before = strpart(getline('.'), 0, col('.') - 1)
  let l:status = tempname()
  let l:cmd = ['env', 'AC_APP=' . (has('nvim') ? 'nvim' : 'vim'), 'AC_STATUS=' . l:status,
        \ 'AC_RUN_TIMEOUT=' . get(g:, 'ac_run_timeout', 0), g:ac_command, 'complete', '--', l:before]
  let [l:rc, l:text, l:err] = s:run_wait(l:cmd, '', l:status)
  call delete(l:status)
  if l:rc
    " 1: no rule covers the text. Else a menu failed, or Ctrl-C stopped it.
    if l:rc != 1
      let s:msg = l:rc == -1 ? 'ac: stopped ' . (s:running ==# '' ? 'the menu' : s:running) . '; nothing typed'
            \ : empty(l:err) ? 'ac: no choices' : l:err[-1]
      call timer_start(50, {-> s:say()})
    endif
    return ''
  endif
  let l:out = split(l:text, "\n")
  if empty(l:out)
    return ''
  endif
  " Each line: PRE NAME COLOUR NOTE [TRIGGER LIST TEXT [KIND ARG]]
  let l:f = split(l:out[0], "\t", 1)
  let l:typed = get(l:f, 4, '') . l:f[0] . get(l:f, 8, '')   " trigger, name so far, :ARG
  if len(l:out) == 1 && get(l:f, 7, '') ==# 'run'
    call s:run_put(l:f[5], l:f[1], get(l:f, 8, ''), l:typed)
    return ''
  endif
  if len(l:out) == 1 && get(l:f, 4, '') !=# '' && get(l:f, 6, '') ==# '' && get(l:f, 7, '') ==# ''
    call s:put(l:typed, l:f[1])                 " one word or choice after a trigger: at once
    return ''
  endif
  let s:picks = []
  let l:items = map(l:out, 's:item(v:val)')
  if !empty(s:picks)
    " Open the menu even for one match, with the first selected but not yet
    " put in; s:done() puts the text in and the user's setting back.
    let s:cot = &completeopt
    let &completeopt = 'menu,menuone,noinsert' . (s:popup() ? ',popup' : '')
    augroup ac_done
      autocmd!
      autocmd CompleteDone * call s:done()
    augroup END
  endif
  call complete(col('.') - len(l:typed), l:items)
  return ''
endfunction

function! s:popup() abort
  return has('nvim') ? has('nvim-0.10') : exists('+completepopup')
endfunction

function! s:item(line) abort
  let l:f = split(a:line, "\t", 1)
  let l:trig = get(l:f, 4, '')
  let l:code = get(l:f, 6, '')
  let l:run = get(l:f, 7, '') ==# 'run'
  if l:trig ==# '' && l:code ==# ''
    return {'word': l:f[1], 'menu': get(l:f, 3, ''), 'dup': 1}
  endif
  " The menu matches what is typed from the trigger on, so the word holds
  " the trigger (and a program's :ARG) too; s:done() swaps it for the text.
  let l:text = l:code ==# '' ? l:f[1]
        \ : substitute(l:code, '%\(0A\|09\|25\)', '\=s:code[submatch(1)]', 'g')
  let l:menu = get(l:f, 7, '') ==# 'menu'
  call add(s:picks, l:run ? {'run': [l:f[5], l:f[1], get(l:f, 8, '')]} : l:menu ? {'menu': 1} : {'text': l:text})
  " A long first line would push the text's popup off the screen: cut it.
  let l:note = get(l:f, 3, '')
  if l:code !=# '' && strchars(l:note) > 32
    let l:note = strcharpart(l:note, 0, 31) . '…'
  endif
  let l:item = {'word': l:trig . l:f[1] . get(l:f, 8, ''), 'abbr': l:f[1], 'menu': l:note,
        \ 'dup': 1, 'user_data': 'ac:' . (len(s:picks) - 1)}
  if l:run
    let l:item.kind = 'run'
    let l:item.info = '▶ runs when picked, in ' . fnamemodify(getcwd(), ':~') . "\n\n" . l:text
  elseif l:menu
    let l:item.kind = 'menu'
    let l:item.info = '≡ a menu: picked, it runs in ' . fnamemodify(getcwd(), ':~')
          \ . " and offers what it prints\n\n" . l:text
  elseif l:code !=# ''
    let l:item.info = l:text
  endif
  return l:item
endfunction

function! s:done() abort
  " Run once. Vim before 8.1.1113 has no autocmd ++once.
  autocmd! ac_done
  let &completeopt = s:cot
  let l:ud = get(v:completed_item, 'user_data', '')
  if type(l:ud) != type('') || l:ud !~# '^ac:\d\+$'
    return
  endif
  let l:pick = get(s:picks, str2nr(l:ud[3:]), {})
  if has_key(l:pick, 'menu')
    " Vim has put in the menu's trigger and name, as if typed in full: ask
    " again, which opens its choices.
    call feedkeys("\<C-r>=ac#complete()\<CR>", 'n')
  elseif has_key(l:pick, 'run')
    call s:run_put(l:pick.run[0], l:pick.run[1], l:pick.run[2], v:completed_item.word)
  else
    call s:put(v:completed_item.word, get(l:pick, 'text', ''))
  endif
endfunction

" Run a program with ac run and put in what it printed, in place of the
" typed word. ARGF is ":ARG" or empty. While it runs, a note on the message
" line counts its seconds after the first; Ctrl-C stops it.
function! s:run_put(list, name, argf, word) abort
  let l:line = getline('.')
  let l:c = col('.') - 1
  if l:c < len(a:word) || strpart(l:line, l:c - len(a:word), len(a:word)) !=# a:word
    return
  endif
  let l:cmd = ['env', 'AC_APP=' . (has('nvim') ? 'nvim' : 'vim'),
        \ 'AC_LINE=' . strpart(l:line, 0, l:c - len(a:word)),
        \ 'AC_RUN_TIMEOUT=' . get(g:, 'ac_run_timeout', 0),
        \ g:ac_command, 'run', a:list, a:name] + (a:argf ==# '' ? [] : [a:argf[1:]])
  let [l:rc, l:out, l:err] = s:run_wait(l:cmd, a:name)
  if l:rc
    let s:msg = l:rc == -1 ? 'ac: stopped ' . a:name . '; nothing typed'
          \ : empty(l:err) ? 'ac: ' . a:name . ' failed' : l:err[-1]
    call timer_start(50, {-> s:say()})
    return
  endif
  call s:put(a:word, substitute(l:out, '\n\+$', '', ''))
endfunction

" Run CMD and wait for it, showing the note after 1 s. Returns [exit code,
" stdout, stderr lines]; the code is -1 if Ctrl-C stopped it. Without jobs
" (a Vim built with no +job), system() waits, with no note. With no NAME,
" the note names what STATUS holds: the menu ac complete runs.
function! s:run_wait(cmd, name, ...) abort
  let l:out = tempname()
  let l:err = tempname()
  let s:running = a:name
  let l:sh = ['sh', '-c', 'o=$1 e=$2; shift 2; exec "$@" > "$o" 2> "$e"', 'sh', l:out, l:err] + a:cmd
  if !has('nvim') && !has('job')
    call system(join(map(copy(l:sh), 'shellescape(v:val)')))
    return s:run_result(v:shell_error, l:out, l:err)
  endif
  let l:job = has('nvim') ? jobstart(l:sh) : job_start(l:sh, {'in_io': 'null', 'out_io': 'null', 'err_io': 'null'})
  let l:t0 = reltime()
  let l:smd = &showmode
  let l:lim = get(g:, 'ac_run_timeout', 0)
  let l:rc = -1
  let l:shown = 0
  try
    while 1
      let l:el = reltimefloat(reltime(l:t0))
      if has('nvim')
        let l:r = jobwait([l:job], 100)[0]
        if l:r == -2                             " Ctrl-C: read it, or Insert mode would end
          while getchar(0) isnot 0 | endwhile
          break
        endif
        if l:r != -1 | let l:rc = l:r | break | endif
      else
        if job_status(l:job) !=# 'run' | let l:rc = job_info(l:job).exitval | break | endif
        if l:el < 1 | sleep 10m | else | sleep 100m | endif   " most runs end in ms
      endif
      let l:el = reltimefloat(reltime(l:t0))
      if l:el >= 1
        if s:running ==# ''
          let l:st = a:0 && filereadable(a:1) ? readfile(a:1, '', 1) : []
          let s:running = empty(l:st) ? 'a menu' : l:st[0]
        endif
        set noshowmode                           " or -- INSERT -- is drawn over the note
        let l:shown = 1
        redraw
        echo printf('ac: %s · %d s%s · Ctrl-C stops it', s:running, float2nr(l:el), l:lim ? ' of ' . l:lim : '')
      endif
    endwhile
  catch /^Vim:Interrupt$/
    let l:rc = -1
  finally
    let &showmode = l:smd
  endtry
  if l:rc == -1                                  " stop it, and its children with it
    if has('nvim')
      call jobstop(l:job)
      call jobwait([l:job], 3000)
    else
      call job_stop(l:job, 'term')
      let l:n = 0
      while job_status(l:job) ==# 'run' && l:n < 30 | sleep 100m | let l:n += 1 | endwhile
    endif
  endif
  if l:shown
    redraw
    echo ''
  endif
  return s:run_result(l:rc, l:out, l:err)
endfunction

function! s:run_result(rc, out, err) abort
  let l:o = filereadable(a:out) ? join(readfile(a:out, 'b'), "\n") : ''
  let l:e = filereadable(a:err) ? filter(readfile(a:err), 'v:val !=# ""') : []
  call delete(a:out)
  call delete(a:err)
  return [a:rc, l:o, l:e]
endfunction

" Show s:msg. Called from a timer, once Insert mode has redrawn; 'showmode' is
" off until the next key, or "-- INSERT --" would be drawn over it.
function! s:say() abort
  if !exists('s:smd')
    let s:smd = &showmode
  endif
  set noshowmode
  redraw
  echohl ErrorMsg
  echomsg s:msg
  echohl None
  " Neovim can fire a late TextChangedI for the keys typed before: wait for
  " a change made after the message.
  let s:tick = b:changedtick
  augroup ac_msg
    autocmd!
    autocmd TextChangedI * if b:changedtick != s:tick | call s:unsay() | endif
    autocmd InsertLeave * call s:unsay()
  augroup END
endfunction

function! s:unsay() abort
  if exists('s:smd')
    let &showmode = s:smd
    unlet s:smd
  endif
  autocmd! ac_msg
endfunction

" Put TEXT, every line of it, in place of WORD just before the cursor, and
" leave the cursor after it.
function! s:put(word, text) abort
  let l:line = getline('.')
  let l:c = col('.') - 1
  if l:c < len(a:word) || strpart(l:line, l:c - len(a:word), len(a:word)) !=# a:word
    return
  endif
  let l:head = strpart(l:line, 0, l:c - len(a:word))
  let l:lines = split(a:text, "\n", 1)
  let l:end = len(l:lines) == 1 ? l:head . l:lines[0] : l:lines[-1]
  let l:lines[0] = l:head . l:lines[0]
  let l:lines[-1] .= strpart(l:line, l:c)
  call setline('.', l:lines[0])
  if len(l:lines) > 1
    call append('.', l:lines[1:])
  endif
  call cursor(line('.') + len(l:lines) - 1, len(l:end) + 1)
endfunction
