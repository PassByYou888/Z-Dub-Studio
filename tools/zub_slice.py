#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Z-Dub Studio A1 vertical slice orchestrator.

Runs one real end-to-end slice with the Z series components already installed on
the machine:

  input video/audio
    -> FFmpeg extract 16 kHz mono WAV
    -> zASR-WhisperCPP (asr_lf_service.py --selftest, Whisper large-v3-turbo GGML)
    -> CTranslate2 OPUS-MT (opus-mt-en-zh / opus-mt-zh-en)
    -> zTTS-Kokoro (tts_lf_service.py --selftest, Kokoro-82M ONNX)
    -> SRT (source + translated)
    -> FFmpeg mux MP4 (video stream copy + dubbed AAC audio + mov_text soft subtitle)

All machine-specific locations come from environment variables or CLI options;
the repository stores no drive-letter paths.

Environment variables (with defaults):
  ZUB_FFMPEG          ffmpeg executable (default: ffmpeg on PATH)
  ZUB_FFPROBE         ffprobe executable (default: ffprobe on PATH)
  ZUB_ASR_DIR         directory containing asr_lf_service.py (required for ASR)
  ZUB_ASR_PYTHON      python for the ASR control process (default: sys.executable)
  ZUB_ASR_LAB_ROOT    ASR data root (models / runtime / envs) (required)
  ZUB_TTS_DIR         directory containing tts_lf_service.py (required for TTS)
  ZUB_TTS_PYTHON      python for the TTS control process (default: sys.executable)
  ZUB_TTS_LAB_ROOT    TTS data root (models / envs / out) (required)
  ZUB_CT2_PYTHON      python with ctranslate2 + sentencepiece (required for MT)
  ZUB_CT2_TRANSLATE   path to translate.py (CTranslate2 OPUS-MT runner) (required)

Usage:
  python tools/zub_slice.py --input <video> --outdir <output-dir>
      [--source-lang auto|en|zh] [--target-lang zh|en] [--voice 3]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?。！？])\s*")


def _now_iso() -> str:
    return datetime.now(timezone.utc).astimezone().strftime("%Y-%m-%dT%H:%M:%S")


def _find_json_object(text: str) -> dict:
    """Return the first top-level JSON object found in a captured output."""
    start = text.find("{")
    if start < 0:
        raise ValueError("no JSON object in output: %s" % text[:400])
    decoder = json.JSONDecoder()
    obj, _ = decoder.raw_decode(text[start:])
    return obj


def _run(cmd, cwd=None, env=None, timeout=1800):
    started = time.perf_counter()
    cp = subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=timeout,
    )
    elapsed = round(time.perf_counter() - started, 3)
    return cp.returncode, cp.stdout, cp.stderr, elapsed


def _decode(data: bytes) -> str:
    return data.decode("utf-8", "replace")


def _parse_srt_time(value: float) -> str:
    value = max(0.0, float(value))
    ms = int(round(value * 1000))
    h, ms = divmod(ms, 3600000)
    m, ms = divmod(ms, 60000)
    s, ms = divmod(ms, 1000)
    return "%02d:%02d:%02d,%03d" % (h, m, s, ms)


def _write_srt(path: Path, cues: list[dict]) -> None:
    lines = []
    for i, cue in enumerate(cues, 1):
        lines.append(str(i))
        lines.append("%s --> %s" % (_parse_srt_time(cue["start"]), _parse_srt_time(cue["end"])))
        lines.append(cue["text"].strip())
        lines.append("")
    path.write_text("\n".join(lines), encoding="utf-8")


def split_cues(segments: list[dict]) -> list[dict]:
    """Split ASR segments into sentence cues.

    whisper.cpp segment timings can be coarse (a whole clip may be one segment).
    When a segment holds several sentences, allocate its time span proportionally
    to sentence character length, keeping the segment start/end.
    """
    cues: list[dict] = []
    for seg in segments:
        text = str(seg.get("text") or "").strip()
        start = float(seg.get("start") or 0.0)
        end = float(seg.get("end") or start)
        if not text:
            continue
        parts = [p.strip() for p in SENTENCE_SPLIT_RE.split(text) if p and p.strip()]
        if len(parts) <= 1 or end <= start:
            cues.append({"start": round(start, 3), "end": round(max(end, start), 3), "text": text})
            continue
        total = float(sum(len(p) for p in parts)) or 1.0
        cursor = start
        for idx, part in enumerate(parts):
            share = len(part) / total
            seg_end = end if idx == len(parts) - 1 else cursor + (end - start) * share
            cues.append({"start": round(cursor, 3), "end": round(seg_end, 3), "text": part})
            cursor = seg_end
    return cues


def probe_media(ffprobe: str, input_path: Path) -> dict:
    cmd = [
        ffprobe, "-v", "error", "-print_format", "json",
        "-show_entries", "format=duration,size,bit_rate:stream=index,codec_type,codec_name,width,height,sample_rate,channels",
        str(input_path),
    ]
    rc, out, err, elapsed = _run(cmd, timeout=120)
    if rc != 0:
        raise RuntimeError("ffprobe failed: %s" % _decode(err)[:400])
    info = json.loads(_decode(out))
    info["_probe_s"] = elapsed
    return info


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Z-Dub Studio A1 vertical slice")
    ap.add_argument("--input", required=True, help="input video (mp4/mkv/mov) or audio file")
    ap.add_argument("--outdir", required=True, help="output directory for this job")
    ap.add_argument("--source-lang", default="auto", choices=["auto", "en", "zh"])
    ap.add_argument("--target-lang", default="zh", choices=["zh", "en"])
    ap.add_argument("--voice", default="3", help="Kokoro voice id (default 3)")
    ap.add_argument("--ffmpeg", default=os.environ.get("ZUB_FFMPEG", "ffmpeg"))
    ap.add_argument("--ffprobe", default=os.environ.get("ZUB_FFPROBE", "ffprobe"))
    ap.add_argument("--asr-dir", default=os.environ.get("ZUB_ASR_DIR", ""))
    ap.add_argument("--asr-python", default=os.environ.get("ZUB_ASR_PYTHON", sys.executable))
    ap.add_argument("--asr-lab-root", default=os.environ.get("ZUB_ASR_LAB_ROOT", ""))
    ap.add_argument("--tts-dir", default=os.environ.get("ZUB_TTS_DIR", ""))
    ap.add_argument("--tts-python", default=os.environ.get("ZUB_TTS_PYTHON", sys.executable))
    ap.add_argument("--tts-lab-root", default=os.environ.get("ZUB_TTS_LAB_ROOT", ""))
    ap.add_argument("--ct2-python", default=os.environ.get("ZUB_CT2_PYTHON", ""))
    ap.add_argument("--ct2-translate", default=os.environ.get("ZUB_CT2_TRANSLATE", ""))
    ap.add_argument("--progress-file", default="", help="append JSONL stage events to this file (for GUI / service polling)")
    ap.add_argument("--log-file", default="", help="redirect stdout/stderr text log to this file (GUI child process mode)")
    args = ap.parse_args(argv)

    if args.log_file:
        try:
            log_path = Path(args.log_file).expanduser()
            log_path.parent.mkdir(parents=True, exist_ok=True)
            _log_fh = open(log_path, "a", encoding="utf-8")
            sys.stdout = _log_fh
            sys.stderr = _log_fh
        except OSError:
            pass

    progress_path = None
    if args.progress_file:
        progress_path = Path(args.progress_file).expanduser()
        try:
            progress_path.parent.mkdir(parents=True, exist_ok=True)
            progress_path.write_text("", encoding="utf-8")
        except OSError:
            progress_path = None

    def emit(event: dict) -> None:
        try:
            if progress_path is not None:
                with open(progress_path, "a", encoding="utf-8") as fh:
                    fh.write(json.dumps(event, ensure_ascii=False) + "\n")
                    fh.flush()
        except OSError:
            pass
        msg = event.get("message")
        if msg:
            try:
                print("[%s] %s" % (event.get("stage", event.get("event", "")), msg), flush=True)
            except Exception:  # noqa: BLE001
                pass

    input_path = Path(args.input).expanduser().resolve()
    outdir = Path(args.outdir).expanduser().resolve()
    outdir.mkdir(parents=True, exist_ok=True)
    work = outdir / "work"
    work.mkdir(parents=True, exist_ok=True)

    project = {
        "tool": "Z-Dub Studio",
        "stage": "A1 vertical slice",
        "created_at": _now_iso(),
        "input": str(input_path),
        "outdir": str(outdir),
        "source_lang_requested": args.source_lang,
        "target_lang": args.target_lang,
        "voice": str(args.voice),
        "steps": [],
        "outputs": {},
        "errors": [],
    }
    project_path = outdir / "project.json"

    def save_project():
        project_path.write_text(json.dumps(project, ensure_ascii=False, indent=2), encoding="utf-8")

    stage_meta = {
        "probe_input": ("读取视频信息", 2, 5),
        "extract_audio": ("抽取音频", 8, 12),
        "transcribe": ("语音识别", 15, 55),
        "translate": ("翻译", 55, 70),
        "subtitles": ("生成字幕", 70, 76),
        "synthesize": ("配音合成", 78, 96),
        "export_mp4": ("导出 MP4", 96, 100),
    }
    current_stage = {"name": "", "label": "", "p0": 0, "p1": 0}

    def step(name: str):
        rec = {"name": name, "started_at": _now_iso(), "status": "running"}
        project["steps"].append(rec)
        label, p0, p1 = stage_meta.get(name, (name, 0, 0))
        current_stage.update({"name": name, "label": label, "p0": p0, "p1": p1})
        emit({"event": "stage", "stage": name, "label": label, "status": "running", "pct": p0})
        return rec

    def finish(rec, detail=None, outputs=None, message=""):
        rec["status"] = "ok"
        rec["duration_s"] = round(time.perf_counter() - rec["_t0"], 3)
        rec.pop("_t0", None)
        if detail is not None:
            rec["detail"] = detail
        if outputs:
            rec["outputs"] = outputs
        emit({
            "event": "stage",
            "stage": current_stage["name"],
            "label": current_stage["label"],
            "status": "ok",
            "duration_s": rec["duration_s"],
            "pct": current_stage["p1"],
            "message": message,
        })

    try:
        if not input_path.is_file():
            raise FileNotFoundError("input file not found: %s" % input_path)

        # 1. probe input
        rec = step("probe_input"); rec["_t0"] = time.perf_counter()
        src_info = probe_media(args.ffprobe, input_path)
        fmt = src_info.get("format", {})
        duration = float(fmt.get("duration") or 0.0)
        streams = src_info.get("streams", [])
        kinds = [s.get("codec_type") for s in streams]
        if "video" not in kinds:
            raise RuntimeError("input has no video stream: %s" % input_path.name)
        project["input_media"] = {
            "duration_s": round(duration, 3),
            "size_bytes": int(fmt.get("size") or input_path.stat().st_size),
            "streams": streams,
        }
        finish(rec, detail={"duration_s": round(duration, 3), "codec_types": kinds},
               message="时长 %.1f 秒" % duration)
        save_project()

        # 2. extract 16 kHz mono WAV
        rec = step("extract_audio"); rec["_t0"] = time.perf_counter()
        wav_path = work / "source_16k.wav"
        cmd = [args.ffmpeg, "-y", "-v", "error", "-i", str(input_path), "-vn",
               "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", str(wav_path)]
        rc, out, err, _ = _run(cmd, timeout=600)
        if rc != 0 or not wav_path.is_file():
            raise RuntimeError("ffmpeg extract audio failed: %s" % _decode(err)[:500])
        finish(rec, detail={"wav": "work/source_16k.wav", "bytes": wav_path.stat().st_size},
               message="已抽取 16 kHz 单声道音频")
        save_project()

        # 3. ASR via zASR-WhisperCPP
        rec = step("transcribe"); rec["_t0"] = time.perf_counter()
        if not args.asr_dir or not Path(args.asr_dir).is_dir():
            raise RuntimeError("ZUB_ASR_DIR is not a directory")
        asr_dir = Path(args.asr_dir)
        env = os.environ.copy()
        if args.asr_lab_root:
            env["ASR_LAB_ROOT"] = str(Path(args.asr_lab_root).expanduser().resolve())
        cmd = [args.asr_python, "-X", "utf8", "asr_lf_service.py", "--selftest",
               "--audio", str(wav_path), "--language", args.source_lang]
        rc, out, err, wall = _run(cmd, cwd=asr_dir, env=env, timeout=1800)
        text_out = _decode(out)
        if rc != 0:
            raise RuntimeError("zASR-WhisperCPP selftest failed rc=%s: %s | %s" % (rc, text_out[-300:], _decode(err)[-300:]))
        asr = _find_json_object(text_out)
        (outdir / "asr.json").write_text(json.dumps(asr, ensure_ascii=False, indent=2), encoding="utf-8")
        if not asr.get("ok"):
            raise RuntimeError("zASR-WhisperCPP returned ok=false: %s" % text_out[:400])
        adata = asr.get("data", {})
        detected_lang = str(adata.get("language") or "").lower()
        asr_text = str(adata.get("text") or "").strip()
        segments = adata.get("segments") or []
        if not asr_text:
            raise RuntimeError("ASR returned empty text")
        finish(rec, detail={
            "wall_s": wall,
            "elapsed_s": adata.get("elapsed_s"),
            "rtf": adata.get("rtf"),
            "language": detected_lang,
            "confidence": adata.get("confidence"),
            "text": asr_text,
            "segments": len(segments),
        }, outputs={"asr": "asr.json"},
           message="语言 %s · 置信度 %s · %d 段" % (detected_lang or "?", adata.get("confidence"), len(segments)))
        save_project()

        # 4. translate (sentence cues -> CTranslate2 OPUS-MT)
        rec = step("translate"); rec["_t0"] = time.perf_counter()
        cues = split_cues(segments)
        if not cues:
            raise RuntimeError("no cues produced from ASR segments")
        target = args.target_lang
        if target == "zh":
            target_base = "zh"
        else:
            target_base = "en"
        src_base = detected_lang.split("-")[0] if detected_lang else ""
        if not src_base:
            src_base = "en" if re.search(r"[A-Za-z]{3,}", asr_text) else "zh"
        translations = []
        if src_base == target_base:
            direction = "identity"
            for cue in cues:
                translations.append(cue["text"])
        else:
            direction = "%s-%s" % (src_base, target_base)
            if direction not in ("en-zh", "zh-en"):
                raise RuntimeError("unsupported language pair %s (first version supports en-zh / zh-en)" % direction)
            if not args.ct2_python or not Path(args.ct2_python).is_file():
                raise RuntimeError("ZUB_CT2_PYTHON is missing or not a file")
            if not args.ct2_translate or not Path(args.ct2_translate).is_file():
                raise RuntimeError("ZUB_CT2_TRANSLATE is missing or not a file")
            for cue in cues:
                cmd = [args.ct2_python, "-X", "utf8", args.ct2_translate, "--direction", direction, "--text", cue["text"]]
                rc, out, err, _ = _run(cmd, timeout=600)
                if rc != 0:
                    raise RuntimeError("translate failed for cue: %s | %s" % (_decode(out)[:200], _decode(err)[:300]))
                translations.append(_decode(out).strip())
        mt = {
            "direction": direction,
            "source_lang": src_base,
            "target_lang": target_base,
            "cues": [
                {"start": c["start"], "end": c["end"], "text": t, "source_text": c["text"]}
                for c, t in zip(cues, translations)
            ],
        }
        (outdir / "translation.json").write_text(json.dumps(mt, ensure_ascii=False, indent=2), encoding="utf-8")
        finish(rec, detail={"direction": direction, "cues": len(translations), "texts": translations},
               message="方向 %s · %d 条" % (direction, len(translations)))
        save_project()

        # 5. subtitles (SRT source + target)
        rec = step("subtitles"); rec["_t0"] = time.perf_counter()
        src_srt = outdir / "source.srt"
        tgt_srt = outdir / "target.srt"
        _write_srt(src_srt, cues)
        _write_srt(tgt_srt, [{"start": c["start"], "end": c["end"], "text": t} for c, t in zip(cues, translations)])
        finish(rec, detail={"cues": len(cues)}, outputs={"source_srt": "source.srt", "target_srt": "target.srt"},
               message="生成 %d 条字幕" % len(cues))
        save_project()

        # 6. TTS via zTTS-Kokoro
        rec = step("synthesize"); rec["_t0"] = time.perf_counter()
        if not args.tts_dir or not Path(args.tts_dir).is_dir():
            raise RuntimeError("ZUB_TTS_DIR is not a directory")
        tts_dir = Path(args.tts_dir)
        if target_base == "zh":
            joined = "".join(t.strip() for t in translations)
        else:
            joined = " ".join(t.strip() for t in translations)
        env = os.environ.copy()
        if args.tts_lab_root:
            env["TTS_LAB_ROOT"] = str(Path(args.tts_lab_root).expanduser().resolve())
        env["TTS_LF_PYTHON"] = args.tts_python
        cmd = [args.tts_python, "-X", "utf8", "tts_lf_service.py", "--selftest",
               "--engine", "kokoro", "--text", joined]
        rc, out, err, wall = _run(cmd, cwd=tts_dir, env=env, timeout=1800)
        text_out = _decode(out)
        if rc != 0:
            raise RuntimeError("zTTS-Kokoro selftest failed rc=%s: %s | %s" % (rc, text_out[-300:], _decode(err)[-300:]))
        tts = _find_json_object(text_out)
        (outdir / "tts.json").write_text(json.dumps(tts, ensure_ascii=False, indent=2), encoding="utf-8")
        if not tts.get("ok"):
            raise RuntimeError("zTTS-Kokoro returned ok=false: %s" % text_out[:400])
        tdata = tts.get("data", {})
        src_wav = tdata.get("audio_path")
        if not src_wav or not Path(src_wav).is_file():
            raise RuntimeError("TTS audio_path missing: %s" % src_wav)
        dub_wav = outdir / "dub.wav"
        shutil.copyfile(src_wav, dub_wav)
        finish(rec, detail={
            "wall_s": wall,
            "synth_s": tdata.get("synth_s"),
            "rtf": tdata.get("rtf"),
            "duration_s": tdata.get("duration_s"),
            "sample_rate": tdata.get("sample_rate"),
            "voice": str(tdata.get("voice") or args.voice),
            "text_chars": len(joined),
        }, outputs={"dub_wav": "dub.wav"},
           message="音色 %s · 配音 %.2f 秒" % (tdata.get("voice") or args.voice, float(tdata.get("duration_s") or 0.0)))
        save_project()

        # 7. mux MP4 (video copy + dubbed AAC + mov_text soft subtitle)
        rec = step("export_mp4"); rec["_t0"] = time.perf_counter()
        out_mp4 = outdir / "output.mp4"
        sub_lang = "chi" if target_base == "zh" else "eng"
        audio_lang = "chi" if target_base == "zh" else "eng"
        cmd = [
            args.ffmpeg, "-y", "-v", "error",
            "-i", str(input_path), "-i", str(dub_wav), "-i", str(tgt_srt),
            "-map", "0:v:0", "-map", "1:a:0", "-map", "2:0",
            "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-c:s", "mov_text",
            "-metadata:s:a:0", "language=%s" % audio_lang,
            "-metadata:s:s:0", "language=%s" % sub_lang,
            "-movflags", "+faststart",
            "-t", "%.3f" % (duration if duration > 0 else 1e9),
            str(out_mp4),
        ]
        rc, out, err, wall = _run(cmd, timeout=900)
        if rc != 0 or not out_mp4.is_file():
            raise RuntimeError("ffmpeg mux failed: %s" % _decode(err)[:500])
        out_info = probe_media(args.ffprobe, out_mp4)
        out_kinds = [(s.get("codec_type"), s.get("codec_name")) for s in out_info.get("streams", [])]
        finish(rec, detail={
            "wall_s": wall,
            "size_bytes": out_mp4.stat().st_size,
            "duration_s": round(float(out_info.get("format", {}).get("duration") or 0.0), 3),
            "streams": out_kinds,
        }, outputs={"mp4": "output.mp4"},
           message="output.mp4 · %.2f MB" % (out_mp4.stat().st_size / 1048576.0))
        project["outputs"] = {
            "mp4": "output.mp4",
            "dub_wav": "dub.wav",
            "source_srt": "source.srt",
            "target_srt": "target.srt",
            "project_json": "project.json",
            "asr_json": "asr.json",
            "translation_json": "translation.json",
            "tts_json": "tts.json",
        }
        project["status"] = "done"
        save_project()
        emit({"event": "done", "status": "done", "pct": 100, "message": "已完成"})
        print(json.dumps({"ok": True, "outdir": str(outdir), "outputs": project["outputs"],
                          "steps": [{"name": s["name"], "duration_s": s.get("duration_s")} for s in project["steps"]]},
                         ensure_ascii=False, indent=2))
        return 0
    except Exception as exc:  # noqa: BLE001
        if project["steps"]:
            current = project["steps"][-1]
            if current.get("status") == "running":
                current["status"] = "failed"
                current["duration_s"] = round(time.perf_counter() - current.get("_t0", time.perf_counter()), 3)
                current["error"] = str(exc)
        project["errors"].append(str(exc))
        project["status"] = "failed"
        for s in project["steps"]:
            s.pop("_t0", None)
        save_project()
        emit({"event": "failed", "status": "failed", "error": str(exc), "message": "失败：%s" % exc})
        print(json.dumps({"ok": False, "error": str(exc), "outdir": str(outdir)}, ensure_ascii=False, indent=2), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())