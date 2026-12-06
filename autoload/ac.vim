" ac#complete(): ask ac about the text before the cursor and open Vim's
" completion menu with the matches. Use it from an Insert-mode mapping:
"   inoremap <silent> <M-/> <C-r>=ac#complete()<CR>
function! ac#complete() abort
  let l:before = strpart(getline('.'), 0, col('.') - 1)
  let l:cmd = [g:ac_command, 'complete', '--', l:before]
  let l:out = has('nvim') ? systemlist(l:cmd)
        \ : systemlist(join(map(copy(l:cmd), 'shellescape(v:val)')))
  if v:shell_error || empty(l:out)
    return ''
  endif
  let l:pre = split(l:out[0], "\t", 1)[0]
  call complete(col('.') - len(l:pre), map(l:out, 's:item(v:val)'))
  return ''
endfunction

function! s:item(line) abort
  let l:f = split(a:line, "\t", 1)
  return {'word': l:f[1], 'menu': get(l:f, 3, ''), 'dup': 1}
endfunction
