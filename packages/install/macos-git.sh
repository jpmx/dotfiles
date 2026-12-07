# shellcheck shell=bash
# shellcheck disable=SC2154 # install prepara el directorio temporal privado.
# Reproduce los ajustes que estos dotfiles escribían en versiones anteriores.
write_vscode() {
  local file=$1 layout=$2
  # Git expande estas variables al iniciar la herramienta elegida.
  # shellcheck disable=SC2016
  local diff_cmd='code --wait --diff "$LOCAL" "$REMOTE"' merge_cmd='code --wait "$MERGED"'
  # shellcheck disable=SC2016
  if [[ $layout == legacy ]]; then
    git config -f "$file" core.editor 'code --wait --new-window'
    diff_cmd='code --wait --diff $LOCAL $REMOTE'
    merge_cmd='code --wait $MERGED'
  fi
  # El bashrc anterior creaba las secciones en este orden. La migración compara los bytes.
  git config -f "$file" diff.tool vscode
  git config -f "$file" difftool.vscode.cmd "$diff_cmd"
  git config -f "$file" merge.tool vscode
  git config -f "$file" mergetool.vscode.cmd "$merge_cmd"
}

write_old_identity() {
  if [[ -n $old_name ]]; then git config -f "$1" user.name "$old_name"; fi
  if [[ -n $old_email ]]; then git config -f "$1" user.email "$old_email"; fi
}

legacy_mac_git() {
  local file=$1 base=$stage/legacy-base copy=$stage/legacy-copy blob order old_name old_email old_code
  old_name=$(git config -f "$file" --no-includes --get user.name) || old_name=
  old_email=$(git config -f "$file" --no-includes --get user.email) || old_email=
  old_code=$(git config -f "$file" --no-includes --get core.editor) || old_code=
  # Prueba la plantilla actual, incluso en un tarball, y luego cada versión anterior
  # distinta.
  { echo current; cat "$stage/blobs"; } > "$stage/git-candidates"
  while IFS= read -r blob; do
    if [[ $blob == current ]]; then cp gitconfig "$base"
    else git cat-file blob "$blob" > "$base" || continue; fi
    [[ -s $base ]] || continue
    # Las ediciones de git config conservan el comentario o la sección inicial del archivo.
    [[ $(head -n 1 "$base") == "$(head -n 1 "$file")" ]] || continue
    for order in identity-first tools-first; do
      cp "$base" "$copy"
      if [[ $order == identity-first ]]; then write_old_identity "$copy"; fi
      if [[ $old_code == 'code --wait --new-window' ]]; then write_vscode "$copy" legacy; fi
      if [[ $order == tools-first ]]; then write_old_identity "$copy"; fi
      if match_git_prefix "$(wc -c < "$copy")" "$(digest 256 < "$copy")" "$file"; then return 0; fi
      [[ $old_code == 'code --wait --new-window' ]] || break
    done
  done < "$stage/git-candidates"
  return 1
}

make_mac_git() {
  local field label author committer value previous=$stage/before
  cp gitconfig "$stage/mac-git"
  # Conserva por separado las secciones personales que se agregaron al final de la
  # plantilla.
  if [[ -f $stage/managed-git ]]; then previous=$stage/managed-git; fi
  if [[ -f $previous ]]; then
    if [[ $(git config -f "$previous" --no-includes --get diff.tool) == vscode ]]; then
      write_vscode "$stage/mac-git" current
    fi
  elif [[ -z ${SSH_CONNECTION:-} && -z ${SSH_TTY:-} ]] && command -v code >/dev/null; then
    write_vscode "$stage/mac-git" current
  fi
  for field in name email; do
    case $field in
      name) label=nombre; author=GIT_AUTHOR_NAME; committer=GIT_COMMITTER_NAME ;;
      email) label=correo; author=GIT_AUTHOR_EMAIL; committer=GIT_COMMITTER_EMAIL ;;
    esac
    value=
    if [[ -f $stage/before ]]; then value=$(git config -f "$stage/before" --no-includes --get "user.$field") || value=; fi
    value=${value:-${!author:-${!committer:-}}}
    if [[ -z $value && -t 0 ]]; then
      read -r -p "Escribe tu $label para los commits de Git: " value || value=
      if [[ -n $value ]]; then : > "$stage/prompted-identity"; fi
    fi
    if [[ -n $value ]]; then
      git config -f "$stage/mac-git" "user.$field" "$value"
      printf 'export %s=%q\n' "$author" "${!author:-$value}" "$committer" "${!committer:-$value}" >> "$stage/identity"
    fi
  done
}
