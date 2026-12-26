" autoload/markmywords/render.vim - turn Markdown into ASCII text
"
" markmywords#render#lines() takes Markdown lines and a width, and returns
" the lines to show. It touches no buffer and no window.
"
" While rendering, a line of output is a list [text, spans, src, slug]:
"   spans  [[group, byte column (0-based), length, url], ...]
"   src    the line of the source it comes from
"   slug   the anchor name of a heading, '' for the other lines

let s:save_cpo = &cpo
set cpo&vim

let s:max_depth = 12
let s:refs = {}
let s:show_urls = 0
let s:cache = {}
let s:cache_key = ''
let s:sections = {}

let s:item = '^\(\s*\)\([-*+]\|\d\{1,9}[.)]\)\(\s\+\|$\)\(.*\)$'
let s:fence = '^ \{0,3}\(`\{3,}\|\~\{3,}\)\s*\(.*\)$'
let s:rule = '^ \{0,3}\([-*_]\)\%(\s*\1\)\{2,}\s*$'
let s:heading = '^ \{0,3}\(#\{1,6}\)\%(\s\+\(.\{-}\)\)\?\%(\s\+#\+\)\?\s*$'
let s:setext = '^ \{0,3}\(=\+\|-\+\)\s*$'
let s:quote = '^ \{0,3}> \?'
let s:definition = '^ \{0,3}\[\([^]^][^]]*\)\]:\s*\(<[^>]*>\|\S\+\)'
let s:delimiter = '^\s*|\?\s*:\?-\+:\?\s*\%(|\s*:\?-\+:\?\s*\)*|\?\s*$'

" {lines}: the Markdown. {width}: columns. {opts}: 'urls': show the targets.
" Returns {'lines', 'spans', 'src', 'headings': [[line, slug], ...]}, the
" first three with one item for each line to show.
function! markmywords#render#lines(lines, width, opts) abort
  let s:show_urls = get(a:opts, 'urls', 0)
  let lines = map(copy(a:lines), 's:expand_tabs(v:val)')
  let [s:refs, starts] = s:scan(lines)
  " Sections and paragraphs that did not change are not computed again.
  let key = string(s:refs) . s:show_urls
  if key !=# s:cache_key || len(s:cache) > 5000
    let s:cache = {}
    let s:sections = {}
    let s:cache_key = key
  endif

  let margin = a:width > 20 ? 1 : 0
  let width = max([a:width - 2 * margin, 10])
  let out = []
  let first = 0
  if len(lines) > 1 && lines[0] =~# '^---\s*$'
    let end = match(lines, '^\%(---\|\.\.\.\)\s*$', 1)
    if end > 1 && lines[1] =~# '^[A-Za-z0-9_"-]\+\s*:'
      let out = s:code(lines[1 : end - 1], range(2, end), 'front matter', width, 1, end + 1)
      call add(out, s:blank(end + 1))
      let first = end + 1
    endif
  endif
  call map(out, 's:finish(v:val, margin)')
  let kept = {}
  let starts = [first] + filter(starts, 'v:val > first')
  for i in range(len(starts))
    let from = starts[i]
    let section = lines[from : i + 1 < len(starts) ? starts[i + 1] - 1 : -1]
    let key = width . "\n" . join(section, "\n")
    if has_key(s:sections, key)
      let block = s:sections[key]
    else
      let block = map(s:blocks(section, range(1, len(section)), width, 0, 0),
            \ 's:finish(v:val, margin)')
    endif
    let kept[key] = block
    if !empty(block)
      if i > 0 && !empty(out)
        call add(out, s:blank(out[-1][2]))
      endif
      call extend(out, map(copy(block), '[v:val[0], v:val[1], v:val[2] + from, v:val[3]]'))
    endif
  endfor
  let s:sections = kept

  let res = {'lines': [], 'spans': [], 'src': [], 'headings': []}
  let slugs = {}
  for [text, spans, src, slug] in out
    call add(res.lines, text)
    call add(res.spans, spans)
    call add(res.src, src)
    if slug !=# ''
      let seen = get(slugs, slug, 0)
      let slugs[slug] = seen + 1
      call add(res.headings, [len(res.lines), seen ? slug . '-' . seen : slug])
    endif
  endfor
  return res
endfunction

function! s:finish(item, margin) abort
  let item = a:margin ? s:prefix(a:item, ' ', '') : a:item
  let item[0] = substitute(item[0], '\s\+$', '', '')
  return item
endfunction

" The anchor GitHub gives to a heading.
function! markmywords#render#slug(text) abort
  let text = substitute(tolower(a:text), '[\x01-\x1f!-,./:-@[-^`{-~]', '', 'g')
  return substitute(text, ' ', '-', 'g')
endfunction

" ------------------------------------------------------------ text helpers

function! s:expand_tabs(line) abort
  let line = a:line
  let tab = stridx(line, "\t")
  while tab >= 0
    let col = strdisplaywidth(strpart(line, 0, tab))
    let line = strpart(line, 0, tab) . repeat(' ', 4 - col % 4) . strpart(line, tab + 1)
    let tab = stridx(line, "\t")
  endwhile
  return line
endfunction

function! s:width(text) abort
  return a:text =~# '[^\x20-\x7e]' ? strdisplaywidth(a:text) : strlen(a:text)
endfunction

function! s:pad(text, width) abort
  return a:text . repeat(' ', a:width - s:width(a:text))
endfunction

" Cut {text} in pieces of at most {width} screen cells.
function! s:chop(text, width) abort
  if s:width(a:text) <= a:width
    return [a:text]
  endif
  let pieces = []
  if a:text !~# '[^\x20-\x7e]'
    let i = 0
    while i < strlen(a:text)
      call add(pieces, strpart(a:text, i, a:width))
      let i += a:width
    endwhile
    return pieces
  endif
  let piece = ''
  let used = 0
  for char in split(a:text, '\zs')
    let w = strdisplaywidth(char)
    if used + w > a:width && piece !=# ''
      call add(pieces, piece)
      let piece = ''
      let used = 0
    endif
    let piece .= char
    let used += w
  endfor
  return add(pieces, piece)
endfunction

function! s:blank(src) abort
  return ['', [], a:src, '']
endfunction

" {item} with {text} (of group {group}) in front of it.
function! s:prefix(item, text, group) abort
  let n = strlen(a:text)
  let spans = map(copy(a:item[1]), '[v:val[0], v:val[1] + n, v:val[2], v:val[3]]')
  if a:group !=# ''
    call insert(spans, [a:group, 0, strlen(substitute(a:text, '\s\+$', '', '')), ''])
  endif
  return [a:text . a:item[0], spans, a:item[2], a:item[3]]
endfunction

function! s:center(item, width) abort
  let left = (a:width - s:width(a:item[0])) / 2
  return left > 0 ? s:prefix(a:item, repeat(' ', left), '') : a:item
endfunction

function! s:indent(line) abort
  return strlen(matchstr(a:line, '^ *'))
endfunction

" ------------------------------------------------------------------ blocks

" Read {lines} once: [the targets of the reference links, the indexes of the
" headings that start a section].
function! s:scan(lines) abort
  let refs = {}
  let starts = []
  let end = ''
  let i = -1
  for line in a:lines
    let i += 1
    if end !=# ''
      if line =~# end
        let end = ''
      endif
    elseif line =~# '^#'
      if line =~# s:heading
        call add(starts, i)
      endif
    elseif line =~# '^ \{0,3}[`~<[]'
      if s:is_fence(line)
        let end = s:fence_end(matchlist(line, s:fence)[1])
      elseif line =~# '^ *<!--'
        let end = line =~# '-->' ? '' : '-->'
      else
        let m = matchlist(line, s:definition)
        if !empty(m) && !has_key(refs, tolower(m[1]))
          let refs[tolower(m[1])] = substitute(m[2], '^<\|>$', '', 'g')
        endif
      endif
    endif
  endfor
  return [refs, starts]
endfunction

function! s:fence_end(marks) abort
  return '^\s*' . (a:marks[0] ==# '~' ? '\~' : '`') . '\{' . strlen(a:marks) . ',}\s*$'
endfunction

" Whether {line} opens a code block: the info of ``` holds no backtick.
function! s:is_fence(line) abort
  let m = matchlist(a:line, s:fence)
  return !empty(m) && (m[1][0] ==# '~' || stridx(m[2], '`') < 0)
endfunction

" Whether {line} starts a block that ends the paragraph above it.
function! s:starts_block(line) abort
  return a:line =~# s:heading || a:line =~# s:rule || a:line =~# s:quote
        \ || s:is_fence(a:line)
        \ || a:line =~# '^\s*\%([-*+]\|1[.)]\)\s\+\S'
        \ || a:line =~# '^ \{0,3}<!--'
endfunction

function! s:is_table(lines, i) abort
  return a:i + 1 < len(a:lines) && stridx(a:lines[a:i], '|') >= 0
        \ && a:lines[a:i + 1] =~# '[|:]' && a:lines[a:i + 1] =~# s:delimiter
        \ && len(s:cells(a:lines[a:i])) == len(s:cells(a:lines[a:i + 1]))
endfunction

" Render {lines}, whose line numbers are {nums}. {tight}: no blank line
" between two blocks when the source has none.
function! s:blocks(lines, nums, width, tight, depth) abort
  let lines = a:lines
  let width = max([a:width, 6])
  let out = []
  let n = len(lines)
  let i = 0
  let gap = 0
  while i < n
    let line = lines[i]
    if line =~# '^\s*$'
      let gap = 1
      let i += 1
      continue
    endif
    let start = i
    let block = []

    if s:is_fence(line)
      let m = matchlist(line, s:fence)
      let end = match(lines, s:fence_end(m[1]), i + 1)
      let i = end < 0 ? n : end + 1
      let last = end < 0 ? n - 1 : end - 1
      let body = last > start ? lines[start + 1 : last] : []
      let indent = s:indent(line)
      if indent > 0
        call map(body, 'substitute(v:val, "^ \\{0," . indent . "}", "", "")')
      endif
      let label = matchstr(substitute(m[2], '^{\s*\.\?', '', ''), '^[^ ,{}]*')
      let block = s:code(body, last > start ? a:nums[start + 1 : last] : [],
            \ label, width, a:nums[start], a:nums[i - 1])

    elseif s:indent(line) >= 4
      while i < n && (s:indent(lines[i]) >= 4 || lines[i] =~# '^\s*$')
        let i += 1
      endwhile
      let last = i - 1
      while lines[last] =~# '^\s*$'
        let last -= 1
      endwhile
      let block = s:code(map(lines[start : last], 'strpart(v:val, 4)'),
            \ a:nums[start : last], '', width, a:nums[start], a:nums[last])
      let i = last + 1

    elseif line =~# s:heading
      let m = matchlist(line, s:heading)
      let block = s:title(m[2], strlen(m[1]), width, [a:nums[i]])
      let i += 1

    elseif line =~# s:rule
      let block = [[repeat('-', width), [['Rule', 0, width, '']], a:nums[i], '']]
      let i += 1

    elseif line =~# s:quote && a:depth < s:max_depth
      while i < n && (lines[i] =~# s:quote
            \ || (lines[i] !~# '^\s*$' && lines[i - 1] !~# '^\s*>\?\s*$' && !s:starts_block(lines[i])))
        let i += 1
      endwhile
      let block = s:quoted(map(lines[start : i - 1], 'substitute(v:val, s:quote, "", "")'),
            \ a:nums[start : i - 1], width, a:depth)

    elseif line =~# s:item && a:depth < s:max_depth
      let [block, i] = s:list(lines, a:nums, i, width, a:depth)

    elseif s:is_table(lines, i)
      let i += 2
      while i < n && lines[i] !~# '^\s*$' && !s:starts_block(lines[i])
        let i += 1
      endwhile
      let block = s:table(lines[start : i - 1], a:nums[start : i - 1], width)

    elseif line =~# s:definition
      let i += 1
      let gap = 1
      continue

    elseif line =~? '^ \{0,3}<\%(!--\|script\>\|style\>\)'
      " Nothing to show, but text may follow the end of a comment.
      let tag = matchstr(line, '^\s*<\zs\%(!--\|\a\+\)')
      let close = tag ==# '!--' ? '-->' : '\c</' . tag . '\s*>'
      let end = match(lines, close, i)
      if end < 0
        let i = n
      else
        let rest = strpart(lines[end], matchend(lines[end], close))
        let i = end + 1
        if rest =~# '\S'
          let block = s:paragraph(rest, width, '', [a:nums[end]])
        endif
      endif

    elseif line =~? '^ \{0,3}<h[1-6]\>[^>]*>.*</h[1-6]>\s*$'
      let m = matchlist(line, '\c^\s*<h\([1-6]\)\>[^>]*>\(.*\)</h[1-6]>\s*$')
      let block = s:title(m[2], str2nr(m[1]), width, [a:nums[i]])
      let i += 1

    else
      let level = 0
      let i += 1
      while i < n && lines[i] !~# '^\s*$'
        if lines[i] =~# s:setext
          let level = lines[i] =~# '=' ? 1 : 2
          break
        endif
        if s:starts_block(lines[i]) || s:is_table(lines, i)
          break
        endif
        let i += 1
      endwhile
      let text = join(map(lines[start : i - 1], 'substitute(v:val, "^\\s\\+", "", "")'), "\n")
      let nums = a:nums[start : i - 1]
      if level
        let i += 1
        let block = s:title(text, level, width, nums)
      else
        let block = s:paragraph(text, width, '', nums)
      endif
    endif

    if !empty(block)
      if !empty(out) && (gap || !a:tight)
        call add(out, s:blank(out[-1][2]))
      endif
      call extend(out, block)
      let gap = 0
    endif
  endwhile
  return out
endfunction

" H1 in a box, H2 centered in a line, the others underlined or bare.
function! s:title(text, level, width, nums) abort
  let group = 'H' . a:level
  let room = a:level == 1 ? a:width - 4 : a:level == 2 ? a:width - 8 : a:width
  let lines = s:paragraph(substitute(a:text, '\s\+$', '', ''), max([room, 4]), group, a:nums)
  if empty(lines)
    return []
  endif
  let slug = markmywords#render#slug(join(map(copy(lines), 'v:val[0]'), ' '))
  let src = a:nums[0]
  if a:level == 1
    let edge = '+' . repeat('-', a:width - 2) . '+'
    let out = [[edge, [['Border', 0, a:width, '']], src, '']]
    for line in lines
      let item = s:center(line, a:width - 4)
      let item[0] = s:pad(item[0], a:width - 4)
      call add(out, s:boxed(item, ' |'))
    endfor
    call add(out, [edge, [['Border', 0, a:width, '']], lines[-1][2], ''])
  elseif a:level == 2 && len(lines) == 1
    let left = (a:width - s:width(lines[0][0]) - 2) / 2
    let right = a:width - s:width(lines[0][0]) - 2 - left
    let item = s:prefix(lines[0], repeat('=', left) . ' ', 'Border')
    call add(item[1], ['Border', strlen(item[0]) + 1, right, ''])
    let item[0] .= ' ' . repeat('=', right)
    let out = [item]
  elseif a:level == 2
    let out = map(lines, 's:center(v:val, a:width)')
    call add(out, [repeat('=', a:width), [['Border', 0, a:width, '']], out[-1][2], ''])
  else
    let out = lines
    if a:level < 5
      let size = max(map(copy(lines), 's:width(v:val[0])'))
      call add(out, [repeat(a:level == 3 ? '-' : '.', size),
            \ [['Border', 0, size, '']], out[-1][2], ''])
    endif
  endif
  let out[0][3] = slug
  return out
endfunction

" {item} between '| ' and {right}.
function! s:boxed(item, right) abort
  let item = s:prefix(a:item, '| ', 'Border')
  call add(item[1], ['Border', strlen(item[0]), strlen(a:right), ''])
  let item[0] .= a:right
  return item
endfunction

" A box around {lines}. A line too long for it goes on below, after a '\'.
function! s:code(lines, nums, label, width, first, last) abort
  let inner = max([a:width - 4, 2])
  let label = a:label ==# '' ? '' : s:chop(a:label, max([a:width - 6, 1]))[0]
  let top = label ==# '' ? '+' : '+- ' . label . ' '
  let top .= repeat('-', a:width - 1 - s:width(top)) . '+'
  let spans = [['Border', 0, strlen(top), '']]
  if label !=# ''
    let spans = [['Border', 0, 2, ''], ['CodeLabel', 3, strlen(label), ''],
          \ ['Border', 4 + strlen(label), strlen(top) - 4 - strlen(label), '']]
  endif
  let out = [[top, spans, a:first, '']]
  let i = 0
  for line in a:lines
    let pieces = s:chop(line, inner)
    let left = len(pieces)
    for piece in pieces
      let left -= 1
      let item = [s:pad(piece, inner), piece ==# '' ? [] : [['Code', 0, strlen(piece), '']],
            \ a:nums[i], '']
      call add(out, s:boxed(item, left ? ' \' : ' |'))
    endfor
    let i += 1
  endfor
  return add(out, ['+' . repeat('-', a:width - 2) . '+', [['Border', 0, a:width, '']], a:last, ''])
endfunction

function! s:quoted(lines, nums, width, depth) abort
  let out = []
  let lines = a:lines
  let nums = a:nums
  " GitHub alerts: > [!NOTE]
  let alert = matchstr(lines[0], '^\s*\[!\zs\a\+\ze\]\s*$')
  if alert !=# ''
    call add(out, [toupper(alert), [['Alert', 0, strlen(alert), '']], nums[0], ''])
    let lines = lines[1 :]
    let nums = nums[1 :]
  endif
  if !empty(lines)
    call extend(out, s:blocks(lines, nums, a:width - 2, 0, a:depth + 1))
  endif
  return map(out, 's:prefix(v:val, "| ", "Quote")')
endfunction

" The list that starts at {i}: [rendered lines, index of the next line].
function! s:list(lines, nums, i, width, depth) abort
  let n = len(a:lines)
  let i = a:i
  let first = matchlist(a:lines[i], s:item)
  let kind = first[2][-1:]
  let items = []
  let loose = 0
  while i < n
    let m = matchlist(a:lines[i], s:item)
    if empty(m) || m[2][-1:] !=# kind || a:lines[i] =~# s:rule
          \ || (!empty(items) && strlen(m[1]) >= 4 && strlen(m[1]) > strlen(first[1]) + 3)
      break
    endif
    let indent = strlen(m[1])
    let spaces = strlen(m[3])
    let inside = indent + strlen(m[2]) + (spaces >= 1 && spaces <= 4 ? spaces : 1)
    let body = [strpart(a:lines[i], inside)]
    let nums = [a:nums[i]]
    let i += 1
    while i < n
      let line = a:lines[i]
      if line =~# '^\s*$'
        let next = match(a:lines, '\S', i)
        if next < 0 || !(s:indent(a:lines[next]) >= inside
              \ || (s:indent(a:lines[next]) > indent && a:lines[next] =~# s:item))
          break
        endif
        while i < next
          call add(body, '')
          call add(nums, a:nums[i])
          let i += 1
        endwhile
        continue
      endif
      let in = s:indent(line)
      if in >= inside
        call add(body, strpart(line, inside))
      elseif in > indent && line =~# s:item
        " Not indented enough for the standard, but meant as a sub-list.
        call add(body, strpart(line, in))
      elseif line =~# s:item || body[-1] =~# '^\s*$' || s:starts_block(line)
        break
      else
        call add(body, strpart(line, in))
      endif
      call add(nums, a:nums[i])
      let i += 1
    endwhile
    call add(items, [body, nums])
    let next = match(a:lines, '\S', i)
    if next > i && a:lines[next] =~# s:item
          \ && matchlist(a:lines[next], s:item)[2][-1:] ==# kind
      let loose = 1
      let i = next
    endif
  endwhile

  let out = []
  let number = kind =~# '[.)]' ? str2nr(first[2]) : -1
  let size = strlen(number + len(items) - 1)
  for [body, nums] in items
    if number >= 0
      let mark = printf('%' . size . 'd%s ', number, kind)
      let number += 1
    else
      let mark = ['*', '-', '+'][a:depth % 3] . ' '
    endif
    let group = 'Bullet'
    let box = matchstr(body[0], '^\s*\[[ xX]\]\ze\%(\s\|$\)')
    if box !=# ''
      let mark = (number >= 0 ? mark : '') . (box =~? 'x' ? '[x] ' : '[ ] ')
      let group = box =~? 'x' ? 'Done' : 'Todo'
      let body[0] = substitute(strpart(body[0], strlen(box)), '^\s\+', '', '')
    endif
    let block = s:blocks(body, nums, a:width - strlen(mark), 1, a:depth + 1)
    if empty(block)
      let block = [s:blank(nums[0])]
    endif
    if loose && !empty(out)
      call add(out, s:blank(out[-1][2]))
    endif
    let blanks = repeat(' ', strlen(mark))
    call add(out, s:prefix(block[0], mark, group))
    call extend(out, map(block[1 :], 's:prefix(v:val, blanks, "")'))
  endfor
  return [out, i]
endfunction

" ------------------------------------------------------------------ tables

function! s:cells(line) abort
  let line = substitute(a:line, '^\s*|\?\|\\\@<!|\?\s*$', '', 'g')
  return map(split(line, '\\\@<!|', 1),
        \ 'substitute(substitute(v:val, "^\\s\\+\\|\\s\\+$", "", "g"), "\\\\|", "|", "g")')
endfunction

function! s:table(lines, nums, width) abort
  let align = map(s:cells(a:lines[1]),
        \ 'v:val =~# "^:.*:$" ? "c" : v:val =~# ":$" ? "r" : "l"')
  let count_ = len(align)
  let rows = []
  let sizes = repeat([1], count_)
  let i = 0
  for line in a:lines
    if i != 1
      let cells = s:cells(line)[0 : count_ - 1]
      call extend(cells, repeat([''], count_ - len(cells)))
      let group = i == 0 ? 'TableHead' : ''
      call add(rows, [map(cells, 's:inline(v:val, group, "", 0)'), a:nums[i]])
      for c in range(count_)
        for item in s:wrap(cells[c], 9999)
          let sizes[c] = max([sizes[c], s:width(item[0])])
        endfor
      endfor
    endif
    let i += 1
  endfor

  " Too wide: take from the widest columns first.
  let room = max([a:width - 3 * count_ - 1, 3 * count_])
  let extra = eval(join(sizes, '+')) - room
  while extra > 0
    let widest = max(sizes)
    let c = index(sizes, widest)
    let second = max(filter(copy(sizes), 'v:val < widest') + [3])
    let cut = min([extra, max([widest - second, 1])])
    let same = len(filter(copy(sizes), 'v:val == widest'))
    if same > 1
      let cut = min([cut, max([extra / same, 1])])
    endif
    let sizes[c] -= cut
    let extra -= cut
  endwhile

  let wrapped = map(copy(rows),
        \ '[map(copy(v:val[0]), "s:wrap(v:val, sizes[v:key])"), v:val[1]]')
  let tall = 0
  for [cells, src] in wrapped[1 :]
    let tall = tall || max(map(copy(cells), 'len(v:val)')) > 1
  endfor
  let line = '+' . join(map(copy(sizes), 'repeat("-", v:val + 2)'), '+') . '+'
  let border = [['Border', 0, strlen(line), '']]
  let out = [[line, border, wrapped[0][1], '']]
  let r = 0
  for [cells, src] in wrapped
    for l in range(max([1, max(map(copy(cells), 'len(v:val)'))]))
      let row = ['', [], src, '']
      for c in range(count_)
        let cell = l < len(cells[c]) ? cells[c][l] : ['', [], 0, '']
        let free = sizes[c] - s:width(cell[0])
        let left = align[c] ==# 'r' ? free : align[c] ==# 'c' ? free / 2 : 0
        let start = strlen(row[0])
        let cell = s:prefix(cell, repeat(' ', left), '')
        let cell = s:prefix(cell, '| ', 'Border')
        for span in cell[1]
          call add(row[1], [span[0], span[1] + start, span[2], span[3]])
        endfor
        let row[0] .= cell[0] . repeat(' ', free - left + 1)
      endfor
      call add(row[1], ['Border', strlen(row[0]), 1, ''])
      let row[0] .= '|'
      call add(out, row)
    endfor
    if r == 0
      call add(out, [tr(line, '-', '='), border, src, ''])
    elseif tall && r < len(wrapped) - 1
      call add(out, [line, border, src, ''])
    endif
    let r += 1
  endfor
  if r > 1
    call add(out, [line, border, wrapped[-1][1], ''])
  endif
  return out
endfunction

" ------------------------------------------------------------------ inline

" The lines of a paragraph; {nums} are the source lines of {text}.
function! s:paragraph(text, width, group, nums) abort
  let key = a:width . '|' . a:group . '|' . a:text
  if !has_key(s:cache, key)
    let s:cache[key] = s:wrap(s:inline(a:text, a:group, '', 0), a:width)
  endif
  let last = len(a:nums) - 1
  return map(copy(s:cache[key]),
        \ '[v:val[0], copy(v:val[1]), a:nums[v:val[2] < last ? v:val[2] : last], ""]')
endfunction

let s:special = '[\\`*_~!<&[]\|https\?://\| \{2,}\n'
let s:entities = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': '''',
      \ 'nbsp': ' ', 'copy': '(c)', 'reg': '(R)', 'trade': '(TM)', 'hellip': '...',
      \ 'mdash': '--', 'ndash': '-', 'bull': '*', 'middot': '.', 'times': 'x',
      \ 'rarr': '->', 'larr': '<-', 'laquo': '<<', 'raquo': '>>',
      \ 'lsquo': '''', 'rsquo': '''', 'ldquo': '"', 'rdquo': '"'}
let s:tags = {'b': 'Bold', 'strong': 'Bold', 'i': 'Italic', 'em': 'Italic',
      \ 'code': 'Code', 'kbd': 'Code', 'samp': 'Code', 'tt': 'Code',
      \ 's': 'Strike', 'del': 'Strike'}

" Split {text} into chunks [text, group, url]. In the text of the chunks,
" "\n" is a line end of the source (a space), "\r" a line break to keep.
function! s:inline(text, group, url, depth) abort
  let text = a:text
  if a:depth > s:max_depth
    return [[text, a:group, a:url]]
  endif
  let out = []
  let plain = ''
  let pos = 0
  let size = strlen(text)
  while pos < size
    let p = match(text, s:special, pos)
    if p < 0
      let plain .= strpart(text, pos)
      break
    endif
    let plain .= strpart(text, pos, p - pos)
    let c = text[p]
    let next = text[p + 1]
    let chunks = []
    let literal = c
    let pos = p + 1

    if c ==# ' '
      let literal = "\r\n"
      let pos = matchend(text, '\n', p)
    elseif c ==# '\'
      if next ==# "\n"
        let literal = "\r\n"
        let pos = p + 2
      elseif next =~# '[!-/:-@[-`{-~]'
        let literal = next
        let pos = p + 2
      endif
    elseif c ==# '`'
      let span = s:code_span(text, p)
      if empty(span)
        let literal = matchstr(text, '`\+', p)
        let pos = p + strlen(literal)
      else
        let code = strpart(text, span[0], span[1] - span[0])
        if code =~# '^[ \n].*\S.*[ \n]$'
          let code = code[1 : -2]
        endif
        let chunks = [[code, s:combine(a:group, 'Code'), a:url]]
        let pos = span[2]
      endif
    elseif c ==# '*' || c ==# '_'
      let run = strlen(matchstr(text, (c ==# '*' ? '\*' : '_') . '\+', p))
      let literal = repeat(c, run)
      let pos = p + run
      if run <= 3 && pos < size && text[pos] !~# '[ \n]'
            \ && !(c ==# '_' && p > 0 && s:is_word(text[p - 1]))
        let end = s:closing(text, pos, c, run)
        if end > 0
          let group = s:combine(a:group, ['Italic', 'Bold', 'BoldItalic'][run - 1])
          let chunks = s:inline(strpart(text, pos, end - pos), group, a:url, a:depth + 1)
          let pos = end + run
        endif
      endif
    elseif c ==# '~'
      if next ==# '~' && text[p + 2] =~# '[^ ~\n]'
        let end = stridx(text, '~~', p + 2)
        if end > 0
          " Vim 8.0 cannot strike text through: keep a mark.
          let chunks = s:inline('\~' . strpart(text, p + 2, end - p - 2) . '\~',
                \ s:combine(a:group, 'Strike'), a:url, a:depth + 1)
          let pos = end + 2
        endif
      endif
    elseif c ==# '&'
      let m = matchlist(strpart(text, p, 12), '^&\(#\d\+\|#[xX]\x\+\|\a\+\);')
      if !empty(m)
        if m[1][0] ==# '#'
          let nr = m[1][1] ==? 'x' ? str2nr(m[1][2 :], 16) : str2nr(m[1][1 :])
          let char = nr >= 32 && nr < 0x110000 ? nr2char(nr) : ''
        else
          let char = get(s:entities, m[1], m[0])
        endif
        let literal = char
        let pos = p + strlen(m[0])
      endif
    elseif c ==# '<'
      let [chunks, literal, pos] = s:html(text, p, a:group, a:url, a:depth)
    elseif c ==# 'h'
      let link = matchstr(text, '[^ \n<>"`]\+', p)
      let link = substitute(link, '[].,;:!?''*_~]\+$', '', '')
      if link =~# ')$' && stridx(link, '(') < 0
        let link = substitute(link, ')\+$', '', '')
      endif
      let pos = p + strlen(link)
      let chunks = [[link, a:url ==# '' ? 'Link' : a:group, a:url ==# '' ? link : a:url]]
    elseif c ==# '[' || next ==# '['
      let image = c ==# '!'
      let link = s:link(text, image ? p + 1 : p)
      if !empty(link)
        let [label, url, pos] = link
        if image
          let chunks = s:image(label, a:url ==# '' ? url : a:url)
        elseif a:url !=# ''
          let chunks = s:inline(label, a:group, a:url, a:depth + 1)
        else
          let chunks = s:inline(label, 'Link', url, a:depth + 1)
          if s:show_urls && url !~# '^#' && url !=# '' && url !=# label
            call add(chunks, [' <' . url . '>', 'Url', url])
          endif
        endif
      endif
    endif

    if empty(chunks)
      let plain .= literal
    else
      if plain !=# ''
        call add(out, [plain, a:group, a:url])
        let plain = ''
      endif
      call extend(out, chunks)
    endif
  endwhile
  if plain !=# ''
    call add(out, [plain, a:group, a:url])
  endif
  return out
endfunction

function! s:is_word(char) abort
  return a:char =~# '\w' || char2nr(a:char) >= 128
endfunction

" The group of {new} inside {old}: headings and links keep their look.
function! s:combine(old, new) abort
  if a:old ==# '' || a:old ==# 'TableHead'
    return a:new
  endif
  if (a:old ==# 'Bold' && a:new ==# 'Italic') || (a:old ==# 'Italic' && a:new ==# 'Bold')
    return 'BoldItalic'
  endif
  return a:old =~# '^\%(Bold\|Italic\)$' ? a:new : a:old
endfunction

" The code span at {p}: [start, end, position after it], [] if not closed.
function! s:code_span(text, p) abort
  let run = strlen(matchstr(a:text, '`\+', a:p))
  let q = match(a:text, '`\+', a:p + run)
  while q >= 0
    let n = strlen(matchstr(a:text, '`\+', q))
    if n == run
      return [a:p + run, q, q + n]
    endif
    let q = match(a:text, '`\+', q + n)
  endwhile
  return []
endfunction

" Where the {n} characters {c} that close an emphasis are, from {from}.
function! s:closing(text, from, c, n) abort
  let q = match(a:text, '[\\`' . a:c . ']', a:from)
  while q >= 0
    let char = a:text[q]
    if char ==# '\'
      let after = q + 2
    elseif char ==# '`'
      let span = s:code_span(a:text, q)
      let after = empty(span) ? q + strlen(matchstr(a:text, '`\+', q)) : span[2]
    else
      let run = strlen(matchstr(a:text, (a:c ==# '*' ? '\*' : '_') . '\+', q))
      let after = q + run
      if q > a:from && a:text[q - 1] !~# '[ \n]' && (run == a:n || run >= 3)
            \ && !(a:c ==# '_' && after < strlen(a:text) && s:is_word(a:text[after]))
        return after - a:n
      endif
    endif
    let q = match(a:text, '[\\`' . a:c . ']', after)
  endwhile
  return -1
endfunction

" The link whose '[' is at {p}: [label, url, position after it], or [].
function! s:link(text, p) abort
  let level = 0
  let q = a:p
  while q >= 0
    let char = a:text[q]
    let after = q + 1
    if char ==# '\'
      let after = q + 2
    elseif char ==# '`'
      let span = s:code_span(a:text, q)
      let after = empty(span) ? q + strlen(matchstr(a:text, '`\+', q)) : span[2]
    else
      let level += char ==# '[' ? 1 : -1
      if level == 0
        break
      endif
    endif
    let q = match(a:text, '[][\\`]', after)
  endwhile
  if q < 0
    return []
  endif
  let label = strpart(a:text, a:p + 1, q - a:p - 1)
  let rest = strpart(a:text, q + 1)
  if label =~# '^^[^ \n]\+$'
    return ['\[' . label[1 :] . '\]', '#', q + 1]
  endif
  let m = matchlist(rest, '^([ \n]*\(<[^>\n]*>\|[^ \n()]*\%(([^()\n]*)[^ \n()]*\)*\)'
        \ . '\%([ \n]\+\%("[^"]*"\|''[^'']*''\|([^)]*)\)\)\?[ \n]*)')
  if !empty(m)
    return [label, substitute(m[1], '^<\|>$', '', 'g'), q + 1 + strlen(m[0])]
  endif
  let m = matchlist(rest, '^\[\([^]]*\)\]')
  let key = tolower(substitute(empty(m) || m[1] ==# '' ? label : m[1], '\n', ' ', 'g'))
  if has_key(s:refs, key)
    return [label, s:refs[key], q + 1 + (empty(m) ? 0 : strlen(m[0]))]
  endif
  return []
endfunction

function! s:image(alt, url) abort
  let alt = a:alt ==# '' ? fnamemodify(a:url, ':t') : a:alt
  return [['[image: ' . substitute(alt, '[*`\\]', '', 'g') . ']', 'Image', a:url]]
endfunction

" What to show for the '<' at {p}: [chunks, plain text, position after it].
function! s:html(text, p, group, url, depth) abort
  let rest = strpart(a:text, a:p)
  let m = matchlist(rest, '^<\(\a[a-zA-Z0-9+.-]*:[^ \n<>]*\|[^ \n<>@]\+@[^ \n<>@]\+\)>')
  if !empty(m)
    let url = m[1] =~# '^\a[a-zA-Z0-9+.-]*:' ? m[1] : 'mailto:' . m[1]
    return [[[m[1], 'Link', url]], '', a:p + strlen(m[0])]
  endif
  let m = matchlist(rest, '\c^<br\s*/\?>\n\?')
  if !empty(m)
    return [[], m[0] =~# '\n' ? "\r\n" : "\r", a:p + strlen(m[0])]
  endif
  if rest =~# '^<!--'
    let end = stridx(rest, '-->')
    return end < 0 ? [[], '<', a:p + 1] : [[], '', a:p + end + 3]
  endif
  let m = matchlist(rest, '^<\(/\?\a[a-zA-Z0-9-]*\)\%([ \n/][^>]*\)\?>')
  if empty(m)
    return [[], '<', a:p + 1]
  endif
  let after = a:p + strlen(m[0])
  let tag = tolower(m[1])
  if tag ==# 'img'
    return [s:image(s:attribute(m[0], 'alt'),
          \ a:url ==# '' ? s:attribute(m[0], 'src') : a:url), '', after]
  endif
  if has_key(s:tags, tag) || tag ==# 'a'
    let end = match(a:text, '\c</' . tag . '\s*>', after)
    let href = tag ==# 'a' ? s:attribute(m[0], 'href') : a:url
    if end > after && (tag !=# 'a' || href !=# '')
      let group = tag ==# 'a' ? 'Link' : s:combine(a:group, s:tags[tag])
      let inner = strpart(a:text, after, end - after)
      return [s:inline(inner, group, href, a:depth + 1), '', matchend(a:text, '>', end)]
    endif
  endif
  " Any other tag is dropped, its text stays. Keep the count of lines.
  return [[], repeat("\n", len(split(m[0], '\n', 1)) - 1), after]
endfunction

function! s:attribute(tag, name) abort
  let m = matchlist(a:tag, '\c[ \n]' . a:name . '\s*=\s*\%("\([^"]*\)"\|''\([^'']*\)''\|\([^ >]*\)\)')
  return empty(m) ? '' : m[1] . m[2] . m[3]
endfunction

" ---------------------------------------------------------------- wrapping

" Fill lines of {width} cells with {chunks}. The third field of each line
" is the number of source lines before it.
function! s:wrap(chunks, width) abort
  let st = {'width': a:width, 'out': [], 'text': '', 'used': 0, 'spans': [], 'src': 0,
        \ 'word': [], 'size': 0, 'space': 0, 'wordsrc': 0}
  let src = 0
  let id = 0
  for [text, group, url] in a:chunks
    let id += 1
    for token in split(text, '[^ \n\r]\zs\ze[ \n\r]\|[ \n\r]\zs\ze[^ \n\r]')
      if token =~# '^[ \n\r]'
        call s:put_word(st)
        let st.space = 1
        for char in split(substitute(token, ' \+', '', 'g'), '\zs')
          if char ==# "\n"
            let src += 1
          elseif st.text !=# ''
            call s:put_line(st)
          endif
        endfor
      else
        if empty(st.word)
          let st.wordsrc = src
        endif
        call add(st.word, [token, group, url, id])
        let st.size += s:width(token)
      endif
    endfor
  endfor
  call s:put_word(st)
  if st.text !=# ''
    call s:put_line(st)
  endif
  return st.out
endfunction

function! s:put_line(st) abort
  let st = a:st
  call add(st.out, [st.text, map(st.spans, 'v:val[0:3]'), st.src, ''])
  let st.text = ''
  let st.used = 0
  let st.spans = []
endfunction

function! s:put_word(st) abort
  let st = a:st
  if empty(st.word)
    return
  endif
  let space = st.space && st.text !=# ''
  if st.text !=# '' && st.used + space + st.size > st.width
    call s:put_line(st)
    let space = 0
  endif
  if st.text ==# ''
    let st.src = st.wordsrc
  endif
  if space
    let st.text .= ' '
    let st.used += 1
  endif
  for [token, group, url, id] in st.word
    let pieces = st.used + s:width(token) <= st.width ? [token]
          \ : s:chop(token, st.width)
    for piece in pieces
      let size = s:width(piece)
      if st.used + size > st.width && st.text !=# ''
        call s:put_line(st)
        let st.src = st.wordsrc
      endif
      let start = strlen(st.text)
      let st.text .= piece
      let st.used += size
      if group !=# '' || url !=# ''
        " The words of a chunk make one span, spaces included.
        let last = empty(st.spans) ? [] : st.spans[-1]
        if !empty(last) && last[4] == id
          let last[2] = strlen(st.text) - last[1]
        else
          call add(st.spans, [group, start, strlen(piece), url, id])
        endif
      endif
    endfor
  endfor
  let st.word = []
  let st.size = 0
  let st.space = 0
endfunction

let &cpo = s:save_cpo
unlet s:save_cpo
