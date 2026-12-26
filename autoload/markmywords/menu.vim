" autoload/markmywords/menu.vim - ask where to open the reader
"
" Vim 8.0 has no floating window. The question is a box drawn in the middle
" of a temporary tab page, over a dimmed copy of the current window. Closing
" it wipes that tab page and restores everything.

let s:save_cpo = &cpo
set cpo&vim

let s:choices = [
      \ ['right', 'Vertical split, on the right'],
      \ ['left', 'Vertical split, on the left'],
      \ ['below', 'Horizontal split, below'],
      \ ]

function! s:highlights() abort
  highlight default link MarkMyWordsMenuBackground Comment
  highlight default link MarkMyWordsMenuBorder     Normal
  highlight default link MarkMyWordsMenuTitle      Title
  highlight default link MarkMyWordsMenuSelected   Visual
endfunction

" Returns 'right', 'left', 'below', or '' when cancelled. {default} is
" selected at first.
function! markmywords#menu#ask(default) abort
  if getcmdwintype() !=# ''
    return ''
  endif
  call s:highlights()
  let selected = max([0, index(map(copy(s:choices), 'v:val[0]'), a:default)])
  let background = map(getline(line('w0'), line('w0') + &lines),
        \ 'substitute(v:val, "\t", repeat(" ", &tabstop), "g")')
  let title = expand('%:t')
  let origin = win_getid()
  let layout = winrestcmd()
  let saved = [&showtabline, &laststatus, &ruler, &showcmd, &t_ve]
  noautocmd keepalt tabnew
  let buffer = bufnr('%')
  try
    set showtabline=0 laststatus=0 noruler noshowcmd
    if !has('gui_running')
      let &t_ve = ''
    endif
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted undolevels=-1
    setlocal nowrap nonumber norelativenumber nolist nospell nofoldenable
    setlocal nocursorline nocursorcolumn foldcolumn=0 colorcolumn= signcolumn=no
    while 1
      call s:draw(background, title, selected)
      try
        let char = getchar()
      catch /^Vim:Interrupt$/
        return ''
      endtry
      let key = type(char) == type(0) ? nr2char(char) : char
      if key ==# "\<CR>" || key ==# 'y'
        return s:choices[selected][0]
      elseif index(["\<Esc>", "\<C-c>", 'q', 'n'], key) >= 0
        return ''
      elseif index(['j', "\<Down>", "\<Tab>", "\<C-n>"], key) >= 0
        let selected = (selected + 1) % len(s:choices)
      elseif index(['k', "\<Up>", "\<S-Tab>", "\<C-p>"], key) >= 0
        let selected = (selected + len(s:choices) - 1) % len(s:choices)
      elseif key =~# '^[1-3]$'
        return s:choices[key - 1][0]
      endif
    endwhile
  finally
    execute 'noautocmd silent! bwipeout! ' . buffer
    noautocmd call win_gotoid(origin)
    let [&showtabline, &laststatus, &ruler, &showcmd, &t_ve] = saved
    silent! execute layout
    redraw
    echo ''
  endtry
endfunction

function! s:draw(background, title, selected) abort
  let width = min([54, &columns])
  let inner = width - 4
  let height = &lines - &cmdheight
  let label = ' Open the Markdown reader '
  let name = ' ' . a:title . ' '
  if a:title ==# '' || a:title =~# '[^\x20-\x7e]' || strlen(label . name) > width - 5
    let name = ''
  endif
  let box = ['+-' . label . repeat('-', width - 4 - strlen(label . name)) . name . '-+',
        \ '|' . repeat(' ', width - 2) . '|']
  for i in range(len(s:choices))
    let text = printf(' %s %d  %s', i == a:selected ? '>' : ' ', i + 1, s:choices[i][1])
    call add(box, '| ' . strpart(text . repeat(' ', inner), 0, inner) . ' |')
  endfor
  call add(box, '|' . repeat(' ', width - 2) . '|')
  let hint = ' <CR> open  j/k move  <Esc> cancel '
  call add(box, '+' . repeat('-', width - 3 - strlen(hint)) . hint . '-+')

  let top = max([0, (height - len(box)) / 2])
  let left = max([0, (&columns - width) / 2])
  let lines = a:background[0 : height - 1]
  call extend(lines, repeat([''], height - len(lines)))
  call clearmatches()
  let dim = []
  for row in range(height)
    let i = row - top
    if i >= 0 && i < len(box)
      " \%<Nv: the characters before a screen column.
      let head = matchstr(lines[row], '^.*\%<' . (left + 2) . 'v')
      while strdisplaywidth(head) > left
        let head = substitute(head, '.$', '', '')
      endwhile
      let head .= repeat(' ', left - strdisplaywidth(head))
      let tail = matchstr(lines[row], '\%>' . (left + width) . 'v.*$')
      let lines[row] = head . box[i] . tail
      let col = strlen(head) + 1
      call add(dim, [row + 1, 1, col - 1])
      call add(dim, [row + 1, col + width, 9999])
      call matchaddpos('MarkMyWordsMenuBorder', [[row + 1, col, width]], 11)
      if i == 0
        call matchaddpos('MarkMyWordsMenuTitle', [[row + 1, col + 2, strlen(label)]], 12)
      elseif i == a:selected + 2
        call matchaddpos('MarkMyWordsMenuSelected', [[row + 1, col + 1, width - 2]], 12)
      endif
    else
      call add(dim, [row + 1])
    endif
  endfor
  for i in range(0, len(dim) - 1, 8)
    call matchaddpos('MarkMyWordsMenuBackground', filter(dim[i : i + 7],
          \ 'len(v:val) == 1 || v:val[2] > 0'), 10)
  endfor
  call setline(1, lines)
  call cursor(top + a:selected + 3, 1)
  redraw
endfunction

let &cpo = s:save_cpo
unlet s:save_cpo
