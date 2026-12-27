" Run the tests from the root of the repository:
"
"   test/run.sh [path/to/vim]
"
" The exit code is 0 when every test passes.

set nocompatible encoding=utf-8 hidden
let s:root = expand('<sfile>:p:h:h')
execute 'set runtimepath^=' . fnameescape(s:root)
filetype plugin on
syntax on
runtime plugin/markmywords.vim

let s:results = []

function! s:render(lines, ...) abort
  return markmywords#render#lines(a:lines, a:0 ? a:1 : 42, a:0 > 1 ? a:2 : {})
endfunction

" The rendered lines, without the margin.
function! s:text(lines, ...) abort
  return map(call('s:render', [a:lines] + a:000).lines, 'substitute(v:val, "^ ", "", "")')
endfunction

" [text, group] of each colored span, borders aside.
function! s:spans(lines, ...) abort
  let page = call('s:render', [a:lines] + a:000)
  let found = []
  for i in range(len(page.lines))
    for [group, col, size, url] in page.spans[i]
      if group !=# 'Border'
        call add(found, [strpart(page.lines[i], col, size), group])
      endif
    endfor
  endfor
  return found
endfunction

function! Test_headings() abort
  call assert_equal([
        \ '+--------------------------------------+',
        \ '|                Title                 |',
        \ '+--------------------------------------+',
        \ '',
        \ '================= Two ==================',
        \ '',
        \ 'Three',
        \ '-----',
        \ '',
        \ 'Four',
        \ '....',
        \ '',
        \ 'Five'], s:text(['# Title', '## Two ##', '### Three', '#### Four', '##### Five']))
  let setext = s:text(['Title', '=====', '', 'Two', '---'])
  call assert_equal(s:text(['# Title', '## Two']), setext)
  call assert_equal(['#hashtag'], s:text(['#hashtag']))
  call assert_equal([[3, 'x'], [6, 'x-1']], s:render(['a', '### X', '### X']).headings)
  call assert_equal('hello-world-20', markmywords#render#slug('Hello, World 2.0!'))
  call assert_equal(s:text(['# Title']), s:text(['<h1 align="center">Title</h1>']))
endfunction

function! Test_lists() abort
  call assert_equal([
        \ '* one',
        \ '* a long item that goes on, on the line',
        \ '  below',
        \ '  - nested',
        \ '    + deep',
        \ '[x] done',
        \ '[ ] todo'], s:text(['- one', '- a long item that goes on, on the line below',
        \ '  - nested', '    - deep', '- [x] done', '- [ ] todo']))
  call assert_equal([' 9. a', '10. b', '    - under'], s:text(['9. a', '1. b', '  - under']))
  " A blank line between the items of the source stays.
  call assert_equal(['* a', '', '  text', '', '* b'], s:text(['* a', '', '  text', '', '* b']))
  call assert_equal(['* a', '', 'text'], s:text(['* a', '', 'text']))
  call assert_equal(['* a', '  +- sh -------------------------------+',
        \ '  | ls                                 |',
        \ '  +------------------------------------+'], s:text(['- a', '  ```sh', '  ls', '  ```']))
endfunction

function! Test_code() abort
  call assert_equal([
        \ '+- python -----------------------------+',
        \ '| def f():                             |',
        \ '|     # **not** bold                   |',
        \ '|                                      |',
        \ '|     return "a line too long for this \',
        \ '|  box"                                |',
        \ '+--------------------------------------+'],
        \ s:text(['```python', 'def f():', "\t# **not** bold", '', '    return "a line too long for this box"', '```']))
  " Not closed, tildes, indented.
  call assert_equal(['+--------------------------------------+',
        \ '| a                                    |',
        \ '| ```                                  |',
        \ '+--------------------------------------+'], s:text(['~~~', 'a', '```']))
  call assert_equal('| code                                 |', s:text(['    code'])[1])
  call assert_equal([['js', 'CodeLabel'], ['x', 'Code']], s:spans(['``` {.js}', 'x', '```']))
endfunction

function! Test_tables() abort
  call assert_equal([
        \ '+------+-------+-----+',
        \ '| Name | Value |   N |',
        \ '+======+=======+=====+',
        \ '| a|b  |   x   |   1 |',
        \ '| c    |       | 100 |',
        \ '+------+-------+-----+'],
        \ s:text(['| Name | Value | N |', '|:-----|:-----:|--:|', '| a\|b | `x` | 1 |', '| c | | 100 |']))
  " Cells are wrapped to fit the window.
  let wide = s:text(['a | b', '--|--', 'short | a cell that is much too long for the window', 'x | y'])
  call assert_equal([
        \ '+-------+------------------------------+',
        \ '| a     | b                            |',
        \ '+=======+==============================+',
        \ '| short | a cell that is much too long |',
        \ '|       | for the window               |',
        \ '+-------+------------------------------+',
        \ '| x     | y                            |',
        \ '+-------+------------------------------+'], wide)
  " Wide and accented characters keep the columns aligned.
  let page = s:text(['| x |', '|---|', "| \u00e9t\u00e9 |", "| \u65e5\u672c |"])
  call assert_equal([8, 8, 8, 8, 8, 8], map(page, 'strdisplaywidth(v:val)'))
  call assert_equal(['a | b'], s:text(['a | b']))
endfunction

function! Test_quotes_and_rules() abort
  call assert_equal(['| a b', '|', '| | deep', '', repeat('-', 40), '', '| NOTE', '| text'],
        \ s:text(['> a', 'b', '> > deep', '', '***', '', '> [!NOTE]', '> text']))
endfunction

function! Test_inline() abort
  call assert_equal([['a', 'Bold'], ['b', 'Italic'], ['c d', 'Code'], ['~e~', 'Strike'],
        \ ['f', 'BoldItalic'], ['x', 'Bold'], ['y', 'BoldItalic']],
        \ s:spans(['**a** _b_ `c d` ~~e~~ ***f*** **x *y***']))
  call assert_equal(['*a* snake_case_word 2 * 3 * 4 & < (c)'],
        \ s:text(['\*a\* snake_case_word 2 * 3 * 4 &amp; &lt; &copy;']))
  call assert_equal([['b*', 'Code']], s:spans(['*a `b*`']))
  call assert_equal(['one', 'two', 'three four'], s:text(['one  ', 'two\', 'three', 'four']))
  call assert_equal(['a B c', '', 'after'],
        \ s:text(['<p align="center">a <b>B</b> c</p>', '', '<!-- # no', '', 'x -->', 'after']))
  call assert_equal([['B', 'Bold'], ['K', 'Code']], s:spans(['x <b>B</b> <kbd>K</kbd>']))
  " A word longer than the window is cut.
  call assert_equal([repeat('x', 40), repeat('x', 10)], s:text([repeat('x', 50)]))
  " Input that never closes, and deep nesting.
  call s:render([repeat('[', 300), repeat('*a ', 300), repeat('> ', 200) . 'x', repeat('`', 99), '<', '![', '|', '- '])
endfunction

function! Test_links() abort
  let lines = ['[a](http://x.y/z_(1) "t") [b][r] [c] <http://d.e> http://f.g/h. ![i *m*](p.png)', '', '[r]: r.md', '[C]: <c.md>']
  let urls = []
  for spans in s:render(lines).spans
    call extend(urls, map(copy(spans), 'v:val[3]'))
  endfor
  call assert_equal(['http://x.y/z_(1)', 'r.md', 'c.md', 'http://d.e', 'http://f.g/h', 'p.png', 'p.png'], urls)
  call assert_equal(['a b c http://d.e http://f.g/h. [image: i', 'm]'], s:text(lines))
  call assert_equal(['a <b.md> #'], s:text(['[a](b.md) [#](#x)'], 42, {'urls': 1}))
  call assert_equal(['[not] a [link'], s:text(['[not] a [link']))
  " A badge: an image in a link.
  call assert_equal([['Image', 1, 12, 'l.md']], s:render(['[![x y](i.png)](l.md)']).spans[0])
endfunction

function! Test_source_lines() abort
  let lines = ['---', 'title: x', '---', '# A', 'one', 'two  ', 'three', '', '- a', '- b', '# B', 'end']
  let page = s:render(lines)
  call assert_equal(sort(copy(page.src), 'n'), page.src)
  call assert_equal(len(page.lines), len(page.src))
  call assert_equal(len(page.lines), len(page.spans))
  for [text, lnum] in [['front', 1], [' * b', 10], [' three', 7], [' end', 12]]
    call assert_equal(lnum, page.src[match(page.lines, '\V' . text)], text)
  endfor
  " Sections moved by an edit above them keep the right lines (cache).
  let moved = s:render(lines[0 : 4] + ['new', 'new'] + lines[5 :])
  call assert_equal(14, moved.src[match(moved.lines, '^ end')])
  call assert_equal([], s:render([]).lines)
  call assert_equal([], s:render(['', '']).lines)
endfunction

" ------------------------------------------------------------------ window

let s:sample = ['# Doc', '', 'See [Two](#two) and [other](other.md).', '', '## Two', '', '- item']

function! s:open(...) abort
  silent! only!
  silent! %bwipeout!
  let s:dir = resolve(tempname())
  call mkdir(s:dir)
  call writefile(s:sample, s:dir . '/doc.md')
  call writefile(['# Other'], s:dir . '/other.md')
  execute 'silent edit' fnameescape(s:dir . '/doc.md')
endfunction

function! s:reader() abort
  for nr in tabpagebuflist()
    if getbufvar(nr, '&filetype') ==# 'markmywords'
      return nr
    endif
  endfor
  return 0
endfunction

function! Test_key() abort
  call s:open()
  call assert_equal('<Plug>(markmywords)', maparg('md', 'n'))
  let file = bufnr('%')
  " The question, then a vertical split on the right; the cursor stays.
  call feedkeys("md\<CR>", 'tx')
  call assert_equal([1, 2, 1], [tabpagenr('$'), winnr('$'), winnr()])
  call assert_equal(file, bufnr('%'))
  call assert_equal(&columns - 1, winwidth(1) + winwidth(2))
  call assert_equal('[Reader] doc.md', bufname(s:reader()))
  call assert_equal(0, getbufvar(s:reader(), '&modifiable'))
  " Again: closed.
  call feedkeys('md', 'tx')
  call assert_equal([1, 0], [winnr('$'), s:reader()])
  call feedkeys("md\<Esc>", 'tx')
  call assert_equal([1, 1], [winnr('$'), tabpagenr('$')])
  call feedkeys("mdj\<CR>", 'tx')
  call assert_equal([2, 2], [winnr('$'), winnr()])
  call feedkeys('md', 'tx')
  call feedkeys('md3', 'tx')
  call assert_equal([&columns, 1], [winwidth(2), winnr()])
  call feedkeys('md', 'tx')
  " Not in the other files.
  silent enew
  setfiletype c
  call assert_equal('', maparg('md', 'n'))
endfunction

function! Test_options() abort
  call s:open()
  let g:markmywords_map = 'gm'
  let g:markmywords_ask = 0
  let g:markmywords_position = 'left'
  let g:markmywords_focus = 1
  doautocmd BufEnter
  call assert_equal(['', '<Plug>(markmywords)'], [maparg('md', 'n'), maparg('gm', 'n')])
  call feedkeys('gm', 'tx')
  call assert_equal([2, 1, 'markmywords'], [winnr('$'), winnr(), &filetype])
  let g:markmywords_width = 20
  call markmywords#refresh('g:markmywords_width', 20)
  call assert_equal(22, max(map(getline(1, '$'), 'strlen(v:val)')) + 1)
  call feedkeys('gm', 'tx')
  call assert_equal([1, 'markdown'], [winnr('$'), &filetype])
  unlet g:markmywords_map g:markmywords_ask g:markmywords_position
  unlet g:markmywords_focus g:markmywords_width
  let options = g:tuner_registry['vim-mark-my-words'].options
  call assert_equal(9, len(options))
  for option in options
    call assert_match('markmywords#refresh\|^$', get(option, 'on_change', ''))
    call assert_true(has_key(option, 'default') && has_key(option, 'description'))
  endfor
endfunction

function! Test_live() abort
  call s:open()
  MarkMyWords
  call append('$', ['- added'])
  doautocmd TextChanged
  sleep 300m
  call assert_equal(' * added', getbufline(s:reader(), '$')[0])
  " The reader follows the cursor, colors the page, and another file.
  call assert_equal(1, winnr())
  2wincmd w
  call assert_equal(' * added', getline('$'))
  call assert_notequal([], filter(getmatches(), 'v:val.group ==# "MarkMyWordsH1"'))
  wincmd p
  execute 'silent edit' fnameescape(s:dir . '/other.md')
  sleep 300m
  call assert_match('Other', getbufline(s:reader(), 2)[0])
  call assert_equal('[Reader] other.md', bufname(s:reader()))
  call assert_equal(0, len(filter(range(1, bufnr('$')), 'bufname(v:val) =~# "Reader. doc"')))
  MarkMyWords
  call assert_equal(1, winnr('$'))
endfunction

function! Test_sync() abort
  call s:open()
  call setline(1, map(range(1, 300), 'v:val % 2 ? "Line " . v:val : ""'))
  MarkMyWords
  normal! 201G
  doautocmd CursorMoved
  2wincmd w
  call assert_equal(' Line 201', getline('.'))
  " <CR> goes to the line of the file.
  call search('Line 151')
  execute "normal \<CR>"
  call assert_equal([1, 'Line 151'], [winnr(), getline('.')])
  MarkMyWords
endfunction

function! Test_reader_keys() abort
  call s:open()
  MarkMyWords
  2wincmd w
  normal! gg
  normal ]]
  call assert_match('= Two =', getline('.'))
  normal [[
  call assert_equal(1, line('.'))
  call search('Two')
  execute "normal \<CR>"
  call assert_match('= Two =', getline('.'))
  call search('other', 'bw')
  execute "normal \<CR>"
  call assert_equal([1, 'other.md'], [winnr(), expand('%:t')])
  2wincmd w
  normal q
  call assert_equal([1, 0], [winnr('$'), s:reader()])
endfunction

function! Test_browser() abort
  if !executable('touch')
    return
  endif
  call s:open()
  " The address is one argument: nothing in it is run by a shell.
  call writefile(['#!/bin/sh', 'echo "$#:$1" > "$0.out"'], s:dir . '/browser')
  call system('chmod +x ' . shellescape(s:dir . '/browser'))
  let g:markmywords_browser = s:dir . '/browser'
  call setline(1, ['[x](https://e.com/$(touch;a)&b)'])
  MarkMyWords
  2wincmd w
  normal! gg0l
  execute "normal \<CR>"
  sleep 500m
  call assert_equal(['1:https://e.com/$(touch;a)&b'], readfile(s:dir . '/browser.out'))
  unlet g:markmywords_browser
  MarkMyWords
endfunction

function! Test_colorscheme() abort
  call s:open()
  MarkMyWords
  for scheme in ['desert', 'default']
    execute 'colorscheme' scheme
    call assert_match('links to Title', execute('highlight MarkMyWordsH1'), scheme)
    call assert_match('bold', execute('highlight MarkMyWordsBold'), scheme)
  endfor
  MarkMyWords
endfunction

" The French texts: README.fr.md, the help (same tags as in English), and the
" descriptions of the options shown by vim-tuner.
function! Test_french() abort
  let tags = {}
  for ext in ['txt', 'frx']
    let tags[ext] = []
    let file = glob(s:root . '/doc/*.' . ext)
    for line in readfile(file)
      call assert_true(strdisplaywidth(line) <= 80, file . ': ' . line)
      call assert_notmatch('[^\x01-\x7e]', line, file)
      call substitute(line, '\%(^\|\s\)\*\zs[^* \t|]\+\ze\*\%(\s\|$\)', '\=add(tags[ext], submatch(0))', 'g')
    endfor
  endfor
  call assert_equal(uniq(sort(tags.txt)), uniq(sort(tags.frx)))
  call assert_true(filereadable(s:root . '/README.fr.md'))
  for spec in values(get(g:, 'tuner_registry', {}))
    for item in [spec] + get(spec, 'options', [])
      call assert_true(get(item, 'description_fr', '') !=# '', string(item))
      call assert_notmatch('[^\x01-\x7e]', get(item, 'description_fr', ''))
    endfor
  endfor
endfunction

function! Test_ascii() abort
  for file in split(glob(s:root . '/{plugin,autoload,autoload/*,doc,test}/*.{vim,txt,sh}'), "\n")
        \ + [s:root . '/README.md']
    call assert_equal([], filter(readfile(file), 'v:val =~# "[^\\x01-\\x7e]"'), file)
  endfor
endfunction

let s:failed = 0
let s:tests = ['Test_headings', 'Test_lists', 'Test_code', 'Test_tables',
      \ 'Test_quotes_and_rules', 'Test_inline', 'Test_links', 'Test_source_lines',
      \ 'Test_key', 'Test_options', 'Test_live', 'Test_sync', 'Test_reader_keys',
      \ 'Test_browser', 'Test_colorscheme', 'Test_french', 'Test_ascii']
for s:name in s:tests
  let v:errors = []
  try
    call call(s:name, [])
  catch
    call add(v:errors, v:exception . ' @ ' . v:throwpoint)
  endtry
  if empty(v:errors)
    call add(s:results, 'ok   ' . s:name)
  else
    let s:failed += 1
    call add(s:results, 'FAIL ' . s:name)
    call extend(s:results, map(copy(v:errors), '"     " . v:val'))
  endif
endfor

call add(s:results, printf('%s -- Vim %d.%d', s:failed ? 'FAILED' : 'PASSED',
      \ v:version / 100, v:version % 100))
if $MARKMYWORDS_TEST_OUT !=# ''
  call writefile(s:results, $MARKMYWORDS_TEST_OUT)
endif
if s:failed
  cquit!
endif
qall!
