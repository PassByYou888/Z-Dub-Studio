"""Z-Dub Studio shared core helpers for CLI and MCP entry points.

Python 3.10+ standard library only. Reads the same settings.ini as the LCL GUI
(bin/settings.ini next to the executable, or --config / ZDUB_CONFIG) and drives
tools/zub_slice.py as the single translation/dubbing pipeline.
"""

from __future__ import annotations

import configparser
import json
import os
import shutil
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any

VERSION = "0.3.0"
SERVER_NAME = "z-dub-studio"

PATH_KEYS = [
    "ffmpeg",
    "ffprobe",
    "asr_dir",
    "asr_python",
    "asr_lab_root",
    "tts_dir",
    "tts_python",
    "tts_lab_root",
    "ct2_python",
    "ct2_translate",
    "repo_dir",
    "worker_python",
    "output_root",
]
GENERAL_KEYS = ["source_lang", "target_lang", "voice", "theme"]
VOICES = ["3", "10", "50", "4"]
SOURCE_LANGS = ["auto", "en", "zh"]
TARGET_LANGS = ["zh", "en"]


def repo_root() -> Path:
    env = os.environ.get("ZDUB_REPO", "").strip()
    if env:
        return Path(env).expanduser().resolve()
    return Path(__file__).resolve().parent.parent


def default_config_path() -> Path:
    env = os.environ.get("ZDUB_CONFIG", "").strip()
    if env:
        return Path(env).expanduser().resolve()
    root = repo_root()
    for cand in (root / "bin" / "settings.ini", root / "settings.ini"):
        if cand.is_file():
            return cand
    return root / "bin" / "settings.ini"


def _resolve_path(value: str, root: Path) -> str:
    value = (value or "").strip()
    if not value:
        return ""
    p = Path(value).expanduser()
    if not p.is_absolute():
        p = root / p
    return str(p)


def load_settings(config_path: str | os.PathLike | None = None) -> dict[str, Any]:
    root = repo_root()
    cfg_path = Path(config_path).expanduser().resolve() if config_path else default_config_path()
    parser = configparser.ConfigParser(interpolation=None)
    if cfg_path.is_file():
        try:
            parser.read(cfg_path, encoding="utf-8-sig")
        except Exception:
            parser.read(cfg_path, encoding="utf-8", errors="replace")
    paths: dict[str, str] = {}
    for key in PATH_KEYS:
        raw = ""
        if parser.has_option("paths", key):
            raw = parser.get("paths", key)
        env_value = os.environ.get("ZUB_" + key.upper(), "")
        if env_value and not raw:
            raw = env_value
        paths[key] = _resolve_path(raw, root)
    general: dict[str, str] = {}
    for key in GENERAL_KEYS:
        val = parser.get("general", key) if parser.has_option("general", key) else ""
        general[key] = val.strip()
    if not paths["repo_dir"]:
        paths["repo_dir"] = str(root)
    if not paths["output_root"]:
        paths["output_root"] = str(root / "bin" / "outputs")
    if not paths["worker_python"]:
        paths["worker_python"] = sys.executable
    if not paths["ffmpeg"]:
        paths["ffmpeg"] = "ffmpeg"
    if not paths["ffprobe"]:
        paths["ffprobe"] = "ffprobe"
    if general["source_lang"] not in SOURCE_LANGS:
        general["source_lang"] = "auto"
    if general["target_lang"] not in TARGET_LANGS:
        general["target_lang"] = "zh"
    if general["voice"] not in VOICES:
        general["voice"] = "3"
    if general["theme"] not in ("light", "dark"):
        general["theme"] = "light"
    return {
        "config_path": str(cfg_path),
        "repo_dir": str(root),
        "paths": paths,
        "general": general,
    }


def _exe_ok(value: str) -> bool:
    if not value:
        return False
    p = Path(value)
    if p.is_file():
        return True
    if any(sep in value for sep in ("/", "\\")):
        return False
    return shutil.which(value) is not None


def _dir_ok(value: str) -> bool:
    return bool(value) and Path(value).is_dir()


def _file_ok(value: str) -> bool:
    return bool(value) and Path(value).is_file()


def detect_dependencies(settings: dict[str, Any] | None = None) -> dict[str, Any]:
    s = settings or load_settings()
    p = s["paths"]
    checks: list[dict[str, Any]] = []

    def add(cid: str, label: str, ok: bool, detail: str) -> None:
        checks.append({"id": cid, "label": label, "ok": bool(ok), "detail": detail})

    add("ffmpeg", "FFmpeg 可执行文件", _exe_ok(p["ffmpeg"]), p["ffmpeg"])
    add("ffprobe", "FFprobe 可执行文件", _exe_ok(p["ffprobe"]), p["ffprobe"])

    asr_dir_ok = _dir_ok(p["asr_dir"]) and (Path(p["asr_dir"]) / "asr_lf_service.py").is_file()
    add("asr_service", "语音识别服务目录", asr_dir_ok, p["asr_dir"])
    add("asr_python", "语音识别解释器", _exe_ok(p["asr_python"]), p["asr_python"])
    asr_root = Path(p["asr_lab_root"]) if p["asr_lab_root"] else None
    asr_root_ok = bool(asr_root and asr_root.is_dir() and (asr_root / "models").is_dir()
                       and (asr_root / "runtime").is_dir())
    add("asr_data_root", "语音识别数据根（models/runtime）", asr_root_ok, p["asr_lab_root"])

    tts_dir_ok = _dir_ok(p["tts_dir"]) and (Path(p["tts_dir"]) / "tts_lf_service.py").is_file()
    add("tts_service", "配音服务目录", tts_dir_ok, p["tts_dir"])
    add("tts_python", "配音解释器", _exe_ok(p["tts_python"]), p["tts_python"])
    tts_root = Path(p["tts_lab_root"]) if p["tts_lab_root"] else None
    tts_root_ok = bool(tts_root and tts_root.is_dir() and (tts_root / "models").is_dir())
    add("tts_data_root", "配音数据根（models）", tts_root_ok, p["tts_lab_root"])

    add("ct2_python", "翻译解释器", _exe_ok(p["ct2_python"]), p["ct2_python"])
    ct2_script_ok = _file_ok(p["ct2_translate"])
    add("ct2_translate", "翻译脚本", ct2_script_ok, p["ct2_translate"])
    models_ok = False
    if ct2_script_ok:
        base = Path(p["ct2_translate"]).parent
        models_dir = base / "models"
        models_ok = ((models_dir / "opus-mt-en-zh").is_dir()
                     and (models_dir / "opus-mt-zh-en").is_dir())
    add("ct2_models", "翻译模型（opus-mt-en-zh / opus-mt-zh-en）", models_ok,
        str(Path(p["ct2_translate"]).parent) if ct2_script_ok else "")
    add("worker_python", "工作进程解释器", _exe_ok(p["worker_python"]), p["worker_python"])
    slice_ok = (Path(s["repo_dir"]) / "tools" / "zub_slice.py").is_file()
    add("pipeline", "编排脚本 tools/zub_slice.py", slice_ok, s["repo_dir"])

    missing = [c["id"] for c in checks if not c["ok"]]
    return {
        "ok": not missing,
        "config_path": s["config_path"],
        "checks": checks,
        "missing": missing,
        "general": s["general"],
    }


def _now_stamp() -> str:
    return datetime.now().strftime("%Y%m%d_%H%M%S")


def build_slice_command(settings: dict[str, Any], input_path: str, outdir: str,
                        source_lang: str | None = None, target_lang: str | None = None,
                        voice: str | None = None, progress_file: str = "",
                        log_file: str = "") -> list[str]:
    g = settings["general"]
    p = settings["paths"]
    py = p["worker_python"] if _exe_ok(p["worker_python"]) else sys.executable
    script = str(Path(settings["repo_dir"]) / "tools" / "zub_slice.py")
    cmd = [
        py, "-X", "utf8", script,
        "--input", str(input_path),
        "--outdir", str(outdir),
        "--source-lang", source_lang or g["source_lang"],
        "--target-lang", target_lang or g["target_lang"],
        "--voice", str(voice or g["voice"]),
        "--ffmpeg", p["ffmpeg"],
        "--ffprobe", p["ffprobe"],
        "--asr-dir", p["asr_dir"],
        "--asr-python", p["asr_python"],
        "--asr-lab-root", p["asr_lab_root"],
        "--tts-dir", p["tts_dir"],
        "--tts-python", p["tts_python"],
        "--tts-lab-root", p["tts_lab_root"],
        "--ct2-python", p["ct2_python"],
        "--ct2-translate", p["ct2_translate"],
    ]
    if progress_file:
        cmd += ["--progress-file", str(progress_file)]
    if log_file:
        cmd += ["--log-file", str(log_file)]
    return cmd


def read_json(path: Path, default: Any = None) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8-sig"))
    except Exception:
        return default


def last_progress(progress_path: Path) -> dict[str, Any] | None:
    if not progress_path.is_file():
        return None
    last = None
    try:
        with progress_path.open("r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                line = line.strip()
                if not line:
                    continue
                try:
                    last = json.loads(line)
                except Exception:
                    continue
    except Exception:
        return None
    return last


def job_status(job_dir: str | os.PathLike) -> dict[str, Any]:
    d = Path(job_dir).expanduser().resolve()
    project = read_json(d / "project.json", {}) or {}
    translation = read_json(d / "translation.json", {}) or {}
    summary = read_json(d / "summary.json", None)
    last = last_progress(d / "progress.jsonl")
    steps = project.get("steps", []) if isinstance(project, dict) else []
    stage_names = [s.get("name") for s in steps if isinstance(s, dict)]
    cues = translation.get("cues", []) if isinstance(translation, dict) else []
    outputs = {
        "output_mp4": (d / "output.mp4").is_file(),
        "dub_wav": (d / "dub.wav").is_file(),
        "source_srt": (d / "source.srt").is_file(),
        "target_srt": (d / "target.srt").is_file(),
        "project_json": (d / "project.json").is_file(),
    }
    status = "empty"
    if last and last.get("event") == "done":
        status = "done"
    elif project:
        status = "running" if (not summary and not (last and last.get("event") == "failed")) else "done"
        if last and last.get("event") == "failed":
            status = "failed"
        elif last and last.get("event") == "stage" and last.get("status") == "running":
            status = "running"
    if project and (d / "output.mp4").is_file() and outputs["target_srt"]:
        if not last or last.get("event") in (None, "done"):
            status = "done"
    return {
        "ok": d.is_dir(),
        "job_dir": str(d),
        "status": status,
        "exists": {
            "project_json": (d / "project.json").is_file(),
            "translation_json": (d / "translation.json").is_file(),
            "summary_json": (d / "summary.json").is_file(),
            "progress_jsonl": (d / "progress.jsonl").is_file(),
        },
        "source_lang": project.get("source_lang_requested"),
        "target_lang": project.get("target_lang"),
        "voice": project.get("voice"),
        "stages_done": stage_names,
        "cue_count": len(cues),
        "cues": [{"start": c.get("start"), "end": c.get("end"),
                  "text": c.get("text"), "source_text": c.get("source_text")}
                 for c in cues if isinstance(c, dict)][:50],
        "last_progress": last,
        "outputs": outputs,
        "summary": summary,
    }


def resolve_outdir(input_path: str, outdir: str | None, settings: dict[str, Any]) -> Path:
    if outdir:
        return Path(outdir).expanduser().resolve()
    base = Path(settings["paths"]["output_root"]).expanduser()
    stem = Path(input_path).stem
    return (base / (stem + "_" + _now_stamp())).resolve()


def run_job(input_path: str, outdir: str | None = None, source_lang: str | None = None,
            target_lang: str | None = None, voice: str | None = None,
            config: str | None = None, timeout_seconds: int = 900) -> dict[str, Any]:
    settings = load_settings(config)
    s_input = Path(input_path).expanduser().resolve()
    if not s_input.is_file():
        return {
            "ok": False,
            "error": "input_not_found",
            "message": "输入文件不存在：" + s_input.name,
        }
    deps = detect_dependencies(settings)
    if not deps["ok"]:
        return {
            "ok": False,
            "error": "dependency_missing",
            "message": "组件未配置或缺失：" + ", ".join(deps["missing"]),
            "missing": deps["missing"],
            "checks": deps["checks"],
        }
    if source_lang is not None and source_lang not in SOURCE_LANGS:
        return {"ok": False, "error": "invalid_source_lang", "message": "source_lang 必须是 auto/en/zh"}
    if target_lang is not None and target_lang not in TARGET_LANGS:
        return {"ok": False, "error": "invalid_target_lang", "message": "target_lang 必须是 zh/en"}
    if voice is not None and str(voice) not in VOICES:
        return {"ok": False, "error": "invalid_voice", "message": "voice 必须是 3/10/50/4 之一"}
    out = resolve_outdir(str(s_input), outdir, settings)
    out.mkdir(parents=True, exist_ok=True)
    progress = out / "progress.jsonl"
    log_path = out / "worker.log"
    if progress.exists():
        progress.unlink()
    cmd = build_slice_command(settings, str(s_input), str(out), source_lang, target_lang,
                              voice, str(progress), str(log_path))
    t0 = time.time()
    timed_out = False
    rc = -1
    err_text = ""
    try:
        with log_path.open("ab") as logf:
            proc = subprocess.Popen(cmd, cwd=str(Path(settings["repo_dir"])),
                                    stdout=logf, stderr=subprocess.STDOUT,
                                    stdin=subprocess.DEVNULL)
            try:
                rc = proc.wait(timeout=timeout_seconds)
            except subprocess.TimeoutExpired:
                timed_out = True
                try:
                    proc.kill()
                except Exception:
                    pass
                proc.wait(timeout=10)
                rc = -9
    except Exception as exc:  # pragma: no cover - environment error
        err_text = str(exc)
    elapsed = round(time.time() - t0, 3)
    st = job_status(out)
    ok = (rc == 0) and not timed_out and st["status"] == "done" and st["outputs"]["output_mp4"]
    result: dict[str, Any] = {
        "ok": ok,
        "job_dir": str(out),
        "elapsed_s": elapsed,
        "exit_code": rc,
        "timed_out": timed_out,
        "input": str(s_input),
        "output_mp4": str(out / "output.mp4") if st["outputs"]["output_mp4"] else "",
        "source_srt": str(out / "source.srt") if st["outputs"]["source_srt"] else "",
        "target_srt": str(out / "target.srt") if st["outputs"]["target_srt"] else "",
        "dub_wav": str(out / "dub.wav") if st["outputs"]["dub_wav"] else "",
        "cue_count": st["cue_count"],
        "cues": st["cues"],
        "status": st["status"],
        "last_progress": st["last_progress"],
        "summary": st["summary"],
    }
    if not ok:
        tail = []
        try:
            lines = log_path.read_text(encoding="utf-8", errors="replace").splitlines()
            tail = lines[-12:]
        except Exception:
            pass
        result["error"] = "timeout" if timed_out else ("pipeline_failed" if rc != 0 else "output_missing")
        result["message"] = "处理超时" if timed_out else ("处理失败，退出码 %s" % rc)
        if err_text:
            result["message"] += "：" + err_text
        result["log_tail"] = tail
    return result


def export_srt(job_dir: str | os.PathLike, output: str | os.PathLike | None = None) -> dict[str, Any]:
    d = Path(job_dir).expanduser().resolve()
    src = d / "target.srt"
    if not src.is_file():
        return {"ok": False, "error": "srt_missing", "message": "作业目录中没有 target.srt"}
    text = src.read_text(encoding="utf-8-sig", errors="replace")
    if output:
        dst = Path(output).expanduser().resolve()
        if dst.is_dir():
            dst = dst / "target.srt"
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_text(text, encoding="utf-8")
        return {"ok": True, "path": str(dst), "bytes": len(text.encode("utf-8")), "content": text}
    return {"ok": True, "path": str(src), "bytes": len(text.encode("utf-8")), "content": text}


def server_info(config: str | None = None) -> dict[str, Any]:
    s = load_settings(config)
    return {
        "ok": True,
        "name": SERVER_NAME,
        "version": VERSION,
        "python": sys.version.split()[0],
        "config_path": s["config_path"],
        "defaults": s["general"],
        "voices": VOICES,
        "source_langs": SOURCE_LANGS,
        "target_langs": TARGET_LANGS,
        "capabilities": ["translate_video", "detect_dependencies", "job_status", "export_srt"],
    }