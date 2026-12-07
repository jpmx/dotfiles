#!/usr/bin/env bash
# Prueba el instalador de SSH en un HOME temporal sin abrir conexiones de red.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home with spaces"
fixture="$tmp/dotfiles"
mkdir -p "$HOME/.ssh" "$fixture" "$tmp/bin"
mkdir -p "$fixture/packages"
cp -R packages/install "$fixture/packages/"
cp install_ssh ssh_config_* "$fixture/"
config=$HOME/.ssh/config
shared=$HOME/.ssh/dotfiles_ssh_config
export SSH_TEST_BINARY SSH_TEST_DIR=$tmp
SSH_TEST_BINARY=$(command -v ssh)
export PATH="$tmp/bin:$PATH"
# OpenSSH consulta passwd para encontrar el home de la cuenta. Dale al parser nativo una
# copia temporal de la configuración del usuario y del sistema.
cat > "$tmp/bin/ssh" <<'SSH'
#!/usr/bin/env bash
set -e
# La prueba usa un HOME temporal. Falla si ssh intenta leer la configuración de la cuenta
# real.
args=("$@"); config=
for ((i=0; i<${#args[@]}; i++)); do
  if [[ ${args[i]} == -F ]]; then config=${args[i+1]}; break; fi
done
[[ -n $config ]] || { echo "Se intentó usar la cuenta real con un HOME de prueba" >&2; exit 90; }
if [[ $config == */installed-lookup ]]; then
  file=$SSH_TEST_DIR/default-lookup
  cat "$config" > "$file"
  printf '\nHost *\n' >> "$file"
  cat "$SSH_TEST_DIR/system" >> "$file"
  if [[ -f $SSH_TEST_DIR/reject-published ]] &&
     grep -Fq '# BEGIN dotfiles SSH defaults' "$HOME/.ssh/config" 2>/dev/null; then
    echo 'RejectPublishedTest yes' >> "$file"
  fi
  args[i+1]=$file
fi
exec "$SSH_TEST_BINARY" "${args[@]}"
SSH
chmod +x "$tmp/bin/ssh"
: > "$tmp/system"
cat > "$tmp/bin/uname" <<'UNAME'
#!/bin/sh
printf '%s\n' "$TEST_OS"
UNAME
chmod +x "$tmp/bin/uname"
export TEST_OS=Darwin XDG_CURRENT_DESKTOP=test
unset GDMSESSION

# Perfil antiguo que el usuario amplió con una excepción para un host.
cat > "$tmp/legacy" <<'LEGACY'
#
# ~/.ssh/config for Linux Servers
#
Host *
  HashKnownHosts yes
  PubkeyAuthentication yes
  ChallengeResponseAuthentication no
  ForwardAgent=yes
  TCPKeepAlive=no
  ServerAliveInterval=5
  Compression=yes
  SendEnv GIT_*
LEGACY
cat > "$tmp/custom" <<'CUSTOM'
Host bastion
  User operator
  ForwardAgent no
  ServerAliveInterval 7
CUSTOM
target="$tmp/custom ssh config"
cat "$tmp/legacy" "$tmp/custom" > "$target"
ln -s "../../custom ssh config" "$config"

installed() { /bin/bash "$fixture/install_ssh"; }
can_dump=no
if ssh -T -G -F /dev/null localhost >/dev/null 2>&1; then can_dump=yes; fi
can_include=no
printf 'User dotfiles-probe\n' > "$tmp/probe-profile"
chmod 600 "$tmp/probe-profile"
printf 'Include "%s/probe-profile"\n' "$tmp" > "$tmp/probe"
if ssh -T -G -F "$tmp/probe" localhost >/dev/null 2>&1; then can_include=yes; fi
assert_setting() {
  if [[ $can_dump == yes ]]; then
    # Los Include relativos se resuelven desde el home de la cuenta aunque cambie HOME.
    # Apunta el Include generado al archivo instalado en esta prueba.
    awk -v shared="$shared" '
      /^  Include dotfiles_ssh_config$/ { print "  Include \"" shared "\""; next }
      { print }
    ' "$config" > "$tmp/verify"
    ssh -T -G -F "$tmp/verify" "$1" > "$tmp/effective"
    grep -Fxq "$2" "$tmp/effective"
  fi
}
assert_profile() {
  if [[ $can_include == yes ]]; then
    grep -Fxq '  Include dotfiles_ssh_config' "$config"
    grep -Fxq "$1" "$shared"
    if grep -Fxq "$1" "$config"; then return 1; fi
  else
    grep -Fxq "$1" "$config"
  fi
}
unchanged() {
  cp "$config" "$tmp/before"
  if [[ -f $shared ]]; then cp "$shared" "$tmp/before-profile"; fi
  installed
  cmp "$tmp/before" "$config"
  if [[ -f $shared ]]; then cmp "$tmp/before-profile" "$shared"; fi
}

cp "$target" "$tmp/original-main"
installed
[[ -L $config && -d $HOME/.ssh/control ]]
cmp "$tmp/original-main" "$HOME"/.dotfiles_backup/ssh.*/config
assert_profile '# ~/.ssh/config para macOS'
grep -Fxq '  User operator' "$target"
assert_setting bastion 'user operator'
assert_setting bastion 'forwardagent no'
assert_setting ordinary 'forwardagent yes'
unchanged

# Al actualizar el repo cambian los valores predeterminados. Los ajustes del usuario siguen
# teniendo prioridad.
cp "$target" "$tmp/before-update"
sed 's/ServerAliveInterval=5/ServerAliveInterval=19/' ssh_config_darwin > "$fixture/ssh_config_darwin"
installed
assert_setting bastion 'serveraliveinterval 7'
assert_setting ordinary 'serveraliveinterval 19'
if [[ $can_include == yes ]]; then cmp "$tmp/before-update" "$target"; fi

# Las directivas personales que siguen al Host * administrado conservan su alcance global.
printf 'ServerAliveCountMax 7\n' >> "$target"
installed
assert_setting ordinary 'serveralivecountmax 7'
unchanged

# Migra el bloque administrado en línea y conserva los ajustes del usuario que lo preceden.
{
  cat "$tmp/custom"
  echo '# BEGIN dotfiles SSH defaults'
  cat ssh_config_darwin
  echo '# END dotfiles SSH defaults'
} > "$target"
installed
assert_profile '# ~/.ssh/config para macOS'
assert_setting bastion 'forwardagent no'
assert_setting ordinary 'serveraliveinterval 19'

# Mueve el Include inicial detrás de los ajustes personales, incluidos los hosts agregados
# al archivo administrado anterior. Reinstalar debe conservar ambos.
printf 'Include dotfiles_ssh_config\nHost other\n  User other-user\n' > "$target"
cat "$tmp/legacy" "$tmp/custom" > "$HOME/.ssh/dotfiles_ssh_config"
export TEST_OS=Linux
installed
assert_profile '# ~/.ssh/config para Linux de escritorio'
unset XDG_CURRENT_DESKTOP
SSH_CONNECTION=fixture unchanged
assert_profile '# ~/.ssh/config para Linux de escritorio'
export XDG_CURRENT_DESKTOP=test
grep -Fxq 'Host other' "$target"
grep -Fxq 'Host bastion' "$target"
assert_setting other 'user other-user'
assert_setting bastion 'forwardagent no'
assert_setting ordinary 'forwardagent yes'
unchanged

# Una actualización por SSH reconoce el perfil en inglés, conserva el ajuste personal
# y lo migra al encabezado en español.
unset XDG_CURRENT_DESKTOP
rm -f "$shared"
sed -e '2s/para Linux de escritorio/for Linux Clients/' \
    -e 's/ServerAliveInterval=5/ServerAliveInterval=41/' ssh_config_linux_client > "$target"
SSH_CONNECTION=fixture installed
assert_profile '# ~/.ssh/config para Linux de escritorio'
assert_setting ordinary 'serveraliveinterval 41'
if grep -Fq '# ~/.ssh/config for Linux Clients' "$target"; then exit 1; fi
unchanged
export XDG_CURRENT_DESKTOP=test

# Si el usuario puso el Include dentro de un Host, la migración quita el Include
# global duplicado y conserva el alcance por host.
if [[ $can_include == yes ]]; then
  cat > "$tmp/scoped" <<'SCOPED'
Host scoped.example.invalid
  ForwardAgent no
  Include dotfiles_ssh_config
SCOPED
  cat "$tmp/scoped" > "$target"
  {
    echo '# BEGIN dotfiles SSH defaults'
    echo 'Host *'
    echo '  Include dotfiles_ssh_config'
    echo '# END dotfiles SSH defaults'
  } >> "$target"
  installed
  cmp "$tmp/scoped" "$target"
  assert_setting scoped.example.invalid 'forwardagent no'
  assert_setting scoped.example.invalid 'serveraliveinterval 5'
  assert_setting ordinary 'serveraliveinterval 0'
  unchanged

  # El instalador anterior anteponía esta línea aun cuando ya existía un Include para un
  # host.
  { echo 'Include dotfiles_ssh_config'; cat "$tmp/scoped"; } > "$target"
  installed
  cmp "$tmp/scoped" "$target"
  assert_setting scoped.example.invalid 'serveraliveinterval 5'
  assert_setting ordinary 'forwardagent no'
  unchanged

  # Respeta la posición y el texto de los Match e Include con comillas que agregó el
  # usuario.
  printf 'Match host unusual\n  Include = "~/.ssh/dotfiles_ssh_config" # posición elegida por el usuario' > "$target"
  unchanged

  # Ambos niveles de Include se resuelven desde el directorio .ssh del HOME temporal.
  mkdir -p "$HOME/.ssh/conf.d/nested"
  printf 'Host *\n  Include conf.d/start\n' > "$target"
  printf 'Include conf.d/nested/*.conf\n' > "$HOME/.ssh/conf.d/start"
  printf 'InvalidNestedTest yes\n' > "$HOME/.ssh/conf.d/nested/custom.conf"
  cp "$target" "$tmp/nested-main"
  if installed 2>"$tmp/nested-error"; then exit 1; fi
  grep -iq invalidnestedtest "$tmp/nested-error"
  cmp "$target" "$tmp/nested-main"
  printf 'User nested-test\n' > "$HOME/.ssh/conf.d/nested/custom.conf"
  installed
  unchanged
fi

# Conserva la edición personal y la excepción por host al retirar las listas de algoritmos
# de la plantilla antigua. La migración también debe funcionar sin Git.
cat > "$tmp/bin/git" <<'NOGIT'
#!/bin/sh
touch "$SSH_TEST_DIR/git-was-called"
exit 127
NOGIT
chmod +x "$tmp/bin/git"
printf 'Include dotfiles_ssh_config\n' > "$target"
sed 's/ServerAliveInterval=5/ServerAliveInterval=41/' packages/install/legacy-ssh-darwin.conf > "$shared"
cat "$tmp/custom" >> "$shared"
installed
assert_setting ordinary 'serveraliveinterval 41'
assert_setting bastion 'forwardagent no'
if grep -Ei '^[[:space:]]*(MACs|KexAlgorithms|Ciphers|HostKeyAlgorithms)[[:space:]=]' "$target"; then exit 1; fi
[[ ! -e $tmp/git-was-called ]]
unchanged
rm "$tmp/bin/git"

# Si hay varias ediciones ambiguas, conserva ambos archivos para que se puedan revisar.
printf 'Include dotfiles_ssh_config\n' > "$target"
sed -e 's/ServerAliveInterval=5/ServerAliveInterval=43/' -e 's/Compression=yes/Compression=no/' \
  packages/install/legacy-ssh-darwin.conf > "$shared"
cp "$target" "$tmp/ambiguous-main"
cp "$shared" "$tmp/ambiguous-profile"
if installed 2>"$tmp/ambiguous-error"; then exit 1; fi
grep -Fq 'Revisa las listas de algoritmos personalizadas' "$tmp/ambiguous-error"
cmp "$target" "$tmp/ambiguous-main"
cmp "$shared" "$tmp/ambiguous-profile"
rm "$shared"

# Un encabezado parecido por sí solo es insuficiente para identificar una plantilla del
# repo.
unset XDG_CURRENT_DESKTOP
printf '#\n# ~/.ssh/config for Linux Servers\n#\nHost hand-edited\n  User retained\n' > "$target"
installed
grep -Fxq '  User retained' "$target"
assert_setting hand-edited 'user retained'
assert_setting ordinary 'forwardagent yes'
grep -qx '# ~/.ssh/config for Linux Servers' "$target"
unchanged

# Un marcador incompleto o una opción inválida deben dejar intacto el archivo original.
cp "$target" "$tmp/good"
if [[ -f $shared ]]; then cp "$shared" "$tmp/good-profile"; fi
printf '# BEGIN dotfiles SSH defaults\nHost keep-me\n' >> "$target"
cp "$target" "$tmp/before"
if installed; then exit 1; fi
cmp "$tmp/before" "$target"
cp "$tmp/good" "$target"
# El drop-in del sistema contiene opciones de sshd que el cliente debe rechazar.
# Una validación con -F omitiría ese archivo.
printf 'AcceptEnv LANG\nAllowAgentForwarding yes\nUseDNS no\n' > "$tmp/system"
if installed 2>"$tmp/system-error"; then exit 1; fi
grep -iq 'acceptenv' "$tmp/system-error"
cmp "$tmp/good" "$target"
if [[ -f $shared ]]; then cmp "$tmp/good-profile" "$shared"; fi
: > "$tmp/system"

# Si falla la validación nativa final, restaura los dos archivos con sus permisos
# originales.
printf 'Host saved\n  User kept\n' > "$target"
printf '# perfil personal inactivo\n' > "$shared"
chmod 640 "$target" "$shared"
cp -p "$target" "$tmp/original-main"
cp -p "$shared" "$tmp/original-profile"
touch "$tmp/reject-published"
if installed 2>"$tmp/post-error"; then exit 1; fi
grep -iq 'rejectpublishedtest' "$tmp/post-error"
cmp "$tmp/original-main" "$target"
cmp "$tmp/original-profile" "$shared"
[[ -L $config ]]
[[ -n $(find "$target" -perm 0640) && -n $(find "$shared" -perm 0640) ]]
if compgen -G "$HOME/.ssh/.dotfiles_ssh_config.backup.*" >/dev/null; then exit 1; fi
rm "$config" "$shared"
if installed 2>"$tmp/post-error"; then exit 1; fi
grep -iq 'rejectpublishedtest' "$tmp/post-error"
[[ ! -e $config && ! -e $shared ]]
rm "$tmp/reject-published"
ln -s "../../custom ssh config" "$config"
cp "$tmp/good" "$target"
if [[ -f $tmp/good-profile ]]; then cp "$tmp/good-profile" "$shared"; fi

printf 'InvalidTestOption yes\n' >> "$fixture/ssh_config_linux_server"
if installed; then exit 1; fi
cmp "$tmp/good" "$target"
if [[ -f $shared ]]; then cmp "$tmp/good-profile" "$shared"; fi
printf 'Pasaron las pruebas del instalador de SSH.\n'
