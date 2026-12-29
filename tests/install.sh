#!/usr/bin/env bash
# Prueba el instalador en directorios HOME temporales con un historial real de Git.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fixture=$tmp/repo
mkdir -p "$fixture" "$tmp/bin"
mkdir -p "$fixture/packages"
cp -R packages/install packages/codex "$fixture/packages/"
cp install bashrc bash_common bash_profile gitconfig gitignore_global vimrc inputrc tmux.conf dir_colors screenrc "$fixture/"
# La migración SSH tiene su propia suite. Esta prueba evita la red y el modo interactivo de
# Vim.
printf '#!/bin/sh\nexit 0\n' > "$fixture/install_ssh"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/curl"
cp "$tmp/bin/curl" "$tmp/bin/vim"
cat > "$tmp/bin/uname" <<'UNAME'
#!/bin/sh
echo "$TEST_OS"
UNAME
chmod +x "$fixture/install_ssh" "$tmp/bin/"*
export PATH="$tmp/bin:$PATH" GIT_CONFIG_NOSYSTEM=1
unset CODEX_HOME
unset GIT_CONFIG_GLOBAL GIT_DIR GIT_WORK_TREE GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL XDG_STATE_HOME SSH_CONNECTION SSH_TTY
export HOME="$tmp/linux home" XDG_CONFIG_HOME="$tmp/xdg" TEST_OS=Linux
mkdir -p "$HOME/.dotfiles_backup"
cd "$fixture"
git init -q
commit_templates() {
  git add -- .
  git -c user.name=Tests -c user.email=tests@example.invalid -c commit.gpgSign=false commit -qm "$1"
}
installed() { /bin/bash ./install </dev/null; }
cp gitconfig "$tmp/current-gitconfig"
printf '[core]\n    filemode = true\n' > gitconfig
commit_templates 'plantilla anterior sin secciones de diff ni de merge'
legacy_revision=$(git rev-parse HEAD)
cp "$tmp/current-gitconfig" gitconfig
commit_templates inicio

# Conserva los archivos del usuario byte por byte, incluidos los datos de identidad, los
# symlinks y los respaldos anteriores.
printf 'conserva este bashrc\n' > "$HOME/.bashrc"
git config --global user.name 'Test Operator'
git config --global user.email operator@example.invalid
git config --global core.editor nano
cat > "$HOME/.bash_profile" <<'PROFILE'
export LOCATION=$(touch "$HOME/unexpected-execution")
PROFILE
printf 'export GIT_AUTHOR_NAME=operator\n' > "$HOME/.zprofile"
printf 'alias test-alias=true\n' > "$HOME/.bash_aliases"
printf 'respaldo anterior\n' > "$HOME/.dotfiles_backup/.bashrc"
ln -s missing-vimrc "$HOME/.vimrc"
for file in .bashrc .gitconfig .bash_profile .zprofile .bash_aliases; do cp "$HOME/$file" "$tmp/$file"; done
cp inputrc "$HOME/.inputrc"
cp inputrc "$tmp/inputrc-v1"
printf '\n# segunda revisión\n' >> inputrc
commit_templates segunda
installed
for file in .bashrc .gitconfig .bash_profile .zprofile .bash_aliases; do cmp "$HOME/$file" "$tmp/$file"; done
[[ ! -e $HOME/unexpected-execution && $(readlink "$HOME/.vimrc") == missing-vimrc ]]
# Las plantillas del shell también deben respetar el editor y los alias del usuario.
/bin/bash --noprofile --norc -ic 'OSTYPE=test; . "$1"; alias test-alias' bash "$fixture/bashrc" </dev/null > "$tmp/alias" 2>/dev/null
grep -Fq 'test-alias=' "$tmp/alias"
EDITOR=personal GIT_EDITOR=git-personal /bin/bash -c '
  __DF_BASHRC=true; __DF_PROFILE=true; . "$1"
  [[ $EDITOR == personal && $GIT_EDITOR == git-personal ]]
' bash "$fixture/bash_common" </dev/null
/bin/bash -c '
  unset GIT_EDITOR; __DF_BASHRC=true; __DF_PROFILE=true; . "$1"
  [[ $(git var GIT_EDITOR) == nano ]]
' bash "$fixture/bash_common" </dev/null
cmp inputrc "$HOME/.inputrc"
[[ $(cat "$HOME/.dotfiles_backup/.bashrc") == 'respaldo anterior' ]]
backups=("$HOME"/.dotfiles_backup/install.*)
[[ ${#backups[@]} == 1 ]]
cmp "$tmp/inputrc-v1" "${backups[0]}/.inputrc"
cp inputrc "$tmp/inputrc-v2"
printf '# tercera revisión\n' >> inputrc
commit_templates tercera
installed
installed
backups=("$HOME"/.dotfiles_backup/install.*)
[[ ${#backups[@]} == 2 ]]
for file in "$tmp/inputrc-v1" "$tmp/inputrc-v2"; do
  cmp -s "$file" "${backups[0]}/.inputrc" || cmp "$file" "${backups[1]}/.inputrc"
done
cmp inputrc "$HOME/.inputrc"

# Si existe la configuración de Claude Code, agrega el status line del repo sin tocar los
# demás ajustes. Un statusLine existente se conserva byte por byte.
[[ ! -e $HOME/.claude ]]
if command -v jq >/dev/null; then
  mkdir "$HOME/.claude"
  printf '{\n  "theme": "dark"\n}\n' > "$HOME/.claude/settings.json"
  chmod 640 "$HOME/.claude/settings.json"
  installed
  [[ $(jq -r '.statusLine.type + " " + .statusLine.command + " " + .theme' "$HOME/.claude/settings.json") == \
     'command bash ~/.dotfiles/packages/claude/statusline.sh dark' ]]
  [[ -n $(find "$HOME/.claude/settings.json" -perm 0640) ]]
  printf '{"statusLine":{"type":"command","command":"personal"}}\n' > "$HOME/.claude/settings.json"
  installed
  [[ $(cat "$HOME/.claude/settings.json") == '{"statusLine":{"type":"command","command":"personal"}}' ]]
fi

# Codex conserva los ajustes personales y toma el provider del checkout.
[[ ! -e $HOME/.codex ]]
if python3 -I -c 'import tomllib' 2>/dev/null; then
  mkdir "$HOME/.codex"
  config=$HOME/.codex/config.toml
  printf 'model_context_window = 872000\n[tui]\n# Mi tema\ntheme = "dracula"\n' > "$config"
  chmod 640 "$config"
  installed
  [[ -n $(find "$config" -perm 0640) ]]
  python3 -I - "$config" <<'PY'
import json, subprocess, sys, tomllib
from pathlib import Path

config = Path(sys.argv[1]).read_text()
assert '# Mi tema' in config
data = tomllib.loads(config)
assert data['model_context_window'] == 872000 and data['tui']['theme'] == 'dracula'
provider = data['tui']['status_line_provider']
server = data['mcp_servers'][provider['server']]
assert Path(server['args'][-1]) == Path('packages/codex/statusline.py').resolve()

def request(method, **params):
    message = dict(jsonrpc='2.0', id=1, method=method, params=params)
    reply = subprocess.check_output(
        [server['command'], *server['args']], input=json.dumps(message) + '\n', text=True
    )
    return json.loads(reply)['result']

tool, = request('tools/list')['tools']
assert tool['name'] == provider['tool']
entry, = tool['_meta']['openai/ui']['entrypoints']
assert entry['type'] == 'statusline'
context = dict(used_tokens=258000, context_window_size=1000000, used_percentage=26)
state = {'thread': {'usage': {'context': context}, 'workspace': {'cwd': str(Path.cwd())}}}
result = request('resources/read', uri=entry['resourceUri'], _meta={'com.openai/codex-statusline-state': state})
left, spacer, tokens, percent, dot, host = json.loads(result['contents'][0]['text'])['children']
branch = subprocess.check_output(['git', 'symbolic-ref', '--short', 'HEAD'], text=True).strip()
assert left['children'][-1]['children'] == [branch] and spacer['type'] == 'spacer'
assert tokens['children'] == ['258k/1M'] and percent['children'] == ['26%']
PY
  cp "$config" "$tmp/codex-installed"
  installed
  cmp "$config" "$tmp/codex-installed"
  for personal in '[tui]\nstatus_line = ["model"]' '[tui]\nstatus_line_provider = "default"' \
                  '[mcp_servers.local_statusline]\ncommand = "personal"' '[toml incompleto'; do
    printf '%b\n' "$personal" > "$config"
    cp "$config" "$tmp/codex-personal"
    installed
    cmp "$config" "$tmp/codex-personal"
  done
  : > "$config"
  mv "$config" "$tmp/codex-link"
  ln -s "$tmp/codex-link" "$config"
  installed
  [[ -L $config && ! -s $tmp/codex-link ]]
fi

# Una Mac nueva usa la identidad heredada. La configuración de Git recibe actualizaciones de
# la plantilla hasta que el usuario la personaliza.
export HOME="$tmp/mac home" TEST_OS=Darwin
export GIT_AUTHOR_NAME="Test O'Example" GIT_COMMITTER_NAME="Build Bot"
export GIT_AUTHOR_EMAIL=author@example.invalid GIT_COMMITTER_EMAIL=bot@example.invalid
mkdir "$HOME"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/code"
chmod +x "$tmp/bin/code"
installed
[[ $(git config --global user.name) == "$GIT_AUTHOR_NAME" ]]
[[ $(git config --global core.editor) == vim ]]
[[ $(git config --global diff.tool) == vscode ]]
cp "$HOME/.gitconfig" "$tmp/desktop-gitconfig"
SSH_CONNECTION='fixture' installed
cmp "$tmp/desktop-gitconfig" "$HOME/.gitconfig"
[[ ! -d $HOME/.dotfiles_backup ]]
for profile in .bash_profile .zprofile; do
  (
    unset GIT_AUTHOR_NAME GIT_COMMITTER_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_EMAIL
    # Lee solo los export de identidad que generó el instalador, sin iniciar un shell.
    sed -n '/^export GIT_/p' "$HOME/$profile" > "$tmp/exports"
    # shellcheck disable=SC1091
    . "$tmp/exports"
    [[ $GIT_AUTHOR_NAME == "Test O'Example" && $GIT_COMMITTER_NAME == 'Build Bot' ]]
    [[ $GIT_AUTHOR_EMAIL == author@example.invalid && $GIT_COMMITTER_EMAIL == bot@example.invalid ]]
  )
done
printf '\n[alias]\n    current = branch --show-current\n' >> gitconfig
commit_templates cuarta
installed
[[ $(git config --global alias.current) == 'branch --show-current' ]]
git config --global core.editor 'code --wait --new-window'
git config --global alias.mine status
cp "$HOME/.gitconfig" "$tmp/custom-gitconfig"
installed 2>"$tmp/personal-warning"
grep -Fq 'git config --global core.editor vim' "$tmp/personal-warning"
cmp "$tmp/custom-gitconfig" "$HOME/.gitconfig"

# Si el usuario usa la ruta XDG, conserva su configuración efectiva de Git.
export HOME="$tmp/xdg mac"
mkdir -p "$HOME" "$XDG_CONFIG_HOME/git"
git config -f "$XDG_CONFIG_HOME/git/config" core.editor xdg-editor
installed
[[ ! -e $HOME/.gitconfig && ! -e $HOME/.zprofile ]]
[[ $(git config --global core.editor) == xdg-editor ]]

# Reproduce el instalador anterior de macOS y una sección de Git LFS instalada por separado.
export HOME="$tmp/legacy mac"
mkdir "$HOME"
rm "$XDG_CONFIG_HOME/git/config"
git show "$legacy_revision:gitconfig" > "$HOME/.gitconfig"
git config --global user.name 'Legacy Operator'
git config --global user.email legacy@example.invalid
git config --global core.editor 'code --wait --new-window'
git config --global diff.tool vscode
# shellcheck disable=SC2016
git config --global difftool.vscode.cmd 'code --wait --diff $LOCAL $REMOTE'
git config --global merge.tool vscode
# shellcheck disable=SC2016
git config --global mergetool.vscode.cmd 'code --wait $MERGED'
printf '\n# Ajustes personales de Git LFS\n[filter "lfs"]\n    required = true\n' > "$tmp/lfs"
cat "$tmp/lfs" >> "$HOME/.gitconfig"
installed
[[ $(git config --global core.editor) == vim && $(git config --global user.name) == 'Legacy Operator' ]]
[[ $(git config --global alias.current) == 'branch --show-current' ]]
tail -c "$(wc -c < "$tmp/lfs")" "$HOME/.gitconfig" | cmp - "$tmp/lfs"
printf '\n# Cambio en la plantilla de Git pendiente de commit\n' >> gitconfig
mv "$HOME/.dotfiles_backup" "$tmp/old-backups"
installed
grep -Fq 'Cambio en la plantilla de Git pendiente de commit' "$HOME/.gitconfig"
tail -c "$(wc -c < "$tmp/lfs")" "$HOME/.gitconfig" | cmp - "$tmp/lfs"

# El launcher de Git de Apple puede aparecer en el PATH aunque falten las Command Line
# Tools.
export HOME="$tmp/mac without tools"
mkdir "$HOME"
printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/git"
chmod +x "$tmp/bin/git"
cat > install_ssh <<'SSH'
#!/bin/sh
touch "$HOME/ssh-ran"
SSH
installed 2>"$tmp/shim-warning"
grep -Fq 'El historial de Git no está disponible' "$tmp/shim-warning"
cmp gitconfig "$HOME/.gitconfig"
[[ -f $HOME/.bash_profile && -f $HOME/ssh-ran ]]
grep -Fq 'La descarga de vim-plug falló' "$tmp/shim-warning"
rm "$tmp/bin/git"

# Un tarball sin checkout ni ejecutable de Git actualiza sus archivos, conserva los permisos
# y avisa si falla SSH o la descarga del plugin.
export HOME="$tmp/tarball home" TEST_OS=Linux
mkdir -p "$HOME/.vim/autoload" "$tmp/no-git"
printf 'plugin original\n' > "$HOME/.vim/autoload/plug.vim"
mv .git "$tmp/repo-history"
for cmd in bash cp mv wc cmp stat awk cat tail head grep chmod mkdir rm mktemp dirname touch; do
  ln -s "$(command -v "$cmd")" "$tmp/no-git/$cmd"
done
for cmd in sha256sum shasum openssl; do
  if command -v "$cmd" >/dev/null; then ln -s "$(command -v "$cmd")" "$tmp/no-git/$cmd"; fi
done
cp "$tmp/bin/uname" "$tmp/no-git/uname"
printf '#!/bin/sh\nexit 22\n' > "$tmp/no-git/curl"
cat > "$tmp/no-git/vim" <<'VIM'
#!/bin/sh
touch "$HOME/vim-ran"
VIM
chmod +x "$tmp/no-git/curl" "$tmp/no-git/vim"
printf '#!/bin/sh\nexit 1\n' > install_ssh
printf '# plantilla sin commit\n' >> bashrc
mkdir "$HOME/.claude"
printf '{}\n' > "$HOME/.claude/settings.json"
mkdir "$HOME/.codex"
: > "$HOME/.codex/config.toml"
PATH="$tmp/no-git" installed 2>"$tmp/warnings"
[[ $(cat "$HOME/.claude/settings.json") == '{}' ]]
[[ ! -s $HOME/.codex/config.toml ]]
grep -Fq 'El historial de Git no está disponible' "$tmp/warnings"
grep -Fq 'Falló la instalación de SSH' "$tmp/warnings"
grep -Fq 'La descarga de vim-plug falló' "$tmp/warnings"
cmp bashrc "$HOME/.bashrc"
chmod 644 "$HOME/.bashrc"
printf '# plantilla actualizada\n' >> bashrc
printf '# edición manual\n' >> "$HOME/.inputrc"
PATH="$tmp/no-git" installed
cmp bashrc "$HOME/.bashrc"
[[ -n $(find "$HOME/.bashrc" -perm 0644) ]]
grep -Fq '# edición manual' "$HOME/.inputrc"
[[ $(cat "$HOME/.vim/autoload/plug.vim") == 'plugin original' && ! -e $HOME/vim-ran ]]

# El usuario puede respaldar un bashrc de la distribución y adoptar la plantilla del repo.
printf 'bashrc de root de la distribución\n' > "$HOME/.bashrc"
cp "$HOME/.bashrc" "$tmp/vendor"
PATH="$tmp/no-git" /bin/bash ./install --adopt-bashrc </dev/null
cmp bashrc "$HOME/.bashrc"
saved=no
for f in "$HOME"/.dotfiles_backup/install.*/.bashrc; do
  if cmp -s "$f" "$tmp/vendor"; then saved=yes; fi
done
[[ $saved == yes ]]
printf '# bash_common local\n' > "$HOME/.bash_common"
PATH="$tmp/no-git" /bin/bash ./install --adopt-bash-common </dev/null
cmp bash_common "$HOME/.bash_common"
grep -Fxq '# bash_common local' "$HOME"/.dotfiles_backup/install.*/.bash_common
printf 'Pasaron las pruebas del instalador general.\n'
