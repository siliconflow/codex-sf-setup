# SiliconFlow Codex 一键配置脚本

通过 SiliconCloud Responses API 在 Codex 中使用 SiliconFlow 模型服务。

## 使用方法

### macOS / Linux / WSL

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/SiliconCloud/codex-sf-setup/main/codex-sf-setup-macos.sh)
```

### Windows (PowerShell)

```powershell
irm https://raw.githubusercontent.com/SiliconCloud/codex-sf-setup/main/codex-sf-setup-windows.ps1 | iex
```

## 功能

- 一键配置 Codex 使用 SiliconCloud Responses API
- 内置 15 个模型（DeepSeek / GLM / Kimi / Qwen / XingChenAGI）
- 自动备份原有配置，支持一键还原
- 支持 macOS/Linux/WSL 和 Windows

## 前置要求

- 已安装 Codex CLI 或 ChatGPT 桌面端，并至少运行过一次（生成 `~/.codex` 目录）
- SiliconCloud API Key（[获取地址](https://siliconflow.cn)）

## License

MIT
