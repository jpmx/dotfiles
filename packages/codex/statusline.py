"""Barra de estado de Codex para la sesión visible."""

import json
import re
import subprocess
import sys


URI = "ui://local-statusline/footer"
TOOL = {
    "name": "statusline",
    "title": "Sesión y servidor",
    "description": "Muestra modelo, esfuerzo, ruta, rama, título, uso de contexto y hostname en Codex.",
    "inputSchema": {"type": "object", "properties": {}},
    "_meta": {
        "openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]}
    },
}


def salida(*comando):
    try:
        return subprocess.check_output(
            comando, text=True, errors="replace", stderr=subprocess.DEVNULL, timeout=1
        ).strip()
    except (OSError, subprocess.SubprocessError):
        return ""


HOST = salida("hostname", "-f") or salida("hostname")


def campo(valor, color):
    return {"type": "text", "props": {"color": color}, "children": [valor]}


def abreviar_tokens(valor):
    if valor is None:
        return "—"
    if valor < 1_000:
        return str(valor)
    miles = (valor + 500) // 1_000
    return f"{miles}k" if miles < 1_000 else f"{miles / 1_000:.3g}M"


def render(state):
    thread = state.get("thread", {})
    model = thread.get("model", {})
    name = model.get("display_name") or model.get("id") or "Codex"
    name = re.sub(r"^gpt-([\d.]+)[- ]astra$", r"GPT-\1 Astra", name, flags=re.I)
    effort = model.get("reasoning_level")
    cwd = thread.get("workspace", {}).get("cwd")
    branch = cwd and salida("git", "-C", cwd, "symbolic-ref", "-q", "--short", "HEAD")
    left = [campo(name, "status-model")]
    if effort:
        left.extend([" ", campo(effort, "status-limit")])
    for value, color in (
        (cwd, "status-path"),
        (branch, "status-branch"),
        (thread.get("name"), "status-thread"),
    ):
        if value:
            left.extend([" · ", campo(value, color)])

    context = thread.get("usage", {}).get("context", {})
    used = context.get("used_tokens")
    limit = context.get("context_window_size")
    percent = context.get("used_percentage")
    if percent is None and used is not None and limit:
        percent = 100 * used / limit
    tokens = abreviar_tokens(used)
    maximum = abreviar_tokens(limit or None)

    return {
        "type": "row",
        "props": {"gap": 1},
        "children": [
            {"type": "text", "props": {"maxLines": 1}, "children": left},
            {"type": "spacer"},
            campo(f"{tokens}/{maximum}", "status-usage"),
            campo(f"{percent:.0f}%" if percent is not None else "—%", "status-mode"),
            {"type": "text", "children": ["·"]},
            campo(HOST, "status-metadata"),
        ],
    }


def respond(method, params):
    if method == "initialize":
        return {
            "protocolVersion": "2025-06-18",
            "capabilities": {"tools": {}, "resources": {}},
            "serverInfo": {"name": "local_statusline", "version": "1.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [TOOL]}
    if method == "tools/call":
        if params.get("name") != TOOL["name"]:
            raise ValueError("Unknown tool name")
        return {
            "content": [{"type": "text", "text": f"Recurso de la barra de estado {URI}."}]
        }
    if method == "resources/list":
        return {
            "resources": [
                {"name": "footer", "uri": URI, "mimeType": "application/json"}
            ]
        }
    if method == "resources/templates/list":
        return {"resourceTemplates": []}
    if method == "resources/read":
        if params.get("uri") != URI:
            raise ValueError("Unknown resource URI")
        state = params.get("_meta", {}).get("com.openai/codex-statusline-state", {})
        return {
            "contents": [
                {
                    "uri": URI,
                    "mimeType": "application/json",
                    "text": json.dumps(render(state), ensure_ascii=False),
                }
            ]
        }
    raise KeyError(method)


def main():
    for line in sys.stdin.buffer:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if not isinstance(request, dict) or not isinstance(
                request.get("method"), str
            ):
                reply["error"] = {"code": -32600, "message": "Invalid request"}
            elif "id" not in request:
                continue
            else:
                reply["id"] = request["id"]
                reply["result"] = respond(request["method"], request.get("params", {}))
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method not found"}
        except (TypeError, ValueError, AttributeError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    main()
