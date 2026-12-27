" markmywords.vim - read Markdown in a window next to the file
" Press md in a Markdown file: the reader opens in a vertical split.
" Requires: Vim 8.0 or later.
" License:  MIT (see LICENSE)

if exists('g:loaded_markmywords') || &compatible || v:version < 800
  finish
endif
let g:loaded_markmywords = 1

let s:save_cpo = &cpo
set cpo&vim

command! -bar -nargs=? -complete=customlist,s:complete MarkMyWords
      \ call markmywords#toggle(<q-args>)

function! s:complete(lead, line, pos) abort
  return filter(['right', 'left', 'below'], 'stridx(v:val, a:lead) == 0')
endfunction

nnoremap <silent> <Plug>(markmywords) :<C-u>call markmywords#ask()<CR>

" The key exists in Markdown files only: elsewhere, md still sets mark d.
augroup markmywords
  autocmd!
  autocmd FileType,BufEnter * call s:map()
augroup END

function! s:map() abort
  let types = get(g:, 'markmywords_filetypes', ['markdown', 'mdx', 'rmd', 'pandoc'])
  let key = &buftype ==# '' && index(types, &filetype) >= 0
        \ ? substitute(get(g:, 'markmywords_map', 'md'), '|', '<Bar>', 'g') : ''
  let old = get(b:, 'markmywords_key', '')
  if key ==# old
    return
  endif
  if old !=# '' && maparg(old, 'n') ==# '<Plug>(markmywords)'
    execute 'silent! nunmap <buffer> ' . old
  endif
  let b:markmywords_key = ''
  if key !=# '' && maparg(key, 'n') ==# '' && !hasmapto('<Plug>(markmywords)', 'n')
    execute 'nmap <buffer> <silent> ' . key . ' <Plug>(markmywords)'
    let b:markmywords_key = key
  endif
endfunction

" Options shown in vim-tuner (:Tuner). vim-tuner is not needed: this only
" fills a dictionary.
if !exists('g:tuner_registry')
  let g:tuner_registry = {}
endif
let g:tuner_registry['vim-mark-my-words'] = {
      \ 'description': 'Markdown reader: headings, lists, tables and code in ASCII, next to the file (md).',
      \ 'description_fr': 'Lecteur Markdown : titres, listes, tableaux et code en ASCII, a cote du fichier (md).',
      \ 'options': [
      \   {'name': 'markmywords_map', 'type': 'string', 'default': 'md',
      \    'description': 'The key that opens the reader, in Markdown files. Empty: no key.',
      \    'description_fr': 'La touche qui ouvre le lecteur, dans les fichiers Markdown. Vide : aucune.'},
      \   {'name': 'markmywords_ask', 'type': 'bool', 'default': 1,
      \    'description': 'The key asks where to open the reader. 0: it opens at once.',
      \    'description_fr': 'La touche demande ou ouvrir le lecteur. 0 : il s''ouvre tout de suite.'},
      \   {'name': 'markmywords_position', 'type': 'choice', 'choices': ['right', 'left', 'below'],
      \    'default': 'right', 'description': 'Where the reader opens (right and left: like :vsplit).',
      \    'description_fr': 'Ou s''ouvre le lecteur (right a droite, left a gauche, below dessous).'},
      \   {'name': 'markmywords_focus', 'type': 'bool', 'default': 0,
      \    'description': 'Go to the reader when it opens. 0: stay in the file.',
      \    'description_fr': 'Aller dans le lecteur quand il s''ouvre. 0 : rester dans le fichier.'},
      \   {'name': 'markmywords_sync', 'type': 'bool', 'default': 1,
      \    'description': 'The reader follows the cursor of the file.',
      \    'description_fr': 'Le lecteur suit le curseur du fichier.'},
      \   {'name': 'markmywords_width', 'type': 'number', 'default': 0,
      \    'on_change': 'markmywords#refresh',
      \    'description': 'Longest line of the reader, in columns. 0: the width of the window.',
      \    'description_fr': 'Ligne la plus longue du lecteur, en colonnes. 0 : la largeur de la fenetre.'},
      \   {'name': 'markmywords_urls', 'type': 'bool', 'default': 0,
      \    'on_change': 'markmywords#refresh',
      \    'description': 'Show the address of the links after their text.',
      \    'description_fr': 'Montrer l''adresse des liens apres leur texte.'},
      \   {'name': 'markmywords_browser', 'type': 'string', 'default': '',
      \    'description': 'Command that opens web links. Empty: the one of the system.',
      \    'description_fr': 'Commande qui ouvre les liens web. Vide : celle du systeme.'},
      \   {'name': 'markmywords_filetypes', 'type': 'expr',
      \    'default': ['markdown', 'mdx', 'rmd', 'pandoc'],
      \    'description': 'File types that have the key.',
      \    'description_fr': 'Types de fichiers qui ont la touche.'},
      \ ]}

let &cpo = s:save_cpo
unlet s:save_cpo
