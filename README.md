# vim-mark-my-words

English | [French](README.fr.md)

**Read Markdown inside Vim.** Press `md` in a Markdown file: a reader opens
next to it, like a `:vsplit`, with the headings, lists, tables and code blocks
laid out in plain ASCII. For every Vim from 8.0 on.

![reading while writing](assets/demo.gif)

- **Up to date as you type**: the reader follows your changes and your cursor.
- **Fits the window**: text, list items and table cells are wrapped to the
  width of the reader, and laid out again when it changes.
- **Links work**: `<CR>` on a link goes to the heading, opens the file, or
  starts the browser. `<CR>` elsewhere goes to that line of the file.
- **Only Vim script**: no program to install, no browser, no server.
- **No color of its own**: the colors are those of your color scheme.
- **Works with [vim-tuner](https://github.com/Alexiisgrd/vim-tuner)**: the
  options show up in `:Tuner`. It is not needed.
- **Plain ASCII** boxes and lines: nothing breaks, even on an old terminal.
- Tested on Vim 8.0.0000 and on Vim 9.

The display is inspired by [MarkLn](https://github.com/xqtr/markln), a Markdown
editor for the terminal.

## Screenshots

![the reader next to the file](assets/reader.png)

| `md` asks where to open it | The options in vim-tuner |
| --- | --- |
| ![the question](assets/menu.png) | ![tuner](assets/tuner.png) |

Vim 8.0.0000 without any color scheme:

![Vim 8.0](assets/vim80.png)

## Installation

The repository follows the standard plugin layout, so any method works.

### [Pathogen](https://github.com/tpope/vim-pathogen)

```sh
cd ~/.vim/bundle
git clone https://github.com/Alexiisgrd/vim-mark-my-words.git
```

Then run `:Helptags` once to build the help tags.

### Vim 8 native packages

No plugin manager needed (see `:help packages`):

```sh
mkdir -p ~/.vim/pack/plugins/start
cd ~/.vim/pack/plugins/start
git clone https://github.com/Alexiisgrd/vim-mark-my-words.git
vim -u NONE -c 'helptags vim-mark-my-words/doc' -c q
```

### [vim-plug](https://github.com/junegunn/vim-plug)

```vim
Plug 'Alexiisgrd/vim-mark-my-words'
```

Then `:PlugInstall`.

### [Vundle](https://github.com/VundleVim/Vundle.vim)

```vim
Plugin 'Alexiisgrd/vim-mark-my-words'
```

Then `:PluginInstall`.

### [minpac](https://github.com/k-takata/minpac)

```vim
call minpac#add('Alexiisgrd/vim-mark-my-words')
```

Then `:call minpac#update()`.

### [dein.vim](https://github.com/Shougo/dein.vim)

```vim
call dein#add('Alexiisgrd/vim-mark-my-words')
```

Then `:call dein#install()`.

### Manually

Copy `plugin/`, `autoload/` and `doc/` into `~/.vim/` (or `vimfiles\` on
Windows), then run `:helptags ~/.vim/doc`.

Your vimrc needs `filetype on` or `filetype plugin on` (most vimrc files have
it already).

## Usage

| Key or command | Action |
| --- | --- |
| `md` | in a Markdown file: ask where to open the reader, or close it |
| `:MarkMyWords` | open the reader without asking, or close it |
| `:MarkMyWords left` | the same, on the left (`right`, `left`, `below`) |

In the box, `<CR>` opens the reader in a vertical split on the right, `j` and
`k` choose another place, `<Esc>` cancels.

`md` is mapped in Markdown files only. There, it replaces the command that sets
the mark `d`; everywhere else, `md` still sets it.

| Key, in the reader | Action |
| --- | --- |
| `<CR>` | follow the link, or go to this line of the file |
| `]]` `[[` | next, previous heading |
| `q` `md` | close the reader |

There is one reader in a tab page: it shows the Markdown file you are in, and
closes when you quit that file.

## Configuration

These are the defaults:

```vim
let g:markmywords_map = 'md'            " the key, '' for none
let g:markmywords_ask = 1               " 0: open at once, without the question
let g:markmywords_position = 'right'    " or 'left', 'below'
let g:markmywords_focus = 0             " 1: go to the reader when it opens
let g:markmywords_sync = 1              " 0: do not follow the cursor
let g:markmywords_width = 0             " longest line, 0: the whole window
let g:markmywords_urls = 0              " 1: show the address of the links
let g:markmywords_browser = ''          " command that opens web links
let g:markmywords_filetypes = ['markdown', 'mdx', 'rmd', 'pandoc']
```

To choose your own key everywhere:

```vim
nmap <Leader>m <Plug>(markmywords)
```

The highlight groups and the limits are in `:help markmywords`.

## Running the tests

```sh
test/run.sh                 # with the vim in your PATH
test/run.sh /path/to/vim    # with another Vim, e.g. a Vim 8.0.0000 build
```

## License

MIT, see [LICENSE](LICENSE).
