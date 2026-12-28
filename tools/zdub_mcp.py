"""Z-Dub Studio MCP server (stdio JSON-RPC 2.0, Python 3.10+ stdlib only).

Implements initialize, notifications/initialized, ping, tools/list, tools/call.
Default editor-side integration is Z-AgentHub; any standard MCP client
(LM Studio, Claude Desktop, Cursor, custom host) can launch it the same way.

Run:  python -X utf8 tools/zdub_mcp.py [--config settings.ini]
"""

from __future__ import annotations

import argparse
import json
import sys
import traceback
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import zdub_core as core  # noqa: E402

PROTOCOL_VERSION = "2024-11-05"

TOOLS: list[dict[str, Any]] = [
    {
        "name": "zdub_server_info",
        "description": "Return Z-Dub Studio MCP server version, defaults, voices and supported languages.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    {
        "name": "zdub_detect_dependencies",
        "description": "Check local availability of FFmpeg, ASR, translation and TTS components from settings.ini.",
        "inputSchema": {
            "type": "object",
            "properties": {"config": {"type": "string", "description": "optional settings.ini path"}},
            "additionalProperties": False,
        },
    },
    {
        "name": "zdub_translate_video",
        "description": "Translate and dub a local video into target language audio plus subtitles (MP4 + SRT), using local ASR, OPUS-MT and Kokoro TTS.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "input": {"type": "string", "description": "local path to mp4/mkv/mov/wav/mp3"},
                "outdir": {"type": "string", "description": "optional job output directory"},
                "source_lang": {"type": "string", "enum": core.SOURCE_LANGS, "default": "auto"},
                "target_lang": {"type": "string", "enum": core.TARGET_LANGS, "default": "zh"},
                "voice": {"type": "string", "enum": core.VOICES, "default": "3"},
                "timeout_seconds": {"type": "integer", "minimum": 10, "maximum": 3600, "default": 900},
                "config": {"type": "string", "description": "optional settings.ini path"},
            },
            "required": ["input"],
            "additionalProperties": False,
        },
    },
    {
        "name": "zdub_get_job_status",
        "description": "Read status, stage progress, subtitle cues and produced files of a Z-Dub Studio job directory.",
        "inputSchema": {
            "type": "object",
            "properties": {"job_dir": {"type": "string"}},
            "required": ["job_dir"],
            "additionalProperties": False,
        },
    },
    {
        "name": "zdub_export_srt",
        "description": "Export target.srt from a finished job directory and return its path and content.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "job_dir": {"type": "string"},
                "output": {"type": "string", "description": "optional destination .srt path or directory"},
            },
            "required": ["job_dir"],
            "additionalProperties": False,
        },
    },
]


def _tool_result(payload: Any, is_error: bool = False) -> dict[str, Any]:
    return {
        "content": [{"type": "text", "text": json.dumps(payload, ensure_ascii=False)}],
        "isError": bool(is_error),
    }


def _bad_params(message: str) -> dict[str, Any]:
    return _tool_result({"ok": False, "error": "invalid_arguments", "message": message}, True)


def _need_str(args: dict[str, Any], key: str) -> str | None:
    val = args.get(key)
    if not isinstance(val, str) or not val.strip():
        return None
    return val.strip()


def call_tool(name: str, args: dict[str, Any], default_config: str | None) -> dict[str, Any]:
    if not isinstance(args, dict):
        return _bad_params("arguments must be an object")
    try:
        if name == "zdub_server_info":
            return _tool_result(core.server_info(default_config))
        if name == "zdub_detect_dependencies":
            cfg = _need_str(args, "config") or default_config
            return _tool_result(core.detect_dependencies(core.load_settings(cfg)))
        if name == "zdub_translate_video":
            inp = _need_str(args, "input")
            if inp is None:
                return _bad_params("input is required and must be a non-empty string")
            timeout = args.get("timeout_seconds", 900)
            if not isinstance(timeout, int) or timeout < 10 or timeout > 3600:
                return _bad_params("timeout_seconds must be an integer between 10 and 3600")
            res = core.run_job(
                inp,
                outdir=args.get("outdir"),
                source_lang=args.get("source_lang"),
                target_lang=args.get("target_lang"),
                voice=(str(args["voice"]) if args.get("voice") is not None else None),
                config=args.get("config") or default_config,
                timeout_seconds=timeout,
            )
            return _tool_result(res, not bool(res.get("ok")))
        if name == "zdub_get_job_status":
            jd = _need_str(args, "job_dir")
            if jd is None:
                return _bad_params("job_dir is required")
            res = core.job_status(jd)
            return _tool_result(res, not bool(res.get("ok")))
        if name == "zdub_export_srt":
            jd = _need_str(args, "job_dir")
            if jd is None:
                return _bad_params("job_dir is required")
            res = core.export_srt(jd, args.get("output"))
            return _tool_result(res, not bool(res.get("ok")))
        return _tool_result({"ok": False, "error": "unknown_tool", "message": "unknown tool: " + name}, True)
    except Exception as exc:  # keep server alive on tool failures
        return _tool_result({"ok": False, "error": "internal_error",
                             "message": "%s: %s" % (type(exc).__name__, exc),
                             "trace": traceback.format_exc(limit=3)}, True)


def handle_message(msg: dict[str, Any], default_config: str | None) -> dict[str, Any] | None:
    method = msg.get("method")
    msg_id = msg.get("id")
    is_notification = "id" not in msg or msg_id is None
    if method == "initialize":
        params = msg.get("params") or {}
        proto = params.get("protocolVersion") or PROTOCOL_VERSION
        result = {
            "protocolVersion": proto,
            "capabilities": {"tools": {"listChanged": False}},
            "serverInfo": {"name": core.SERVER_NAME + "-mcp", "version": core.VERSION},
            "instructions": "Local video translation and dubbing tools. Call zdub_detect_dependencies first, then zdub_translate_video with a local input path.",
        }
        return None if is_notification else {"jsonrpc": "2.0", "id": msg_id, "result": result}
    if method in ("notifications/initialized", "initialized"):
        return None
    if method == "ping":
        return None if is_notification else {"jsonrpc": "2.0", "id": msg_id, "result": {}}
    if method == "tools/list":
        result = {"tools": TOOLS}
        return None if is_notification else {"jsonrpc": "2.0", "id": msg_id, "result": result}
    if method == "tools/call":
        params = msg.get("params") or {}
        tname = params.get("name")
        targs = params.get("arguments") or {}
        if not isinstance(tname, str) or not tname:
            return None if is_notification else {
                "jsonrpc": "2.0", "id": msg_id,
                "error": {"code": -32602, "message": "Invalid params: missing tool name"}}
        result = call_tool(tname, targs if isinstance(targs, dict) else {}, default_config)
        return None if is_notification else {"jsonrpc": "2.0", "id": msg_id, "result": result}
    if method in ("resources/list", "prompts/list"):
        result = {"resources": []} if method == "resources/list" else {"prompts": []}
        return None if is_notification else {"jsonrpc": "2.0", "id": msg_id, "result": result}
    if is_notification:
        return None
    return {"jsonrpc": "2.0", "id": msg_id,
            "error": {"code": -32601, "message": "Method not found: %s" % method}}


def _read_message(stream) -> dict[str, Any] | None:
    """Read one JSON-RPC message: newline-delimited JSON, or LSP-style headers."""
    while True:
        line = stream.readline()
        if not line:
            return None
        if isinstance(line, bytes):
            text = line.decode("utf-8", errors="replace")
        else:
            text = line
        text = text.strip()
        if not text:
            continue
        if text.lower().startswith("content-length:"):
            try:
                length = int(text.split(":", 1)[1].strip())
            except ValueError:
                continue
            # consume headers until blank line
            while True:
                h = stream.readline()
                if not h:
                    return None
                if isinstance(h, bytes):
                    h = h.decode("utf-8", errors="replace")
                if h.strip() == "":
                    break
            body = stream.read(length)
            if isinstance(body, bytes):
                body = body.decode("utf-8", errors="replace")
            return json.loads(body)
        try:
            return json.loads(text)
        except Exception:
            continue


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="zdub-mcp", description="Z-Dub Studio MCP stdio server")
    ap.add_argument("--config", default=None, help="path to settings.ini")
    args = ap.parse_args(argv)
    stdin = sys.stdin.buffer
    stdout = sys.stdout.buffer
    while True:
        try:
            msg = _read_message(stdin)
        except Exception:
            break
        if msg is None:
            break
        if not isinstance(msg, dict):
            continue
        try:
            resp = handle_message(msg, args.config)
        except Exception as exc:
            resp = {"jsonrpc": "2.0", "id": msg.get("id"), "error": {"code": -32603, "message": str(exc)}}
        if resp is not None:
            data = (json.dumps(resp, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
            stdout.write(data)
            stdout.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())