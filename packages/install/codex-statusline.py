"""Agrega el status line al TOML de Codex sin reescribir los ajustes personales."""

import json
import sys
import tempfile
from pathlib import Path

try:
    import tomllib
except ImportError:
    sys.exit("La instalación del status line de Codex requiere Python 3.11 o posterior.")

config = Path(sys.argv[1])
original = config.read_bytes()
script = Path("packages/codex/statusline.py").resolve(strict=True)
try:
    data = tomllib.loads(original.decode())
    tui = data.get("tui", {})
    if (
        "status_line" in tui
        or "status_line_provider" in tui
        or "local_statusline" in data.get("mcp_servers", {})
    ):
        sys.exit(0)

    # Las subtablas se pueden agregar aunque ya existan [tui] y [mcp_servers].
    extra = f"""
[tui.status_line_provider]
server = "local_statusline"
tool = "statusline"

[mcp_servers.local_statusline]
command = "python3"
args = ["-I", "-B", "-u", {json.dumps(str(script), ensure_ascii=False)}]
"""
    updated = original + extra.encode()
    tomllib.loads(updated.decode())
except (ValueError, TypeError):
    sys.exit(f"No se pudo integrar el status line en {config} sin modificar ajustes existentes.")

with tempfile.TemporaryDirectory(dir=config.parent) as tmp:
    pending = Path(tmp) / config.name
    pending.write_bytes(updated)
    if config.is_symlink() or config.read_bytes() != original:
        sys.exit(f"El archivo {config} cambió durante la instalación.")
    pending.chmod(config.stat().st_mode & 0o777)
    pending.replace(config)
