" autoload/markmywords.vim - the window of the reader
"
" There is one reader in a tab page. It shows the last Markdown buffer
" entered there. Its state is b:markmywords, in its buffer:
"   source   number of the Markdown buffer
"   tick     b:changedtick of the source when it was rendered
"   width    width it was rendered for
"   page     what markmywords#render#lines() returned

let s:save_cpo = &cpo
set cpo&vim

let s:readers = 0
let s:timer = -1
let s:delay = 120
let s:generation = 0
let s:quitting = 0

function! s:opt(name, default) abort
  return get(g:, 'markmywords_' . a:name, a:default)
endfunction

function! s:error(text) abort
  echohl WarningMsg
  echo 'MarkMyWords: ' . a:text
  echohl None
endfunction

" Neutral: only links to the standard groups, and bold or italic.
function! markmywords#highlights() abort
  for [group, target] in items({
        \ 'H1': 'Title', 'H2': 'Title', 'H3': 'Title', 'H4': 'Title', 'H5': 'Title',
        \ 'H6': 'Title', 'Border': 'Comment', 'Rule': 'Comment', 'Quote': 'Comment',
        \ 'Bullet': 'Statement', 'Todo': 'Statement', 'Done': 'Comment',
        \ 'Code': 'String', 'CodeLabel': 'Type', 'Link': 'Underlined', 'Url': 'Comment',
        \ 'Image': 'Special', 'Strike': 'Comment', 'Alert': 'WarningMsg',
        \ 'TableHead': 'Title'})
    execute 'highlight default link MarkMyWords' . group . ' ' . target
  endfor
  highlight default MarkMyWordsBold term=bold cterm=bold gui=bold
  highlight default MarkMyWordsItalic term=italic cterm=italic gui=italic
  highlight default MarkMyWordsBoldItalic term=bold,italic cterm=bold,italic gui=bold,italic
endfunction

" ---------------------------------------------------------------- windows

" The window of the reader in this tab page, 0 if there is none.
function! s:find() abort
  for nr in tabpagebuflist()
    if !empty(getbufvar(nr, 'markmywords', {}))
      return bufwinid(nr)
    endif
  endfor
  return 0
endfunction

" Call {func} with {args} in window {winid}, then come back. No event is
" triggered, no window changes size, and CTRL-W p still works.
function! s:in_window(winid, func, args) abort
  let current = win_getid()
  if current == a:winid
    return call(a:func, a:args)
  endif
  let previous = win_getid(winnr('#'))
  let saved = [&winwidth, &winheight, &lazyredraw]
  set lazyredraw
  let &winwidth = max([1, &winminwidth])
  let &winheight = max([1, &winminheight])
  try
    noautocmd call win_gotoid(a:winid)
    return call(a:func, a:args)
  finally
    if previous
      noautocmd call win_gotoid(previous)
    endif
    noautocmd call win_gotoid(current)
    let [&winwidth, &winheight, &lazyredraw] = saved
  endtry
endfunction

" The key: close the reader, or ask where to open it.
function! markmywords#ask() abort
  if s:find()
    call markmywords#close()
  elseif s:opt('ask', 1)
    let position = markmywords#menu#ask(s:opt('position', 'right'))
    if position !=# ''
      call markmywords#open(position)
    endif
  else
    call markmywords#open('')
  endif
endfunction

" :MarkMyWords [position]
function! markmywords#toggle(position) abort
  if s:find()
    call markmywords#close()
  else
    call markmywords#open(a:position)
  endif
endfunction

function! markmywords#open(position) abort
  if getcmdwintype() !=# ''
    return s:error('not available in the command-line window')
  endif
  let position = a:position ==# '' ? s:opt('position', 'right') : a:position
  let commands = {'right': 'rightbelow vnew', 'left': 'leftabove vnew', 'below': 'rightbelow new'}
  if !has_key(commands, position)
    return s:error('unknown position "' . position . '" (right, left or below)')
  endif
  if s:find()
    return
  endif
  let source = bufnr('%')
  let origin = win_getid()
  try
    execute 'silent keepalt ' . commands[position]
  catch /^Vim\%((\a\+)\)\=:E36:/
    return s:error('not enough room for a new window')
  endtry
  call markmywords#highlights()
  let b:markmywords = {'source': source, 'tick': -1, 'width': 0, 'page': {}}
  setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted undolevels=-1
  setlocal nowrap nonumber norelativenumber nolist nospell nofoldenable foldcolumn=0
  setlocal nocursorline nocursorcolumn colorcolumn= signcolumn=no
  setlocal noscrollbind nocursorbind nodiff textwidth=0 nomodifiable
  setlocal filetype=markmywords
  let s:readers += 1
  augroup markmywords_reader
    autocmd! * <buffer>
    autocmd BufWinLeave <buffer> call s:unpaint()
    autocmd BufWipeout <buffer> call s:closed()
  augroup END
  call s:watch()

  nnoremap <buffer> <silent> <nowait> q :<C-u>call markmywords#close()<CR>
  nnoremap <buffer> <silent> <CR> :<C-u>call markmywords#follow()<CR>
  nnoremap <buffer> <silent> ]] :<C-u>call markmywords#heading(1)<CR>
  nnoremap <buffer> <silent> [[ :<C-u>call markmywords#heading(-1)<CR>
  let key = substitute(s:opt('map', 'md'), '|', '<Bar>', 'g')
  if key !=# ''
    execute 'nnoremap <buffer> <silent> ' . key . ' :<C-u>call markmywords#close()<CR>'
  endif

  let reader = win_getid()
  call win_gotoid(origin)
  call s:update(reader)
  call s:sync(reader)
  if s:opt('focus', 0)
    call win_gotoid(reader)
  endif
endfunction

function! markmywords#close() abort
  let reader = s:find()
  if !reader
    return
  endif
  let current = win_getid()
  let source = getbufvar(winbufnr(reader), 'markmywords').source
  if winnr('$') == 1 && tabpagenr('$') == 1
    " The last window cannot be closed: show the file in it.
    execute bufexists(source) ? 'buffer ' . source : 'enew'
    return
  endif
  call win_gotoid(reader)
  close
  if current != reader
    call win_gotoid(current)
  elseif bufwinid(source) > 0
    call win_gotoid(bufwinid(source))
  endif
endfunction

function! s:closed() abort
  let s:readers -= 1
  if s:readers <= 0
    let s:readers = 0
    autocmd! markmywords_watch
  endif
endfunction

" ---------------------------------------------------------------- content

" These events are watched only while a reader is open.
function! s:watch() abort
  augroup markmywords_watch
    autocmd!
    autocmd TextChanged,TextChangedI,InsertLeave,CursorHold,CursorHoldI * call s:event(0)
    autocmd CursorMoved,CursorMovedI,VimResized,WinEnter * call s:event(0)
    autocmd BufEnter,FileType,BufReadPost * nested call s:event(1)
    autocmd QuitPre * let s:quitting = 1
    autocmd ColorScheme * call markmywords#highlights()
  augroup END
endfunction

function! s:event(entered) abort
  let reader = s:find()
  if !reader || getcmdwintype() !=# ''
    return
  endif
  let st = getbufvar(winbufnr(reader), 'markmywords')
  let nr = bufnr('%')
  if win_getid() == reader
    if a:entered && s:quitting && winnr('$') == 1
      return s:quit_too()
    endif
  elseif a:entered && nr != st.source && &buftype ==# ''
        \ && index(s:opt('filetypes', ['markdown', 'mdx', 'rmd', 'pandoc']), &filetype) >= 0
    " Another Markdown file: the reader shows it.
    let st.source = nr
    let st.tick = -1
  endif
  if a:entered
    let s:quitting = 0
  endif

  if bufloaded(st.source) && st.tick != getbufvar(st.source, 'changedtick')
    call s:later()
  elseif st.width != winwidth(reader)
    if mode(1) ==# 'n' || mode(1) ==# 'i'
      call s:update(reader)
      call s:sync(reader)
    endif
  elseif win_getid() == reader
    call s:paint()
  elseif nr == st.source && get(st, 'line', 0) != line('.')
    call s:sync(reader)
  endif
endfunction

" ":q" closed the file: the reader does not stay alone.
function! s:quit_too() abort
  let s:quitting = 0
  try
    quit
  catch
    " Another buffer has changes: show it, like Vim does.
    let error = substitute(v:exception, '^Vim\%((\a\+)\)\=:', '', '')
    let changed = filter(range(1, bufnr('$')), 'getbufvar(v:val, "&modified")')
    if !empty(changed)
      execute 'buffer ' . changed[0]
    endif
    call s:error(error)
  endtry
endfunction

" Render once the typing pauses.
function! s:later() abort
  if !has('timers')
    return s:now(0)
  endif
  if s:timer != -1
    call timer_stop(s:timer)
  endif
  let s:timer = timer_start(s:delay, function('s:now'))
endfunction

function! s:now(timer) abort
  let s:timer = -1
  let reader = s:find()
  " Changing window would end the Visual mode or a pending command: the next
  " event tries again.
  if !reader || getcmdwintype() !=# '' || pumvisible() || (mode(1) !=# 'n' && mode(1) !=# 'i')
    return
  endif
  call s:update(reader)
  call s:sync(reader)
endfunction

" Called by vim-tuner when an option changes.
function! markmywords#refresh(...) abort
  for nr in range(1, bufnr('$'))
    let st = getbufvar(nr, 'markmywords', {})
    if !empty(st)
      let st.tick = -1
    endif
  endfor
  let reader = s:find()
  if reader
    call s:update(reader)
  endif
endfunction

function! s:update(reader) abort
  let st = getbufvar(winbufnr(a:reader), 'markmywords')
  if !bufloaded(st.source)
    return
  endif
  let start = reltime()
  let width = winwidth(a:reader)
  let limit = s:opt('width', 0)
  let st.page = markmywords#render#lines(getbufline(st.source, 1, '$'),
        \ limit > 0 ? min([limit + 2, width]) : width, {'urls': s:opt('urls', 0)})
  let st.width = width
  let st.tick = getbufvar(st.source, 'changedtick')
  let st.line = 0
  call s:in_window(a:reader, function('s:fill'), [st])
  " A file slow to render is rendered less often.
  let s:delay = max([120, min([2000, float2nr(reltimefloat(reltime(start)) * 3000)])])
endfunction

" Put the page in the buffer of the reader, the current one.
function! s:fill(st) abort
  let old = get(b:, 'markmywords_src', [])
  let at = get(old, line('.') - 1, 1)
  let offset = winline() - 1
  let page = a:st.page
  let lines = empty(page.lines) ? ['(empty)'] : page.lines
  setlocal modifiable
  call setline(1, lines)
  if line('$') > len(lines)
    silent execute 'keepjumps ' . (len(lines) + 1) . ',$delete _'
  endif
  setlocal nomodifiable nomodified
  let b:markmywords_src = page.src
  let s:generation += 1
  let a:st.generation = s:generation
  call s:rename(a:st.source)
  call s:show(s:line_of(page.src, at), offset)
endfunction

function! s:rename(source) abort
  let name = bufname(a:source)
  let name = '[Reader] ' . (name ==# '' ? 'No Name' : fnamemodify(name, ':t'))
  if get(b:, 'markmywords_name', '') ==# name
    return
  endif
  let b:markmywords_name = name
  let last = bufnr('$')
  let i = 1
  let try = name
  while bufexists(try) && i < 50
    let i += 1
    let try = name . ' (' . i . ')'
  endwhile
  execute 'silent! noautocmd keepalt file ' . fnameescape(try)
  " ":file" leaves a buffer with the old name.
  if bufnr('$') > last
    execute 'silent! noautocmd bwipeout ' . bufnr('$')
  endif
endfunction

" The line of the reader that shows line {lnum} of the source.
function! s:line_of(src, lnum) abort
  let low = 0
  let high = len(a:src) - 1
  " The first line of the last block that starts at or before {lnum}.
  while low < high
    let middle = (low + high + 1) / 2
    if a:src[middle] <= a:lnum
      let low = middle
    else
      let high = middle - 1
    endif
  endwhile
  while low > 0 && a:src[low - 1] == a:src[low]
    let low -= 1
  endwhile
  return low + 1
endfunction

" Put the cursor on line {lnum}, {offset} lines below the top.
function! s:show(lnum, offset) abort
  let top = min([a:lnum - a:offset, line('$') - winheight(0) + 1])
  call winrestview({'lnum': a:lnum, 'col': 0, 'curswant': 0, 'leftcol': 0,
        \ 'topline': max([1, top])})
  call s:paint()
endfunction

" Scroll the reader to the line of the cursor in the source.
function! s:sync(reader) abort
  let st = getbufvar(winbufnr(a:reader), 'markmywords')
  if !s:opt('sync', 1) || bufnr('%') != st.source || win_getid() == a:reader
        \ || (mode(1) !=# 'n' && mode(1) !=# 'i') || empty(st.page.src)
    return
  endif
  let st.line = line('.')
  call s:in_window(a:reader, function('s:show'), [s:line_of(st.page.src, line('.')), winline() - 1])
endfunction

" ----------------------------------------------------------------- colors
"
" Vim 8.0 has no text properties. matchaddpos() is slow with thousands of
" matches, so only the lines around the visible ones are colored.

function! s:paint() abort
  let st = b:markmywords
  let first = line('w0')
  let last = line('w$')
  let height = winheight(0)
  let done = get(w:, 'markmywords_paint', {})
  if !empty(done) && done.generation == st.generation
        \ && (done.first == 1 || done.first <= first - height)
        \ && (done.last == line('$') || done.last >= last + height)
    return
  endif
  call s:unpaint()
  let first = max([1, first - 3 * height])
  let last = min([line('$'), last + 3 * height])
  let groups = {}
  for lnum in range(first, min([last, len(st.page.spans)]))
    for [group, col, size, url] in st.page.spans[lnum - 1]
      if group !=# '' && size > 0
        if !has_key(groups, group)
          let groups[group] = []
        endif
        call add(groups[group], [lnum, col + 1, size])
      endif
    endfor
  endfor
  let ids = []
  for [group, positions] in items(groups)
    " Eight positions in a match, at most. Below the matches of a search.
    for i in range(0, len(positions) - 1, 8)
      call add(ids, matchaddpos('MarkMyWords' . group, positions[i : i + 7], -1))
    endfor
  endfor
  let w:markmywords_paint = {'generation': st.generation, 'first': first, 'last': last, 'ids': ids}
endfunction

function! s:unpaint() abort
  for id in get(get(w:, 'markmywords_paint', {}), 'ids', [])
    silent! call matchdelete(id)
  endfor
  unlet! w:markmywords_paint
endfunction

" ------------------------------------------------------ keys of the reader

" Go to the next ({direction} 1) or previous (-1) heading.
function! markmywords#heading(direction) abort
  let lines = map(copy(b:markmywords.page.headings), 'v:val[0]')
  if a:direction > 0
    call filter(lines, 'v:val > line(".")')
  else
    call reverse(filter(lines, 'v:val < line(".")'))
  endif
  if !empty(lines)
    let target = lines[min([v:count1, len(lines)]) - 1]
    execute 'normal! ' . target . 'G0'
  endif
endfunction

" <CR>: follow the link under the cursor, else go to this line of the file.
function! markmywords#follow() abort
  let st = b:markmywords
  let col = col('.') - 1
  for [group, start, size, url] in get(st.page.spans, line('.') - 1, [])
    if url !=# '' && col >= start && col < start + size
      return s:open_link(st, url)
    endif
  endfor
  if !bufexists(st.source)
    return s:error('the file is closed')
  endif
  let lnum = get(st.page.src, line('.') - 1, 1)
  if s:go_to_source(st)
    let st.line = lnum
    execute 'normal! ' . lnum . 'G^'
    normal! zv
  endif
endfunction

" Go to the window of the file; open one if it was closed.
function! s:go_to_source(st) abort
  let window = bufwinid(a:st.source)
  if window > 0
    return win_gotoid(window)
  endif
  if winnr('$') > 1
    call s:error('the file is not in a window')
    return 0
  endif
  execute 'leftabove vertical sbuffer ' . a:st.source
  return 1
endfunction

function! s:open_link(st, url) abort
  if a:url =~# '^#'
    let slug = markmywords#render#slug(s:decode(a:url[1 :]))
    for [lnum, name] in a:st.page.headings
      if name ==# slug
        normal! m'
        call s:show(lnum, 0)
        return
      endif
    endfor
    return s:error('no heading for ' . a:url)
  endif
  if a:url =~? '^\%(https\?://\|mailto:\)'
    return s:browse(a:url)
  endif
  if a:url =~? '^\a[a-z0-9+.-]\+:'
    return s:error('cannot open ' . a:url)
  endif
  " A file, relative to the Markdown file.
  let path = s:decode(substitute(a:url, '[#?].*$', '', ''))
  if path !~# '^/'
    let path = fnamemodify(bufname(a:st.source), ':p:h') . '/' . path
  endif
  if !filereadable(path) && !isdirectory(path)
    return s:error('no such file: ' . path)
  endif
  if s:go_to_source(a:st)
    try
      execute 'edit ' . fnameescape(simplify(path))
    catch
      call s:error(substitute(v:exception, '^Vim\%((\a\+)\)\=:', '', ''))
    endtry
  endif
endfunction

function! s:decode(text) abort
  return substitute(a:text, '%\(\x\x\)', '\=s:byte(submatch(1))', 'g')
endfunction

function! s:byte(hex) abort
  return a:hex ==# '00' ? '' : eval('"\x' . a:hex . '"')
endfunction

" No shell: the address is one argument, whatever it holds.
function! s:browse(url) abort
  let command = split(s:opt('browser', ''))
  if empty(command)
    for try in [['open'], ['xdg-open'], ['wslview'], ['rundll32', 'url.dll,FileProtocolHandler']]
      if executable(try[0])
        let command = try
        break
      endif
    endfor
  endif
  if empty(command) || !executable(command[0]) || !has('job')
    return s:error('no browser to open ' . a:url)
  endif
  call job_start(command + [a:url],
        \ {'in_io': 'null', 'out_io': 'null', 'err_io': 'null', 'stoponexit': ''})
  echo 'Opened ' . a:url
endfunction

let &cpo = s:save_cpo
unlet s:save_cpo
