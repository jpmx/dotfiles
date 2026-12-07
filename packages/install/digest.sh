# shellcheck shell=bash
# Calcula el hash de stdin en macOS y Linux, incluso en sistemas sin Git.
digest() {
  if command -v "sha${1}sum" >/dev/null; then
    "sha${1}sum" | awk '{print $1}'
  elif command -v shasum >/dev/null; then
    shasum -a "$1" | awk '{print $1}'
  else
    openssl dgst "-sha$1" | awk '{print $NF}'
  fi
}
