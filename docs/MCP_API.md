# MCP API · Z-Dub Studio

`tools/zdub_mcp.py` 是标准 MCP stdio 服务（JSON-RPC 2.0，协议版本 `2024-11-05`，Python 3.10+ 仅标准库）。stdout 只输出 JSON-RPC 帧，日志/异常不污染 stdout。支持 `initialize`、`notifications/initialized`、`ping`、`tools/list`、`tools/call`，并对 `resources/list`、`prompts/list` 返回空列表。

## 工具列表（5）

- `zdub_server_info`：无参数；返回服务名、版本、Python 版本、配置路径、默认语言/音色、音色与语言枚举。
- `zdub_detect_dependencies`：参数 `config?`；返回 `ok`、`checks[]`（id/label/ok/detail）、`missing[]`、`general`。
- `zdub_translate_video`：参数 `input`（必填，本地路径）、`outdir?`、`source_lang?`、`target_lang?`、`voice?`、`timeout_seconds?`（10–3600，默认 900）、`config?`；返回 `ok`、`job_dir`、`elapsed_s`、`exit_code`、`output_mp4`、`source_srt`、`target_srt`、`dub_wav`、`cue_count`、`cues[]`、`status`、`last_progress`、`summary`，失败带 `error`、`message`、`log_tail`。
- `zdub_get_job_status`：参数 `job_dir`（必填）；返回 `ok`、`status`、`stages_done[]`、`cue_count`、`cues[]`、`outputs{}`、`last_progress`、`summary`。
- `zdub_export_srt`：参数 `job_dir`（必填）、`output?`（目标文件或目录）；返回 `ok`、`path`、`bytes`、`content`。

结果主体位于 `result.content[0].text`（JSON 字符串）；工具执行失败时 `result.isError=true`。参数缺失/非法返回 `isError=true` 与 `{"ok":false,"error":"invalid_arguments"}`；未知工具返回 `unknown_tool`；未知方法返回 JSON-RPC 错误 `-32601`。

## 调用示例（stdio，按行分隔 JSON）

```json
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"agent","version":"1.0"}}}
{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}
{"jsonrpc":"2.0","id":2,"method":"ping"}
{"jsonrpc":"2.0","id":3,"method":"tools/list"}
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"zdub_detect_dependencies","arguments":{}}}
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"zdub_translate_video","arguments":{"input":"demo.mp4","target_lang":"zh","voice":"3","outdir":"out/demo","timeout_seconds":600}}}
{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"zdub_get_job_status","arguments":{"job_dir":"out/demo"}}}
{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"zdub_export_srt","arguments":{"job_dir":"out/demo","output":"out/demo/exported.srt"}}}
```

## 客户端配置

默认可与 Z-AgentHub 联调，也可被任意标准 MCP 客户端（LM Studio、Claude Desktop、Cursor 等）拉起：`python tools\zdub_cli.py mcp-config` 会输出可直接粘贴的配置片段：

```json
{"mcpServers":{"z-dub-studio":{"command":"python","args":["-X","utf8","tools/zdub_mcp.py"],"env":{}}}}
```

说明：

- 传输为本地 stdio，不监听网络端口、无远程鉴权；文件读写仅限调用参数指定的本地路径与 `settings.ini` 中配置的组件目录。
- `zdub_translate_video` 当前为同步调用：服务进程在本地流水线完成（或超时）后返回结果；任务期间 stdio 逐条处理消息，不会并发执行第二条翻译请求。
- 服务不调用任何云端接口，不上传素材；不调用豆包图像模型。
- 真实端到端测试脚本：`tests/mcp_e2e.py`（协议 11 项；加 `--real-run` 共 19 项，覆盖真实 18 秒视频翻译、状态查询与 SRT 导出，结果写入 `docs/verification.md`）。