# Compara una plantilla del repo con un archivo que puede incluir líneas personales al
# final. El prefijo puede estar intacto o tener una sola edición.
# Los encabezados anteriores a la traducción identifican los mismos perfiles.
FNR == 2 {
  if ($0 == "# ~/.ssh/config for Darwin") $0 = "# ~/.ssh/config para macOS"
  if ($0 == "# ~/.ssh/config for Linux Clients") $0 = "# ~/.ssh/config para Linux de escritorio"
  if ($0 == "# ~/.ssh/config for Linux Servers") $0 = "# ~/.ssh/config para servidores Linux"
}
NR == FNR { stock[++n] = $0; next }
{ line[++m] = $0 }
END {
  for (i = 1; i <= n && i <= m && stock[i] == line[i]; i++) {}
  if (i <= 3) exit 1
  if (i > n) {
    for (; i <= m; i++) print line[i]
    exit 0
  }
  for (kind = 0; kind < 3; kind++) {
    # Prueba reemplazar, insertar o quitar la primera línea que difiere.
    take = (kind != 2); drop = (kind != 1)
    if ((take && i > m) || (drop && boundary(stock[i])) || (take && boundary(line[i]))) continue
    j = i + drop; k = i + take
    while (j <= n && k <= m && stock[j] == line[k]) {j++; k++}
    if (j <= n) continue
    if (take) print line[i]
    for (; k <= m; k++) print line[k]
    exit 0
  }
  exit 1
}
function boundary(s) { return tolower(s) ~ /^[ \t]*(host|match|include)[ \t=]/ }
