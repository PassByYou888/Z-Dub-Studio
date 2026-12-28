"""Z-Dub Studio command line interface (Python 3.10+, stdlib only).

Usage examples:
  python tools/zdub_cli.py deps [--json]
  python tools/zdub_cli.py run --input clip.mp4 --target-lang zh --voice 3 [--outdir out_dir] [--json]
  python tools/zdub_cli.py status --job-dir out_dir [--json]
  python tools/zdub_cli.py export-srt --job-dir out_dir [--output file.srt] [--json]
  python tools/zdub_cli.py mcp-config [--json]
  python tools/zdub_cli.py selftest
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import zdub_core as core  # noqa: E402


def _print_json(obj) -> None:
    print(json.dumps(obj, ensure_ascii=False, indent=2))


def cmd_deps(args) -> int:
    res = core.detect_dependencies(core.load_settings(args.config))
    if args.json:
        _print_json(res)
    else:
        print("Z-Dub Studio 组件检测 · 配置：%s" % res["config_path"])
        for c in res["checks"]:
            print("  [%s] %s · %s" % ("OK" if c["ok"] else "缺", c["label"], c["detail"] or "-"))
        print("结论：%s" % ("全部就绪" if res["ok"] else "缺失 " + ", ".join(res["missing"])))
    return 0 if res["ok"] else 2


def cmd_run(args) -> int:
    res = core.run_job(args.input, args.outdir, args.source_lang, args.target_lang,
                       args.voice, args.config, args.timeout)
    if args.json:
        _print_json(res)
    else:
        if res.get("ok"):
            print("完成：%s" % res["output_mp4"])
            print("字幕：%s（%d 条）" % (res["target_srt"], res.get("cue_count", 0)))
            print("耗时：%.1f 秒 · 作业目录：%s" % (res.get("elapsed_s", 0.0), res["job_dir"]))
        else:
            print("失败：%s" % res.get("message", res.get("error", "unknown")))
    return 0 if res.get("ok") else 1


def cmd_status(args) -> int:
    res = core.job_status(args.job_dir)
    if args.json:
        _print_json(res)
    else:
        if not res["ok"]:
            print("作业目录不存在：%s" % res["job_dir"])
        else:
            print("状态：%s · 字幕 %d 条 · 阶段：%s" % (
                res["status"], res.get("cue_count", 0), ", ".join(res.get("stages_done") or []) or "-"))
            lp = res.get("last_progress")
            if lp:
                print("最近进度：%s" % json.dumps(lp, ensure_ascii=False))
            print("产物：output.mp4=%s target.srt=%s" % (
                res["outputs"]["output_mp4"], res["outputs"]["target_srt"]))
    return 0 if res["ok"] else 1


def cmd_export_srt(args) -> int:
    res = core.export_srt(args.job_dir, args.output)
    if args.json:
        _print_json(res)
    elif res.get("ok"):
        print("已导出：%s（%d 字节）" % (res["path"], res["bytes"]))
    else:
        print("失败：%s" % res.get("message", res.get("error")))
    return 0 if res.get("ok") else 1


def cmd_mcp_config(args) -> int:
    mcp_script = str(Path(__file__).resolve().parent / "zdub_mcp.py")
    cfg = {
        "mcpServers": {
            "z-dub-studio": {
                "command": sys.executable,
                "args": ["-X", "utf8", mcp_script],
                "env": {},
            }
        }
    }
    if args.json:
        _print_json(cfg)
    else:
        print(json.dumps(cfg, ensure_ascii=False, indent=2))
        print("\n# stdio JSON-RPC 2.0；LM Studio / Claude / Z-AgentHub 均可按上述 command/args 拉起。")
    return 0


def cmd_selftest(args) -> int:
    checks = []
    s = core.load_settings(args.config)
    checks.append(("settings loaded", isinstance(s.get("paths"), dict) and "ffmpeg" in s["paths"]))
    info = core.server_info(args.config)
    checks.append(("server info version", info.get("ok") and info.get("name") == core.SERVER_NAME))
    deps = core.detect_dependencies(s)
    checks.append(("deps has checks", len(deps.get("checks", [])) >= 10))
    checks.append(("deps lists missing", isinstance(deps.get("missing"), list)))
    miss = core.run_job("__definitely_missing_input__.mp4", config=args.config)
    checks.append(("missing input rejected", miss.get("ok") is False and miss.get("error") == "input_not_found"))
    bad_lang = core.run_job("__definitely_missing_input__.mp4", source_lang="fr", config=args.config)
    checks.append(("invalid lang rejected", bad_lang.get("ok") is False))
    st = core.job_status(Path(args.config or "").parent / "__no_such_job__")
    checks.append(("status handles missing dir", st.get("ok") is False))
    ex = core.export_srt(Path(args.config or "").parent / "__no_such_job__")
    checks.append(("export handles missing srt", ex.get("ok") is False and ex.get("error") == "srt_missing"))
    ok = all(c[1] for c in checks)
    for name, passed in checks:
        print("[%s] %s" % ("PASS" if passed else "FAIL", name))
    print("SELFTEST %d/%d ok=%s" % (sum(1 for c in checks if c[1]), len(checks), str(ok).lower()))
    return 0 if ok else 1


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="zdub-cli", description="Z-Dub Studio CLI")
    ap.add_argument("--config", default=None, help="path to settings.ini (default: bin/settings.ini)")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("deps", help="detect component availability")
    p.add_argument("--json", action="store_true")
    p.set_defaults(func=cmd_deps)

    p = sub.add_parser("run", help="translate and dub one video/audio file")
    p.add_argument("--input", required=True)
    p.add_argument("--outdir", default=None)
    p.add_argument("--source-lang", default=None, choices=core.SOURCE_LANGS)
    p.add_argument("--target-lang", default=None, choices=core.TARGET_LANGS)
    p.add_argument("--voice", default=None, choices=core.VOICES)
    p.add_argument("--timeout", type=int, default=900)
    p.add_argument("--json", action="store_true")
    p.set_defaults(func=cmd_run)

    p = sub.add_parser("status", help="show a job directory status")
    p.add_argument("--job-dir", required=True)
    p.add_argument("--json", action="store_true")
    p.set_defaults(func=cmd_status)

    p = sub.add_parser("export-srt", help="export target.srt from a job directory")
    p.add_argument("--job-dir", required=True)
    p.add_argument("--output", default=None)
    p.add_argument("--json", action="store_true")
    p.set_defaults(func=cmd_export_srt)

    p = sub.add_parser("mcp-config", help="print an MCP client config snippet")
    p.add_argument("--json", action="store_true")
    p.set_defaults(func=cmd_mcp_config)

    p = sub.add_parser("selftest", help="run built-in offline checks")
    p.set_defaults(func=cmd_selftest)
    return ap


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())