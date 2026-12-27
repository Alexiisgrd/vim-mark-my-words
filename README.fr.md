# vim-mark-my-words

[English](README.md) | Français

**Lire du Markdown dans Vim.** Pressez `md` dans un fichier Markdown : un
lecteur s'ouvre à côté, comme un `:vsplit`, avec les titres, les listes, les
tableaux et les blocs de code mis en page en ASCII simple. Pour tous les Vim
depuis 8.0.

![lire en écrivant](assets/demo.gif)

- **À jour pendant que vous tapez** : le lecteur suit vos changements et votre
  curseur.
- **À la taille de la fenêtre** : le texte, les listes et les cellules des
  tableaux sont repliés à la largeur du lecteur, et refaits quand elle change.
- **Les liens marchent** : `<CR>` sur un lien va au titre, ouvre le fichier, ou
  lance le navigateur. Ailleurs, `<CR>` va à cette ligne du fichier.
- **Seulement du Vim script** : aucun programme à installer, pas de navigateur,
  pas de serveur.
- **Aucune couleur à lui** : les couleurs sont celles de votre thème.
- **Marche avec [vim-tuner](https://github.com/Alexiisgrd/vim-tuner)** : les
  options sont dans `:Tuner`. Il n'est pas nécessaire.
- Boîtes et lignes en **ASCII simple** : rien ne casse, même sur un vieux
  terminal.
- Testé sur Vim 8.0.0000 et sur Vim 9.

L'affichage s'inspire de [MarkLn](https://github.com/xqtr/markln), un éditeur
Markdown pour le terminal.

## Captures d'écran

![le lecteur à côté du fichier](assets/reader.png)

| `md` demande où l'ouvrir | Les options dans vim-tuner |
| --- | --- |
| ![la question](assets/menu.png) | ![tuner](assets/tuner.png) |

Vim 8.0.0000 sans aucun thème :

![Vim 8.0](assets/vim80.png)

## Installation

Le dépôt suit l'organisation habituelle des plugins : toutes les méthodes
conviennent.

### [Pathogen](https://github.com/tpope/vim-pathogen)

```sh
cd ~/.vim/bundle
git clone https://github.com/Alexiisgrd/vim-mark-my-words.git
```

Lancez ensuite `:Helptags` une fois pour créer les index de l'aide.

### Paquets natifs de Vim 8

Aucun gestionnaire de plugins n'est nécessaire (voir `:help packages`) :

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

Puis `:PlugInstall`.

### [Vundle](https://github.com/VundleVim/Vundle.vim)

```vim
Plugin 'Alexiisgrd/vim-mark-my-words'
```

Puis `:PluginInstall`.

### [minpac](https://github.com/k-takata/minpac)

```vim
call minpac#add('Alexiisgrd/vim-mark-my-words')
```

Puis `:call minpac#update()`.

### [dein.vim](https://github.com/Shougo/dein.vim)

```vim
call dein#add('Alexiisgrd/vim-mark-my-words')
```

Puis `:call dein#install()`.

### À la main

Copiez `plugin/`, `autoload/` et `doc/` dans `~/.vim/` (ou `vimfiles\` sous
Windows), puis lancez `:helptags ~/.vim/doc`.

Votre vimrc a besoin de `filetype on` ou `filetype plugin on` (la plupart l'ont
déjà).

## Utilisation

| Touche ou commande | Action |
| --- | --- |
| `md` | dans un fichier Markdown : demander où ouvrir le lecteur, ou le fermer |
| `:MarkMyWords` | ouvrir le lecteur sans demander, ou le fermer |
| `:MarkMyWords left` | pareil, à gauche (`right`, `left`, `below`) |

Dans la boîte, `<CR>` ouvre le lecteur dans une fenêtre verticale à droite, `j`
et `k` choisissent une autre place, `<Esc>` annule.

`md` n'est pris que dans les fichiers Markdown. Là, il remplace la commande qui
pose la marque `d` ; partout ailleurs, `md` la pose toujours.

| Touche, dans le lecteur | Action |
| --- | --- |
| `<CR>` | suivre le lien, ou aller à cette ligne du fichier |
| `]]` `[[` | titre suivant, précédent |
| `q` `md` | fermer le lecteur |

Il y a un seul lecteur par page d'onglets : il montre le fichier Markdown où
vous êtes, et se ferme quand vous quittez ce fichier.

## Configuration

Les valeurs par défaut :

```vim
let g:markmywords_map = 'md'            " la touche, '' pour aucune
let g:markmywords_ask = 1               " 0 : ouvrir sans poser la question
let g:markmywords_position = 'right'    " ou 'left', 'below'
let g:markmywords_focus = 0             " 1 : aller dans le lecteur à l'ouverture
let g:markmywords_sync = 1              " 0 : ne pas suivre le curseur
let g:markmywords_width = 0             " ligne la plus longue, 0 : la fenêtre
let g:markmywords_urls = 0              " 1 : montrer l'adresse des liens
let g:markmywords_browser = ''          " commande qui ouvre les liens web
let g:markmywords_filetypes = ['markdown', 'mdx', 'rmd', 'pandoc']
```

Pour choisir votre propre touche partout :

```vim
nmap <Leader>m <Plug>(markmywords)
```

Les groupes de coloration et les limites sont dans `:help markmywords@fr`.

## Lancer les tests

```sh
test/run.sh                 # avec le vim de votre PATH
test/run.sh /path/to/vim    # avec un autre Vim, par exemple un Vim 8.0.0000
```

## Licence

MIT, voir [LICENSE](LICENSE).
