# Prompt de Git para Bash y Zsh.
#
# Copyright (C) 2006,2007 Shawn O. Pearce <spearce@spearce.org>
# Se distribuye bajo la GNU General Public License, versión 2.0.
#
# Este script muestra el estado del repositorio en el prompt.
#
# Para activarlo, sigue estos pasos.
#
# 1) Copia el archivo a ~/.git-prompt.sh o a la ruta que prefieras.
# 2) Cárgalo desde .bashrc, .zshrc o .profile con esta línea:
#     . ~/.git-prompt.sh
# 3a) Puedes llamar a __git_ps1 desde PS1 mediante sustitución de comandos. El argumento
# opcional define el formato.
#     Bash: PS1='[\u@\h \W$(__git_ps1 " (%s)")]\$ '
#     Zsh:  setopt PROMPT_SUBST ; PS1='[%n@%m %c$(__git_ps1 " (%s)")]$ '
# 3b) Para agilizar el prompt, llama a __git_ps1 desde PROMPT_COMMAND en Bash o desde
# precmd() en Zsh. Los dos argumentos rodean el estado de Git con un prefijo y un sufijo. Un
# tercer argumento opcional ajusta el formato de la rama con printf.
#     Bash: PROMPT_COMMAND='__git_ps1 "\u@\h:\w" "\\\$ "'
#     Zsh:  precmd () { __git_ps1 "%n" ":%~$ " "|%s" }
# El ejemplo de Bash muestra usuario, host y directorio antes del estado de Git. El de Zsh
# pone el estado entre el usuario y el directorio.
#
# Más abajo se describe la compatibilidad con otras shells.
#
# El estado aparece dentro de un repositorio Git. El marcador %s indica dónde mostrarlo.
#
# El prompt incluye el nombre de la rama actual.
#
# Asigna un valor no vacío a GIT_PS1_SHOWDIRTYSTATE para mostrar los cambios fuera del
# staging area (*) y los que ya están en staging (+) junto a la rama. Puedes ajustar
# bash.showDirtyState por repositorio. Al activar GIT_PS1_SHOWDIRTYSTATE, su valor
# predeterminado es true.
#
# Con GIT_PS1_SHOWSTASHSTATE activo, el símbolo $ junto a la rama indica que hay cambios en
# el stash.
#
# Con GIT_PS1_SHOWUNTRACKEDFILES activo, % indica que hay archivos sin seguimiento. La
# opción bash.showUntrackedFiles permite ajustarlo por repositorio y toma el valor true al
# activar la variable.
#
# Usa GIT_PS1_SHOWUPSTREAM="auto" para comparar HEAD con su upstream. El símbolo < indica
# que faltan commits locales, > que hay commits por enviar, <> que ambos lados tienen
# commits propios y = que coinciden. Esta variable acepta opciones separadas por espacios.
#
#     verbose   Muestra cuántos commits hay por enviar (+) o recibir (-).
#     name      En modo verbose, agrega el nombre abreviado del upstream.
#     legacy    Evita --count para versiones antiguas de git rev-list.
#     git       Compara HEAD con @{upstream}.
#     svn       Compara HEAD con el upstream de SVN.
#
# Por defecto, __git_ps1 compara HEAD con el upstream de SVN si encuentra uno. En los demás
# casos usa @{upstream}. Puedes ajustar GIT_PS1_SHOWUPSTREAM por repositorio con
# bash.showUpstream.
#
# GIT_PS1_STATESEPARATOR define el separador entre la rama y sus indicadores. El valor
# predeterminado es un espacio.
#
# Durante un merge, rebase, revert, cherry-pick o bisect, el prompt identifica la operación
# en curso después de una barra vertical.
#
# Un sparse checkout se indica con "|SPARSE". Define GIT_PS1_COMPRESSSPARSESTATE para
# mostrar solo "?" o GIT_PS1_OMITSPARSESTATE para ocultar el indicador.
#
# Asigna "yes" a GIT_PS1_SHOWCONFLICTSTATE para mostrar "|CONFLICTO" mientras queden
# conflictos por resolver.
#
# GIT_PS1_DESCRIBE_STYLE controla cómo se identifica el commit cuando HEAD está en modo
# detached.
#
#     contains   Usa un tag anotado posterior (v1.6.3.2~35).
#     branch     Usa un tag o una rama posterior (master~4).
#     describe   Usa un tag anotado anterior (v1.6.3.1-13-gdd42c2f).
#     tag        Acepta cualquier tag anterior (v1.6.3.1-13-gdd42c2f).
#     default    Usa el tag que coincida exactamente.
#
# Activa GIT_PS1_SHOWCOLORHINTS para distinguir los cambios con los colores de "git status
# -sb".
#
# Activa GIT_PS1_HIDE_IF_PWD_IGNORED para omitir el estado si Git ignora el directorio
# actual. Para mostrarlo en un repositorio específico, configura bash.hideIfPwdIgnored en
# false.
#
# Compatibilidad con otras shells
#
# Se requiere una shell compatible con POSIX que admita "local". Funciona incluso con pdksh.
# ksh93 carece de "local".
#
# Carga el script una vez al iniciar la shell con '. path/to/git-prompt.sh' y define las
# variables GIT_PS1* que necesites. Puedes invocar $(__git_ps1) en PS1 con cero o un
# argumento, o llamar a __git_ps1 con dos o tres argumentos antes de cada prompt para que
# asigne PS1.
#
# En algunas shells hay que activar la sustitución de comandos en PS1 para usar el primer
# método.
#
# Los bytes 1 y 2 (SOH y STX) delimitan las secuencias de color SGR. Bash y Readline les
# asignan ancho cero al calcular la posición del cursor para que la edición del comando
# coincida con lo que se ve en pantalla.
#
# GIT_PS1_COLOR_PRE y GIT_PS1_COLOR_POST permiten cambiar esos delimitadores. Déjalos vacíos
# para omitirlos. Algunas shells reconocen '\[' y '\]' en PS1. Su interpretación puede
# variar al usar sustitución de comandos.
#
# Si la shell no reconoce los delimitadores y el cursor se desfasa con los colores activos,
# coloca el estado de Git en una línea anterior a la de captura.
#     PS1='\n\w \u@\h$(__git_ps1 " (%s)")\n\$ '

# Comprueba si printf admite -v.
__git_printf_supports_v=
printf -v __git_printf_supports_v -- '%s' yes >/dev/null 2>&1

# Equivale a __git_SOH=$'\001' y también funciona en shells que carecen de esa sintaxis.
eval "$(printf '
	__git_SOH="\001" __git_STX="\002" __git_ESC="\033"
	__git_LF="\n" __git_CRLF="\r\n"
')"

# Guarda en $p la diferencia respecto al upstream para GIT_PS1_SHOWUPSTREAM.
__git_ps1_show_upstream ()
{
	local key value
	local svn_remotes="" svn_url_pattern="" count n
	local upstream_type=git legacy="" verbose="" name=""
	local LF="$__git_LF"

	# Lee las opciones relevantes de git config.
	local output="$(git config -z --get-regexp '^(svn-remote\..*\.url|bash\.showupstream)$' 2>/dev/null | tr '\0\n' '\n ')"
	while read -r key value; do
		case "$key" in
		bash.showupstream)
			GIT_PS1_SHOWUPSTREAM="$value"
			if [ -z "${GIT_PS1_SHOWUPSTREAM}" ]; then
				p=""
				return
			fi
			;;
		svn-remote.*.url)
			svn_remotes=${svn_remotes}${value}${LF}  # URI\nURI\n...
			svn_url_pattern="$svn_url_pattern\\|$value"
			upstream_type=svn+git # usa SVN como upstream si está disponible y Git en los demás casos
			;;
		esac
	done <<-OUTPUT
		$output
	OUTPUT

	# Interpreta los valores de configuración.
	local option
	for option in ${GIT_PS1_SHOWUPSTREAM-}; do
		case "$option" in
		git|svn) upstream_type="$option" ;;
		verbose) verbose=1 ;;
		legacy)  legacy=1  ;;
		name)    name=1 ;;
		esac
	done

	# Identifica el tipo de upstream.
	case "$upstream_type" in
	git)    upstream_type="@{upstream}" ;;
	svn*)
		# Para resolver el upstream de SVN, consulta los remotes configurados en $svn_remotes,
		# busca su commit más reciente y confirma el origen. Usa $GIT_SVN_ID si está definido o
		# "git-svn" de forma predeterminada.

		# Extrae el upstream de la línea "git-svn-id: UPSTRM@N HASH" del mensaje del commit, como
		# hace git-svn.
		local svn_upstream="$(
			git log --first-parent -1 \
				--grep="^git-svn-id: \(${svn_url_pattern#??}\)" 2>/dev/null
		)"

		if [ -n "$svn_upstream" ]; then
			# Extrae la URI si --grep encontró la última línea.
			svn_upstream=${svn_upstream##*$LF}  # última línea
			svn_upstream=${svn_upstream#*: }    # UPSTRM@N HASH
			svn_upstream=${svn_upstream%@*}     # UPSTRM

			case ${LF}${svn_remotes} in
			*"${LF}${svn_upstream}${LF}"*)
				# La última línea corresponde a un remote configurado. Usa el nombre de rama
				# predeterminado en checkouts sin layout de SVN.
				upstream_type=${GIT_SVN_ID:-git-svn}
				;;
			*)
				# El mensaje menciona un remote configurado en otra línea. Comprueba que svn_upstream
				# sea válido.
				upstream_type=${svn_upstream#/}
				;;
			esac
		elif [ "svn+git" = "$upstream_type" ]; then
			upstream_type="@{upstream}"
		fi
		;;
	esac

	# Cuenta los commits locales y los pendientes del upstream.
	if [ -z "$legacy" ]; then
		count="$(git rev-list --count --left-right \
				"$upstream_type"...HEAD 2>/dev/null)"
	else
		# Reproduce el resultado de --count en versiones antiguas de Git.
		local commits
		if commits="$(git rev-list --left-right "$upstream_type"...HEAD 2>/dev/null)"
		then
			local commit behind=0 ahead=0
			for commit in $commits
			do
				case "$commit" in
				"<"*) behind=$((behind+1)) ;;
				*)    ahead=$((ahead+1))   ;;
				esac
			done
			count="$behind	$ahead"
		else
			count=""
		fi
	fi

	# Calcula el indicador del prompt.
	if [ -z "$verbose" ]; then
		case "$count" in
		"") # sin upstream
			p="" ;;
		"0	0") # al día con el upstream
			p="=" ;;
		"0	"*) # por delante del upstream
			p=">" ;;
		*"	0") # por detrás del upstream
			p="<" ;;
		*)	    # el historial divergió del upstream
			p="<>" ;;
		esac
	else # en modo detallado se usa upstream en lugar de p
		case "$count" in
		"") # sin upstream
			upstream="" ;;
		"0	0") # al día con el upstream
			upstream="|u=" ;;
		"0	"*) # por delante del upstream
			upstream="|u+${count#0	}" ;;
		*"	0") # por detrás del upstream
			upstream="|u-${count%	0}" ;;
		*)	    # el historial divergió del upstream
			upstream="|u+${count#*	}-${count%	*}" ;;
		esac
		if [ -n "$count" ] && [ -n "$name" ]; then
			__git_ps1_upstream_name=$(git rev-parse \
				--abbrev-ref "$upstream_type" 2>/dev/null)
			if [ "$pcmode" = yes ] && [ "$ps1_expanded" = yes ]; then
				upstream="$upstream \${__git_ps1_upstream_name}"
			else
				upstream="$upstream ${__git_ps1_upstream_name}"
				# Limpia la variable auxiliar del entorno del usuario.
				unset __git_ps1_upstream_name
			fi
		fi
	fi

}

# Agrega colores a las variables que usa __git_ps1 para construir el prompt. Cada segmento
# restaura su color al terminar.
__git_ps1_colorize_gitstring ()
{
	if [ -n "${ZSH_VERSION-}" ]; then
		local c_red='%F{red}'
		local c_green='%F{green}'
		local c_lblue='%F{blue}'
		local c_clear='%f'
	else
		# Bash y Readline usan \001 (SOH) y \002 (STX) para excluir las secuencias de escape del
		# ancho visible del prompt.
		local c_pre="${GIT_PS1_COLOR_PRE-$__git_SOH}${__git_ESC}["
		local c_post="m${GIT_PS1_COLOR_POST-$__git_STX}"

		local c_red="${c_pre}31${c_post}"
		local c_green="${c_pre}32${c_post}"
		local c_lblue="${c_pre}1;34${c_post}"
		local c_clear="${c_pre}0${c_post}"
	fi
	local bad_color="$c_red"
	local ok_color="$c_green"
	local flags_color="$c_lblue"

	local branch_color=""
	if [ "$detached" = no ]; then
		branch_color="$ok_color"
	else
		branch_color="$bad_color"
	fi
	if [ -n "$c" ]; then
		c="$branch_color$c$c_clear"
	fi
	b="$branch_color$b$c_clear"

	if [ -n "$w" ]; then
		w="$bad_color$w$c_clear"
	fi
	if [ -n "$i" ]; then
		i="$ok_color$i$c_clear"
	fi
	if [ -n "$s" ]; then
		s="$flags_color$s$c_clear"
	fi
	if [ -n "$u" ]; then
		u="$bad_color$u$c_clear"
	fi
}

# __git_eread lee la primera línea de un archivo. Recibe primero la ruta y después el nombre
# de la variable de destino.
__git_eread ()
{
	test -r "$1" && IFS=$__git_CRLF read -r "$2" <"$1"
}

# Detecta un cherry-pick o revert en curso. Un git commit que resuelve un conflicto a mitad
# de la secuencia puede eliminar CHERRY_PICK_HEAD o REVERT_HEAD. En ese caso consulta el
# archivo todo.
__git_sequencer_status ()
{
	local todo
	if test -f "$g/CHERRY_PICK_HEAD"
	then
		r="|CHERRY-PICK"
		return 0;
	elif test -f "$g/REVERT_HEAD"
	then
		r="|REVERT"
		return 0;
	elif __git_eread "$g/sequencer/todo" todo
	then
		case "$todo" in
		p[\ \	]|pick[\ \	]*)
			r="|CHERRY-PICK"
			return 0
		;;
		revert[\ \	]*)
			r="|REVERT"
			return 0
		;;
		esac
	fi
	return 1
}

# Desde PS1, __git_ps1 acepta cero argumentos o un formato opcional. La sustitución de
# comandos imprime el estado y el nombre de la rama.
#
# Desde PROMPT_COMMAND, __git_ps1 construye PS1 con dos o tres argumentos. El primero va
# antes del estado y el segundo después. El tercero permite definir el formato con printf.
# En este modo, GIT_PS1_SHOWCOLORHINTS=true activa los colores.
__git_ps1 ()
{
	# Conserva el código de salida.
	local exit="$?"
	local pcmode=no
	local detached=no
	local ps1pc_start='\u@\h:\w '
	local ps1pc_end='\$ '
	local printf_format=' (%s)'

	case "$#" in
		2|3)	pcmode=yes
			ps1pc_start="$1"
			ps1pc_end="$2"
			printf_format="${3:-$printf_format}"
			# Inicializa PS1 para poder salir de inmediato si se omite el estado de Git.
			PS1="$ps1pc_start$ps1pc_end"
		;;
		0|1)	printf_format="${1:-$printf_format}"
		;;
		*)	return "$exit"
		;;
	esac

	# ps1_expanded vale yes si la shell expande las variables de PS1 al dibujar el prompt.
	#
	# Bash expande PS1 si promptvars está activo. Zsh necesita PROMPT_SUBST. Las shells POSIX
	# expanden PS1 por defecto.
	#
	# Cuando la shell expande PS1, insertar literalmente un nombre de ref permite que la shell
	# interprete su contenido como un comando.
	#
	# Guarda la ref en una variable global del espacio __git_ps1_* y usa la referencia a esa
	# variable en PS1. Así evitas colisiones con las variables del usuario.
	#
	#     __git_ps1_foo=$(do_something_to_get_ref_name)
	#     PS1="...\${__git_ps1_foo}..."
	#
	# Si la shell muestra PS1 sin expandirlo, inserta directamente el nombre de la ref.
	#
	# Esta variable solo interviene en modo pcmode.
	#
	# Se presupone la expansión de PS1 según POSIX hasta identificar la configuración de la
	# shell. Esta opción también protege a quienes usan otras shells.
	#
	local ps1_expanded=yes
	[ -z "${ZSH_VERSION-}" ] || eval '[[ -o PROMPT_SUBST ]]' || ps1_expanded=no
	[ -z "${BASH_VERSION-}" ] || shopt -q promptvars || ps1_expanded=no

	local repo_info rev_parse_exit_code
	repo_info="$(git rev-parse --git-dir --is-inside-git-dir \
		--is-bare-repository --is-inside-work-tree --show-ref-format \
		--short HEAD 2>/dev/null)"
	rev_parse_exit_code="$?"

	if [ -z "$repo_info" ]; then
		return "$exit"
	fi

	local LF="$__git_LF"
	local short_sha=""
	if [ "$rev_parse_exit_code" = "0" ]; then
		short_sha="${repo_info##*$LF}"
		repo_info="${repo_info%$LF*}"
	fi
	local ref_format="${repo_info##*$LF}"
	repo_info="${repo_info%$LF*}"
	local inside_worktree="${repo_info##*$LF}"
	repo_info="${repo_info%$LF*}"
	local bare_repo="${repo_info##*$LF}"
	repo_info="${repo_info%$LF*}"
	local inside_gitdir="${repo_info##*$LF}"
	local g="${repo_info%$LF*}"

	if [ "true" = "$inside_worktree" ] &&
	   [ -n "${GIT_PS1_HIDE_IF_PWD_IGNORED-}" ] &&
	   [ "$(git config --bool bash.hideIfPwdIgnored)" != "false" ] &&
	   git check-ignore -q .
	then
		return "$exit"
	fi

	local sparse=""
	if [ -z "${GIT_PS1_COMPRESSSPARSESTATE-}" ] &&
	   [ -z "${GIT_PS1_OMITSPARSESTATE-}" ] &&
	   [ "$(git config --bool core.sparseCheckout)" = "true" ]; then
		sparse="|SPARSE"
	fi

	local r=""
	local b=""
	local step=""
	local total=""
	if [ -d "$g/rebase-merge" ]; then
		__git_eread "$g/rebase-merge/head-name" b
		__git_eread "$g/rebase-merge/msgnum" step
		__git_eread "$g/rebase-merge/end" total
		r="|REBASE"
	else
		if [ -d "$g/rebase-apply" ]; then
			__git_eread "$g/rebase-apply/next" step
			__git_eread "$g/rebase-apply/last" total
			if [ -f "$g/rebase-apply/rebasing" ]; then
				__git_eread "$g/rebase-apply/head-name" b
				r="|REBASE"
			elif [ -f "$g/rebase-apply/applying" ]; then
				r="|AM"
			else
				r="|AM/REBASE"
			fi
		elif [ -f "$g/MERGE_HEAD" ]; then
			r="|MERGE"
		elif __git_sequencer_status; then
			:
		elif [ -f "$g/BISECT_LOG" ]; then
			r="|BISECT"
		fi

		if [ -n "$b" ]; then
			:
		elif [ -h "$g/HEAD" ]; then
			# HEAD es un symlink que apunta a una ref simbólica.
			b="$(git symbolic-ref HEAD 2>/dev/null)"
		else
			local head=""

			case "$ref_format" in
			files)
				if ! __git_eread "$g/HEAD" head; then
					return "$exit"
				fi

				case $head in
				"ref: "*)
					head="${head#ref: }"
					;;
				*)
					head=""
				esac
				;;
			*)
				head="$(git symbolic-ref HEAD 2>/dev/null)"
				;;
			esac

			if test -z "$head"; then
				detached=yes
				b="$(
				case "${GIT_PS1_DESCRIBE_STYLE-}" in
				(contains)
					git describe --contains HEAD ;;
				(branch)
					git describe --contains --all HEAD ;;
				(tag)
					git describe --tags HEAD ;;
				(describe)
					git describe HEAD ;;
				(* | default)
					git describe --tags --exact-match HEAD ;;
				esac 2>/dev/null)" ||

				b="$short_sha..."
				b="($b)"
			else
				b="$head"
			fi
		fi
	fi

	if [ -n "$step" ] && [ -n "$total" ]; then
		r="$r $step/$total"
	fi

	local conflict="" # indica si quedan conflictos por resolver
	if [ "${GIT_PS1_SHOWCONFLICTSTATE-}" = "yes" ] &&
	   [ "$(git ls-files --unmerged 2>/dev/null)" ]; then
		conflict="|CONFLICTO"
	fi

	local w=""
	local i=""
	local s=""
	local u=""
	local h=""
	local c=""
	local p="" # estado resumido del upstream
	local upstream="" # estado detallado del upstream

	if [ "true" = "$inside_gitdir" ]; then
		if [ "true" = "$bare_repo" ]; then
			c="BARE:"
		else
			b="GIT_DIR!"
		fi
	elif [ "true" = "$inside_worktree" ]; then
		if [ -n "${GIT_PS1_SHOWDIRTYSTATE-}" ] &&
		   [ "$(git config --bool bash.showDirtyState)" != "false" ]
		then
			git diff --no-ext-diff --quiet || w="*"
			git diff --no-ext-diff --cached --quiet || i="+"
			if [ -z "$short_sha" ] && [ -z "$i" ]; then
				i="#"
			fi
		fi
		if [ -n "${GIT_PS1_SHOWSTASHSTATE-}" ] &&
		   git rev-parse --verify --quiet refs/stash >/dev/null
		then
			s="$"
		fi

		if [ -n "${GIT_PS1_SHOWUNTRACKEDFILES-}" ] &&
		   [ "$(git config --bool bash.showUntrackedFiles)" != "false" ] &&
		   git ls-files --others --exclude-standard --directory --no-empty-directory --error-unmatch -- ':/*' >/dev/null 2>/dev/null
		then
			u="%${ZSH_VERSION+%}"
		fi

		if [ -n "${GIT_PS1_COMPRESSSPARSESTATE-}" ] &&
		   [ "$(git config --bool core.sparseCheckout)" = "true" ]; then
			h="?"
		fi

		if [ -n "${GIT_PS1_SHOWUPSTREAM-}" ]; then
			__git_ps1_show_upstream
		fi
	fi

	local z="${GIT_PS1_STATESEPARATOR- }"

	b=${b##refs/heads/}
	if [ "$pcmode" = yes ] && [ "$ps1_expanded" = yes ]; then
		__git_ps1_branch_name=$b
		b="\${__git_ps1_branch_name}"
	fi

	if [ -n "${GIT_PS1_SHOWCOLORHINTS-}" ]; then
		__git_ps1_colorize_gitstring
	fi

	local f="$h$w$i$s$u$p"
	local gitstring="$c$b${f:+$z$f}${sparse}$r${upstream}${conflict}"

	if [ "$pcmode" = yes ]; then
		if [ "${__git_printf_supports_v-}" != yes ]; then
			gitstring=$(printf -- "$printf_format" "$gitstring")
		else
			printf -v gitstring -- "$printf_format" "$gitstring"
		fi
		PS1="$ps1pc_start$gitstring$ps1pc_end"
	else
		printf -- "$printf_format" "$gitstring"
	fi

	return "$exit"
}
