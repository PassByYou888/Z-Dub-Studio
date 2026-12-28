# Z-Dub Studio 安装器

- `install.ps1 -SuiteRoot <套件根目录>`：把发布包解压内容安装到 `<SuiteRoot>\tools\z-dub-studio\`，并调用 `register_tool.ps1` 登记到 `<SuiteRoot>\data\installed.json`，供 Z-UpdateCenter 统一管理。
- `register_tool.ps1`：单独登记或更新一个已安装工具（被套件安装器复用）。
- 首次安装不会覆盖已存在的 `bin\settings.ini`；新装时从 `config\settings.ini.example` 生成初始配置，需按本机实际路径修改后再启动。
- 版本：0.3.0（Windows x64 便携目录）。