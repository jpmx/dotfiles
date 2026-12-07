" Configuración de Vim
" Carga primero estos ajustes porque afectan las opciones que siguen.
set encoding=utf-8
set nocompatible

" Activa el soporte de true color cuando la terminal lo permite.
" En screen, los problemas de true color con BCE pueden distorsionar el fondo.
" Dentro de screen o tmux se usa la paleta de 256 colores
" de onedark.
if (has("termguicolors")) && &term !~# '^screen' && &term !~# '^tmux'
    set termguicolors
endif

" Desactiva Background Color Erase para evitar manchas en el fondo al
" desplazarte en terminales de 256 colores, screen o tmux.
if &term =~# '256color' || &term =~# '^screen' || &term =~# '^tmux'
    set t_ut=
endif

" Ajustes del editor
set nowrap        " muestra cada línea en un solo renglón
set autoindent    " aplica sangría automática
set expandtab     " inserta espacios al presionar Tab
set tabstop=4     " muestra cada tab con un ancho de cuatro espacios
set shiftwidth=4  " usa cuatro espacios por nivel de sangría
set shiftround    " ajusta la sangría con < y > a múltiplos de shiftwidth
set showmatch     " resalta el paréntesis correspondiente
set ignorecase    " busca sin distinguir mayúsculas y minúsculas
set smartcase     " distingue mayúsculas si el patrón incluye alguna
set smarttab      " aplica shiftwidth al usar Tab al inicio de la línea
set ruler         " muestra la fila y la columna del cursor
set backspace=indent,eol,start  " permite borrar sangría y saltos de línea con Backspace
set nobackup      " omite los archivos de respaldo
set noswapfile    " omite los archivos de swap
set nocursorline  " desactiva el resaltado de la línea del cursor
set background=dark
set signcolumn=yes

" Navegación y búsqueda
set hidden          " cambiar de buffer sin guardar
set incsearch       " búsqueda incremental
set wildmenu
set wildmode=longest:full,full
set laststatus=2    " mantiene visible la barra de airline
set scrolloff=3
set updatetime=300  " actualiza gitgutter después de 300 ms de inactividad
set noshowmode

" Inicializa vim-plug.
call plug#begin('~/.vim/plugged')
" Integración con Git
Plug 'airblade/vim-gitgutter'
Plug 'tpope/vim-fugitive'
" Barra de estado y temas
Plug 'vim-airline/vim-airline'
Plug 'vim-airline/vim-airline-themes'
" Navegación y herramientas
Plug 'ctrlpvim/ctrlp.vim'
Plug 'gcmt/taboo.vim'
Plug 'tpope/vim-eunuch'
Plug 'easymotion/vim-easymotion'
" Markdown
Plug 'preservim/vim-markdown'
" Tema de colores
Plug 'joshdick/onedark.vim'
" Elixir
Plug 'elixir-editors/vim-elixir'
call plug#end()

" Ajustes de Markdown
let g:vim_markdown_folding_disabled = 1
let g:vim_markdown_conceal = 0
let g:vim_markdown_conceal_code_blocks = 0
let g:vim_markdown_frontmatter = 1   " resalta el front matter de YAML en prompts y notas

" Para repos grandes
let g:ctrlp_user_command = ['.git', 'cd %s && git ls-files -co --exclude-standard']

" SQL
let g:sql_type_default = 'mysql'   " o 'pgsql'

" Activa el modo POSIX al resaltar scripts de shell.
let g:is_posix = 1

" Activa el resaltado de sintaxis y la detección del tipo de archivo.
syntax on
filetype plugin indent on

augroup vimrc_ft
  autocmd!
  autocmd FileType markdown,text setlocal wrap linebreak breakindent
  autocmd BufRead,BufNewFile *.prompt setlocal filetype=markdown
  autocmd FileType yaml setlocal shiftwidth=2 tabstop=2 softtabstop=2 expandtab indentkeys-=0#
  autocmd FileType elixir,eelixir setlocal shiftwidth=2 tabstop=2 softtabstop=2 expandtab
  autocmd FileType crontab setlocal backupcopy=yes nowritebackup
  autocmd FileType make setlocal noexpandtab
augroup END

" Aplica un fondo negro después de cargar el tema.
augroup MyOnedarkFix
  autocmd!
  autocmd ColorScheme onedark
        \  hi Normal       guibg=#000000 ctermbg=NONE
        \| hi SignColumn   guibg=#000000 ctermbg=NONE
        \| hi VertSplit    guibg=#000000 ctermbg=NONE
augroup END
colorscheme onedark

" Ajustes por tipo de archivo
autocmd FileType make setlocal noexpandtab

