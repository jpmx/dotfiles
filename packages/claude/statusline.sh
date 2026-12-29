#!/usr/bin/env bash
# Status line de Claude Code. Lee de stdin el JSON de la sesión y requiere jq.
# Izquierda: modelo y effort · path actual · branch de git · título de sesión.
# Derecha: tokens de contexto usados/máximos y porcentaje · hostname FQDN.
shopt -s extglob
input=$(cat)
IFS=$'\x1f' read -r model effort dir title ctx < <(jq -r '
  def human: if . >= 1000000 then ((. / 100000 + 0.5 | floor) / 10 | tostring) + "M"
             elif . >= 1000 then (. / 1000 + 0.5 | floor | tostring) + "k"
             else tostring end;
  (.context_window // {}) as $c
  | ($c.current_usage // {}
     | (.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0)) as $used
  | [.model.display_name, .effort.level, .workspace.current_dir // .cwd, .session_name,
     (if $c.context_window_size
      then "\($used | human)/\($c.context_window_size | human) \($c.used_percentage // ($used * 100 / $c.context_window_size) | floor)%"
      else null end)]
  | map(. // "") | join("\u001f")' <<<"$input")
[ -z "$dir" ] && dir=$(pwd)

host=$(hostname -f 2>/dev/null || hostname)
branch=$(git -C "$dir" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
  || git -C "$dir" --no-optional-locks rev-parse --short HEAD 2>/dev/null)

# Un color por campo, de la paleta de 256 colores.
yellow=$'\033[38;5;220m' pink=$'\033[38;5;212m' green=$'\033[38;5;114m' blue=$'\033[38;5;75m'
turquoise=$'\033[38;5;80m' orange=$'\033[38;5;208m' lavender=$'\033[38;5;183m' reset=$'\033[0m'
left="$yellow$model$reset${effort:+ $pink$effort$reset} · $green$dir$reset"
if [ -n "$branch" ]; then left+=" · $blue$branch$reset"; fi
if [ -n "$title" ]; then left+=" · $turquoise$title$reset"; fi
right="${ctx:+$orange$ctx$reset · }$lavender$host$reset"

# Relleno hasta el borde derecho, medido sobre el texto sin secuencias de color.
# El margen descuenta el padding horizontal que Claude Code aplica al status line.
margin=4
plain=${left//$'\033['*([0-9;])m/}${right//$'\033['*([0-9;])m/}
pad=$(( ${COLUMNS:-0} - margin - ${#plain} ))
if [ "$pad" -ge 1 ]; then gap=$(printf '%*s' "$pad" ''); else gap=' · '; fi

printf '%s%s%s' "$left" "$gap" "$right"
