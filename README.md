# Mis dotfiles

## Instalación y actualización

Clona el repo y ejecuta el instalador. Si ya tienes el checkout, ejecuta la segunda línea para aplicar la versión que tienes en disco.

```bash
git clone https://github.com/jpmx/dotfiles.git ~/.dotfiles
~/.dotfiles/install
```

Guarda tus ajustes personales del shell en `~/.bash_profile`. El instalador conserva los perfiles existentes, los alias, los symlinks y los dotfiles que hayas personalizado, incluida tu identidad de Git.

Por cada archivo que administra, el instalador guarda un recibo SHA-256 en `$XDG_STATE_HOME/dotfiles/installed/`. La ruta predeterminada es `~/.local/state/dotfiles/installed/`. Con ese recibo puede actualizar un archivo intacto aunque lo hayas instalado desde un tarball, con rsync o desde un checkout con cambios pendientes de commit. Para instalaciones anteriores sin recibo, busca una coincidencia exacta con una plantilla o con los archivos predeterminados de la distribución. Al reemplazar un archivo, conserva sus permisos y respalda la versión anterior en `~/.dotfiles_backup/install.*`.

Si el instalador marca como personal el `~/.bashrc` de tu distribución, revísalo. Si prefieres la plantilla del repo, ejecuta `./install --adopt-bashrc` desde el checkout. El instalador respalda tu archivo antes de reemplazarlo. Para `~/.bash_common`, usa `./install --adopt-bash-common`. Los respaldos se conservan hasta que tú los borres.

El log de actualización automática indica qué archivos se omitieron y qué avisos emitió SSH. Se guarda en `~/.local/state/dotfiles/auto_update.log` o, si definiste `XDG_STATE_HOME`, en `$XDG_STATE_HOME/dotfiles/auto_update.log`.

### Git en macOS

La migración reconoce los ajustes de Git que generaba el instalador anterior y conserva las secciones que hayas agregado al final, como la de Git LFS. La plantilla usa Vim para los commits. En una instalación local nueva, si el comando `code` está disponible, configura VS Code para los diffs y merges. Las instalaciones posteriores conservan esa elección, incluso por SSH.

Si ya tienes un perfil de shell e ingresas tu identidad de Git en el prompt, el instalador muestra las líneas `export` que puedes agregar a tu perfil para reenviar esa identidad por SSH.

## Cliente SSH

Ejecuta `~/.dotfiles/install_ssh` para actualizar solo el cliente SSH. El instalador actualiza `~/.ssh/dotfiles_ssh_config` con el perfil del repo para tu plataforma. Si Linux ya tiene instalado el perfil de escritorio, lo conserva al actualizar desde SSH o cron.

Pon tus ajustes en `~/.ssh/config`, arriba del bloque marcado. Por ejemplo, para desactivar el reenvío del agente en `bastion`:

```sshconfig
Host bastion
  ForwardAgent no

# BEGIN dotfiles SSH defaults
Host *
  Include dotfiles_ssh_config
# END dotfiles SSH defaults
```

Los demás hosts heredan `ForwardAgent yes`. Para la mayoría de las opciones, OpenSSH usa el primer valor que coincida con el host. Algunas opciones, como `SendEnv`, acumulan los valores de todos los bloques que coincidan. Si colocas el `Include` dentro de un `Host` o `Match`, el instalador respeta su posición y su alcance.

Si un servidor antiguo solo ofrece firmas de host RSA/SHA-1 y tu cliente las admite, agrega la excepción para ese host arriba del bloque marcado:

```sshconfig
Host old-appliance
  HostKeyAlgorithms +ssh-rsa
```

Esta opción controla la firma con la que el servidor acredita su identidad. Una llave RSA de usuario que pueda firmar con SHA-2 funciona sin esa excepción.

### Migración y validación de SSH

En clientes sin soporte de `Include`, el instalador escribe los valores globales directamente en el bloque marcado. Para usar un `Include` explícito dentro de un `Host` o `Match`, necesitas un cliente compatible. Si el instalador anterior dejó un `Include dotfiles_ssh_config` en la primera línea y tú agregaste otro dentro de un bloque, la migración retira el de la primera línea. También conserva una edición individual en un perfil antiguo reconocido y las reglas por host agregadas al final. Si encuentra cambios ambiguos en las listas antiguas de algoritmos, te avisa para que los revises.

En el home de la cuenta, la validación usa la búsqueda habitual de OpenSSH e incluye los archivos de configuración adicionales del sistema (drop-ins). Con un `HOME` alternativo, lee los archivos de ese directorio, resuelve ahí los `Include` estáticos anidados y deja que OpenSSH expanda los tokens que dependen del host.

Si falla la validación, el instalador restaura la configuración anterior. Cuando la migración reescribe un `~/.ssh/config` existente, guarda el original en `~/.dotfiles_backup/ssh.*`, junto con el fragmento compartido anterior si lo había. Para automatizar la instalación, `install_ssh` devuelve un código de error si falla. El instalador general avisa si falla SSH o la instalación de los plugins opcionales de Vim y continúa con los demás pasos.

## Status line de Claude Code

El repo incluye un status line para Claude Code en `packages/claude/statusline.sh`. A la izquierda muestra el modelo, el effort, el directorio actual, la rama de Git y el título de la sesión. A la derecha muestra el uso de la ventana de contexto y el hostname. Requiere `jq`.

Si ya existe `~/.claude/settings.json` y `jq` está instalado, el instalador agrega la llave `statusLine` apuntando al script del checkout en `~/.dotfiles`. Los demás ajustes del archivo no cambian. Si ya tienes un `statusLine`, el instalador lo conserva. Para adoptar el del repo, borra esa llave y ejecuta `./install` de nuevo.

## Status line de Codex

El provider MCP de `packages/codex/statusline.py` muestra el modelo, el effort, el directorio, la rama de Git cuando existe y el título de la sesión a la izquierda. A la derecha muestra el uso de contexto y el hostname, por ejemplo `258k/1M 26% · host.example.com`. Cada campo usa un color del tema de Codex.

Con Python 3.11 o posterior, `./install` registra el servidor `local_statusline` y selecciona la barra en `~/.codex/config.toml` si el archivo ya existe. Si definiste `CODEX_HOME`, usa el archivo de ese directorio. El instalador conserva los symlinks y respeta cualquier `tui.status_line`, `tui.status_line_provider` o `mcp_servers.local_statusline` existente.

El comando apunta al script del checkout. Reinicia Codex para cargar la barra o sus actualizaciones. Para volver a la barra integrada, selecciona el provider predeterminado en `/statusline`.
