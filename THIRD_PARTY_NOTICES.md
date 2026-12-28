# 第三方组件与许可说明 · Z-Dub Studio

本仓库原创代码与文档采用 Apache-2.0（见 `LICENSE`）。Z-Dub Studio 本身不打包下列组件的模型与二进制，用户需按各自仓库/发布页在本机部署；具体许可条款以各上游仓库随附文件为准。

- zASR-WhisperCPP 与 whisper.cpp：本地语音识别运行时与 Whisper 模型，遵循上游仓库许可（whisper.cpp 为 MIT；模型许可见上游说明）。
- CTranslate2：本地推理运行时（MIT）；OPUS-MT en-zh / zh-en 翻译模型（Helsinki-NLP 发布，许可与署名要求以模型卡为准）。
- zTTS-Kokoro 与 Kokoro-82M 多语言 ONNX 模型：遵循上游仓库与模型许可（以模型卡为准）。
- FFmpeg：媒体处理工具，遵循所选 FFmpeg 构建的许可（LGPL 或 GPL，取决于编译选项）。
- 测试素材：Blender Foundation 开源电影《Sintel》预告片片段，Creative Commons Attribution 3.0（仅用于文档记录中的验证，不随仓库分发视频文件）。

如上游许可与本页描述存在差异，以上游仓库与发布页为准；发布新的二进制包前应重新核对实际随包组件。