" ac#complete(): ask ac about the text before the cursor and open Vim's
" completion menu with the matches. Use it from an Insert-mode mapping:
"   inoremap <silent> <M-/> <C-r>=ac#complete()<CR>
" An entry with text of its own (from a folder list) shows that text beside
" the menu where Vim can (Vim 8.2 and Neovim 0.10 or later). Accepting it with
" Enter or CTRL-Y puts in the whole text, every line of it, in place of what
" was typed, the trigger included.
let s:texts = []
let s:cot = ''
let s:code = {'0A': "\n", '09': "\t", '25': '%'}

function! ac#complete() abort
  let l:before = strpart(getline('.'), 0, col('.') - 1)
  let l:cmd = [g:ac_command, 'complete', '--', l:before]
  let l:out = has('nvim') ? systemlist(l:cmd)
        \ : systemlist(join(map(copy(l:cmd), 'shellescape(v:val)')))
  if v:shell_error || empty(l:out)
    return ''
  endif
  " Each line: PRE NAME COLOUR NOTE [TRIGGER LIST TEXT]
  let l:f = split(l:out[0], "\t", 1)
  let l:pre = l:f[0]
  let l:trig = get(l:f, 4, '')
  let s:texts = []
  let l:items = map(l:out, 's:item(v:val)')
  if !empty(s:texts)
    " Open the menu even for one match, with the first selected but not yet
    " put in; s:done() puts the text in and the user's setting back.
    let s:cot = &completeopt
    let &completeopt = 'menu,menuone,noinsert' . (s:popup() ? ',popup' : '')
    augroup ac_done
      autocmd!
      autocmd CompleteDone * ++once call s:done()
    augroup END
  endif
  call complete(col('.') - len(l:trig) - len(l:pre), l:items)
  return ''
endfunction

function! s:popup() abort
  return has('nvim') ? has('nvim-0.10') : exists('+completepopup')
endfunction

function! s:item(line) abort
  let l:f = split(a:line, "\t", 1)
  let l:trig = get(l:f, 4, '')
  let l:code = get(l:f, 6, '')
  if l:trig ==# '' && l:code ==# ''
    return {'word': l:f[1], 'menu': get(l:f, 3, ''), 'dup': 1}
  endif
  " The menu matches what is typed from the trigger on, so the word holds
  " the trigger too; s:done() swaps it for the text.
  let l:text = l:code ==# '' ? l:f[1]
        \ : substitute(l:code, '%\(0A\|09\|25\)', '\=s:code[submatch(1)]', 'g')
  call add(s:texts, l:text)
  " A long first line would push the text's popup off the screen: cut it.
  let l:note = get(l:f, 3, '')
  if l:code !=# '' && strchars(l:note) > 32
    let l:note = strcharpart(l:note, 0, 31) . '…'
  endif
  let l:item = {'word': l:trig . l:f[1], 'abbr': l:f[1], 'menu': l:note,
        \ 'dup': 1, 'user_data': 'ac:' . (len(s:texts) - 1)}
  if l:code !=# ''
    let l:item.info = l:text
  endif
  return l:item
endfunction

function! s:done() abort
  let &completeopt = s:cot
  let l:ud = get(v:completed_item, 'user_data', '')
  if type(l:ud) != type('') || l:ud !~# '^ac:\d\+$'
    return
  endif
  let l:text = get(s:texts, str2nr(l:ud[3:]), '')
  let l:word = v:completed_item.word
  let l:line = getline('.')
  let l:c = col('.') - 1
  if l:c < len(l:word) || strpart(l:line, l:c - len(l:word), len(l:word)) !=# l:word
    return
  endif
  let l:head = strpart(l:line, 0, l:c - len(l:word))
  let l:lines = split(l:text, "\n", 1)
  let l:end = len(l:lines) == 1 ? l:head . l:lines[0] : l:lines[-1]
  let l:lines[0] = l:head . l:lines[0]
  let l:lines[-1] .= strpart(l:line, l:c)
  call setline('.', l:lines[0])
  if len(l:lines) > 1
    call append('.', l:lines[1:])
  endif
  call cursor(line('.') + len(l:lines) - 1, len(l:end) + 1)
endfunction
