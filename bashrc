#!/usr/bin/env bash
#
# Estas configuraciones se usan en sesiones de Bash interactivas y no interactivas.
#
__DF_BASHRC=true

# Si falta HOME, intenta obtener el directorio de la cuenta.
[ ! "$HOME" ] && export HOME="$(printf ~ 2>/dev/null)"

# Configuración de macOS
mac_setup() {
  # Verifica que Homebrew esté instalado.
  if [ -f /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  else
    return
  fi

  # Agrega GNU coreutils al PATH.
  [ -d /opt/homebrew/opt/coreutils/bin ] && \
    export PATH="/opt/homebrew/opt/coreutils/bin:$PATH"

  # Agrega GNU tar al PATH.
  [ -x /opt/homebrew/opt/gnu-tar/libexec/gnubin/tar ] && \
    export PATH="/opt/homebrew/opt/gnu-tar/libexec/gnubin:$PATH"

  # Cargo
  [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

  # FNM
  export FNM_VERSION_FILE_STRATEGY=recursive
  if [ -f /opt/homebrew/bin/fnm ]; then
    [[ ":$PATH:" != *":/opt/homebrew/bin:"* ]] && export PATH="/opt/homebrew/bin:$PATH"
    if [ -n "$FNM_MULTISHELL_PATH" ] && [ -d "$FNM_MULTISHELL_PATH/bin" ]; then
      # En un subshell, reutiliza el entorno de fnm que heredaste.
      [[ ":$PATH:" != *":$FNM_MULTISHELL_PATH/bin:"* ]] && export PATH="$FNM_MULTISHELL_PATH/bin:$PATH"
    else
      # Activa --use-on-cd si hay alguna versión instalada. De lo contrario, el hook usa el
      # alias default y pregunta si quieres instalar esa versión.
      if /opt/homebrew/bin/fnm list 2>/dev/null | grep -q 'v[0-9]'; then
        eval "$(/opt/homebrew/bin/fnm env --use-on-cd --shell bash)"
      else
        eval "$(/opt/homebrew/bin/fnm env --shell bash)"
      fi
    fi
  fi
}
[[ "$OSTYPE" == *'darwin'* ]] && mac_setup

# Configuración de Linux
linux_setup() {
  # PATH predeterminado en sistemas Unix
  export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  [ -f /etc/bashrc ] && . /etc/bashrc
  ulimit -n 1048576 >/dev/null 2>&1
  for DPATH in /opt/*-linux/bin; do
    [ -d "$DPATH" ] && PATH="$DPATH:$PATH"
  done
  # FNM
  export FNM_VERSION_FILE_STRATEGY=recursive
  FNM_BIN=""
  [ -f "$HOME/.local/share/fnm/fnm" ] && FNM_BIN="$HOME/.local/share/fnm"
  [ -z "$FNM_BIN" ] && [ -f "$HOME/.local/bin/fnm" ] && FNM_BIN="$HOME/.local/bin"
  if [ -n "$FNM_BIN" ]; then
    [[ ":$PATH:" != *":$FNM_BIN:"* ]] && export PATH="$FNM_BIN:$PATH"
    if [ -n "$FNM_MULTISHELL_PATH" ] && [ -d "$FNM_MULTISHELL_PATH/bin" ]; then
      # En un subshell, reutiliza el entorno de fnm que heredaste.
      [[ ":$PATH:" != *":$FNM_MULTISHELL_PATH/bin:"* ]] && export PATH="$FNM_MULTISHELL_PATH/bin:$PATH"
    else
      # Activa --use-on-cd si hay alguna versión instalada. De lo contrario, el hook usa el
      # alias default y pregunta si quieres instalar esa versión.
      if "$FNM_BIN/fnm" list 2>/dev/null | grep -q 'v[0-9]'; then
        eval "$(fnm env --use-on-cd --shell bash)"
      else
        eval "$(fnm env --shell bash)"
      fi
    fi
  fi
  unset FNM_BIN
}
[[ "$OSTYPE" == *'linux'* ]] && linux_setup

# Alias
setup_aliases() {
  __CA="" && ls --color=auto >/dev/null 2>&1 && __CA="--color=auto"
  alias ls="ls $__CA"
  alias ll="ls -ltr"
  alias lld="ls -lUd .*/ */"
  alias l="ls -CF"
  alias l.="ls -lA"
  alias la="ls -A"
  alias grep="grep $__CA"
  alias fgrep="fgrep $__CA"
  alias egrep="egrep $__CA"
  alias tree="tree -C"
  alias hist="history"
}

###########################################################################
# Agrega los directorios de ejecutables del usuario al PATH.
###########################################################################
if [ -d "$HOME/.local/bin" ] && [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
  export PATH="$PATH:$HOME/.local/bin"
fi
if [ "$HOME" != "/" ]; then
  [ -d "$HOME/bin" ] && [[ ":$PATH:" != *":$HOME/bin:"* ]] && PATH="$HOME/bin:$PATH"
fi
###########################################################################

# Carga los alias y la configuración interactiva del usuario.
if [ "$(echo ~)" != "/" ]; then
  # Define los alias si hay una terminal interactiva.
  [ -t 0 ] && setup_aliases
  if [[ $- == *i* && -f ~/.bash_aliases ]]; then . ~/.bash_aliases; fi
  # Carga .bash_common para las sesiones interactivas.
  [ -t 0 ] && [ ! "$__DF_BASH_COMMON" ] && [ -e ~/.bash_common ] && . ~/.bash_common
fi
