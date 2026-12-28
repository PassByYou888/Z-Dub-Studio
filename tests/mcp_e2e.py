"""Real end-to-end MCP tests for Z-Dub Studio over stdio JSON-RPC 2.0.

Usage:
  python tests/mcp_e2e.py            # protocol + deps + status checks
  python tests/mcp_e2e.py --real-run # additionally translate a real sample clip

The real run needs ZUB_E2E_SAMPLE or samples/sintel_clip_18s.mp4 under the repo
(Ignored by git; see docs/verification.md for the public CC BY 3.0 source).
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MCP = REPO / "tools" / "zdub_mcp.py"


class Client:
    def __init__(self):
        self.p = subprocess.Popen(
            [sys.executable, "-X", "utf8", str(MCP)],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            cwd=str(REPO),
        )
        self.next_id = 0

    def send(self, method, params=None, notify=False):
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        if not notify:
            self.next_id += 1
            msg["id"] = self.next_id
        line = (json.dumps(msg, ensure_ascii=False) + "\n").encode("utf-8")
        self.p.stdin.write(line)
        self.p.stdin.flush()
        if notify:
            return None
        resp_line = self.p.stdout.readline()
        if not resp_line:
            raise RuntimeError("server closed stdout: " + self.p.stderr.read().decode("utf-8", "replace"))
        return json.loads(resp_line.decode("utf-8"))

    def call_tool(self, name, arguments):
        r = self.send("tools/call", {"name": name, "arguments": arguments})
        res = r.get("result", {})
        text = (res.get("content") or [{}])[0].get("text", "{}")
        return res, json.loads(text)

    def close(self):
        try:
            self.p.stdin.close()
        except Exception:
            pass
        try:
            self.p.wait(timeout=5)
        except Exception:
            self.p.kill()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real-run", action="store_true")
    ap.add_argument("--sample", default=os.environ.get("ZUB_E2E_SAMPLE", str(REPO / "samples" / "sintel_clip_18s.mp4")))
    ap.add_argument("--outdir", default="")
    ap.add_argument("--report", default="")
    args = ap.parse_args()
    checks = []

    def chk(name, cond):
        checks.append((name, bool(cond)))
        print("[%s] %s" % ("PASS" if cond else "FAIL", name))

    c = Client()
    try:
        r = c.send("initialize", {"protocolVersion": "2024-11-05", "capabilities": {},
                                  "clientInfo": {"name": "mcp-e2e", "version": "1.0"}})
        chk("initialize protocolVersion", r["result"]["protocolVersion"] == "2024-11-05")
        chk("initialize serverInfo name", r["result"]["serverInfo"]["name"] == "z-dub-studio-mcp")
        c.send("notifications/initialized", {}, notify=True)
        r = c.send("ping")
        chk("ping returns empty result", r.get("result") == {})
        r = c.send("tools/list")
        tools = [t["name"] for t in r["result"]["tools"]]
        chk("tools/list has 5 tools", len(tools) == 5 and "zdub_translate_video" in tools)
        res, info = c.call_tool("zdub_server_info", {})
        chk("server_info ok", res.get("isError") is False and info.get("ok") is True)
        res, deps = c.call_tool("zdub_detect_dependencies", {})
        chk("detect_dependencies returns checks", len(deps.get("checks", [])) >= 10)
        chk("detect_dependencies all ok on configured host", deps.get("ok") is True)
        res, bad = c.call_tool("zdub_translate_video", {})
        chk("invalid arguments rejected", res.get("isError") is True and bad.get("error") == "invalid_arguments")
        r = c.send("no/such/method")
        chk("unknown method -32601", r.get("error", {}).get("code") == -32601)
        res, st = c.call_tool("zdub_get_job_status", {"job_dir": str(REPO / "__missing_job__")})
        chk("missing job status isError", res.get("isError") is True and st.get("ok") is False)
        res, ex = c.call_tool("zdub_export_srt", {"job_dir": str(REPO / "__missing_job__")})
        chk("missing srt export isError", res.get("isError") is True and ex.get("error") == "srt_missing")

        real = None
        if args.real_run:
            sample = Path(args.sample)
            chk("real sample exists", sample.is_file())
            outdir = args.outdir or str(Path(tempfile.gettempdir()) / ("zdub_mcp_e2e_" + time.strftime("%Y%m%d_%H%M%S")))
            res, real = c.call_tool("zdub_translate_video", {
                "input": str(sample), "outdir": outdir,
                "source_lang": "auto", "target_lang": "zh", "voice": "3",
                "timeout_seconds": 600,
            })
            chk("translate_video isError false", res.get("isError") is False)
            chk("translate_video ok", real.get("ok") is True)
            chk("output.mp4 exists", bool(real.get("output_mp4")) and Path(real["output_mp4"]).is_file())
            chk("target.srt exists", bool(real.get("target_srt")) and Path(real["target_srt"]).is_file())
            chk("subtitle cues >= 1", int(real.get("cue_count") or 0) >= 1)
            res, st = c.call_tool("zdub_get_job_status", {"job_dir": outdir})
            chk("get_job_status done", st.get("status") == "done" and st.get("outputs", {}).get("output_mp4"))
            exported = Path(outdir) / "exported.srt"
            res, ex = c.call_tool("zdub_export_srt", {"job_dir": outdir, "output": str(exported)})
            chk("export_srt writes file", ex.get("ok") is True and exported.is_file() and ex.get("bytes", 0) > 0)

        ok = all(x[1] for x in checks)
        summary = {"ok": ok, "passed": sum(1 for x in checks if x[1]), "total": len(checks),
                   "real_run": real, "checks": [{"name": n, "ok": o} for n, o in checks]}
        if args.report:
            Path(args.report).write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
        print("MCP_E2E %d/%d ok=%s" % (summary["passed"], summary["total"], str(ok).lower()))
        return 0 if ok else 1
    finally:
        c.close()


if __name__ == "__main__":
    raise SystemExit(main())