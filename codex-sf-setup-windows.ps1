# codex-sf-setup-windows.ps1
# 硅基流动 Codex 一键配置脚本 (Windows PowerShell)
# 版本: 1.1.0
# 用法: irm https://docs.siliconflow.cn/scripts/codex-sf-setup-windows.ps1 | iex

$ErrorActionPreference = "Stop"

$Version = "1.1.0"
if ($env:CODEX_HOME) {
    $CodexHome = $env:CODEX_HOME
} else {
    $CodexHome = Join-Path $HOME ".codex"
}

$ConfigFile = Join-Path $CodexHome "config.toml"
$BackupDir = Join-Path $CodexHome "backup-siliconflow"
$OriginalBackup = Join-Path $BackupDir "config.toml.original"
$CatalogFile = Join-Path $CodexHome "sf-catalog.json"
$ApiKeyFile = Join-Path $CodexHome ".sf-api-key"

# 默认 API 地址与默认模型（可通过 SILICONFLOW_BASE_URL 环境变量覆盖）
if ($env:SILICONFLOW_BASE_URL) {
    $BaseUrl = $env:SILICONFLOW_BASE_URL
} else {
    $BaseUrl = "https://api.siliconflow.cn/v1"
}
$DefaultModel = "deepseek-ai/DeepSeek-V4.1-Flash"

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8NoBom {
    param(
        [string]$Path,
        [string]$Content
    )
    [System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
}

function Test-IsSfConfig {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return $false }
    $raw = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    return ($raw -match 'siliconflow\.cn' -or $raw -match 'model_provider\s*=\s*"(siliconflow|sf_uat2)"')
}

function Wait-Exit {
    try {
        $null = Read-Host "按回车键退出"
    } catch {
        # 非交互模式忽略
    }
}

Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "  硅基流动 Codex 配置脚本 v$Version (Windows)" -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""

# 检查 .codex 目录
if (-not (Test-Path $CodexHome)) {
    Write-Host "错误: 未找到 Codex 配置目录 $CodexHome" -ForegroundColor Red
    Write-Host "请先安装 Codex CLI 或 ChatGPT 桌面端并运行一次。"
    Wait-Exit
    return
}

# 从现有 config.toml 中读取已配置的 SiliconCloud API Key（不再单独落盘缓存文件）
$StoredKey = ""
if (Test-Path $ConfigFile) {
    $inSf = $false
    foreach ($line in [System.IO.File]::ReadAllLines($ConfigFile, [System.Text.Encoding]::UTF8)) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^\[([^\]]+)\]\s*$') {
            $inSf = ($Matches[1] -eq "model_providers.siliconflow")
            continue
        }
        if ($inSf -and ($trimmed -match '^experimental_bearer_token\s*=\s*"([^"]+)"')) {
            $StoredKey = $Matches[1].Trim()
            break
        }
    }
}

Write-Host "请选择操作:"
Write-Host "  1) 修改 Codex 配置"
Write-Host "  2) 还原 Codex 配置"
Write-Host "  3) 退出"
Write-Host ""
$choice = (Read-Host "请输入选项 [1-3]").Trim()

switch ($choice) {
    "1" { }
    "2" {
        Write-Host "恢复默认配置..." -ForegroundColor Yellow
        $restored = $false

        if ((Test-Path $OriginalBackup) -and (-not (Test-IsSfConfig $OriginalBackup))) {
            Copy-Item -Path $OriginalBackup -Destination $ConfigFile -Force
            Write-Host "已恢复到最初备份: $OriginalBackup" -ForegroundColor Green
            $restored = $true
        } elseif (Test-Path $BackupDir) {
            $backups = Get-ChildItem -Path $BackupDir -Filter "config.toml.bak.*" -File | Sort-Object LastWriteTime
            foreach ($b in $backups) {
                if (-not (Test-IsSfConfig $b.FullName)) {
                    Copy-Item -Path $b.FullName -Destination $ConfigFile -Force
                    Write-Host "已恢复到备份: $($b.FullName)" -ForegroundColor Green
                    $restored = $true
                    break
                }
            }
        }

        if ((-not $restored) -and (Test-Path $ConfigFile)) {
            Write-Host "未找到不含 SiliconCloud 的原始备份，将直接从 config.toml 移除 SiliconCloud 配置..." -ForegroundColor Yellow
            $lines = [System.IO.File]::ReadAllLines($ConfigFile, [System.Text.Encoding]::UTF8)
            $dropTopKeys = @(
                "model", "model_provider", "forced_login_method", "review_model",
                "model_catalog_json", "show_raw_agent_reasoning", "suppress_unstable_features_warning"
            )
            $out = New-Object System.Collections.Generic.List[string]
            $inSection = $false
            $skipSection = $false

            foreach ($line in $lines) {
                $trimmed = $line.Trim()
                if ($trimmed -match '^\[([^\]]+)\]\s*$') {
                    $inSection = $true
                    $sec = $Matches[1]
                    $skipSection = ($sec -match '^model_providers\.(siliconflow|sf_uat2)(\.|$)')
                    if (-not $skipSection) {
                        $out.Add($line)
                    }
                    continue
                }
                if ($skipSection) { continue }
                if (-not $inSection) {
                    if ($trimmed -match '^([A-Za-z0-9_-]+)\s*=') {
                        if ($dropTopKeys -contains $Matches[1]) {
                            continue
                        }
                    }
                }
                $out.Add($line)
            }
            Write-Utf8NoBom -Path $ConfigFile -Content (($out -join "`n") + "`n")
            Write-Host "已从 $ConfigFile 移除 SiliconCloud 相关配置" -ForegroundColor Green
        }

        if (Test-Path $CatalogFile) { Remove-Item -Path $CatalogFile -Force }
        if (Test-Path $ApiKeyFile) { Remove-Item -Path $ApiKeyFile -Force }

        Write-Host ""
        Write-Host "==========================================" -ForegroundColor Green
        Write-Host "  还原成功！已恢复默认 Codex 配置" -ForegroundColor Green
        Write-Host "==========================================" -ForegroundColor Green
        Write-Host ""
        Write-Host "  已清理模型清单与缓存 Key（如使用 ChatGPT 桌面端，请重启应用生效）"
        Write-Host ""
        Wait-Exit
        return
    }
    "3" {
        Write-Host "退出"
        return
    }
    default {
        Write-Host "无效选项" -ForegroundColor Red
        Wait-Exit
        return
    }
}

Write-Host ""
Write-Host "API 地址: $BaseUrl"
Write-Host "默认模型: $DefaultModel（进入 Codex 后可随时切换）"
Write-Host ""

# 获取 API Key（可见输入）
if ($StoredKey.Length -ge 12) {
    $masked = $StoredKey.Substring(0, 8) + "..." + $StoredKey.Substring($StoredKey.Length - 4)
    Write-Host "找到已存储的 API Key: $masked"
    $useStored = (Read-Host "是否使用此 Key？[Y/n]").Trim()
    if ($useStored -eq "" -or $useStored -match '^[Yy]$') {
        $ApiKey = $StoredKey
    } else {
        $ApiKey = (Read-Host "请输入 SiliconCloud API Key").Trim()
    }
} elseif ($StoredKey.Length -gt 0) {
    $useStored = (Read-Host "找到已存储的 API Key，是否使用？[Y/n]").Trim()
    if ($useStored -eq "" -or $useStored -match '^[Yy]$') {
        $ApiKey = $StoredKey
    } else {
        $ApiKey = (Read-Host "请输入 SiliconCloud API Key").Trim()
    }
} else {
    $ApiKey = (Read-Host "请输入 SiliconCloud API Key").Trim()
}

if ([string]::IsNullOrWhiteSpace($ApiKey)) {
    Write-Host "错误: API Key 不能为空" -ForegroundColor Red
    Wait-Exit
    return
}

Write-Host ""
Write-Host "开始配置..." -ForegroundColor Cyan

# 1. 备份现有配置
Write-Host "  1/4 备份现有配置..."
if (-not (Test-Path $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
}
$BackupTimestamp = Get-Date -Format "yyyyMMddHHmmss"
$BackupFile = Join-Path $BackupDir "config.toml.bak.$BackupTimestamp"
if (Test-Path $ConfigFile) {
    Copy-Item -Path $ConfigFile -Destination $BackupFile -Force
    Write-Host "     已备份到 $BackupFile" -ForegroundColor Green
    if ((-not (Test-Path $OriginalBackup)) -and (-not (Test-IsSfConfig $ConfigFile))) {
        Copy-Item -Path $ConfigFile -Destination $OriginalBackup -Force
        Write-Host "     已保存初始备份 $OriginalBackup" -ForegroundColor Green
    }
} else {
    Write-Host "     配置文件不存在，将新建" -ForegroundColor Yellow
}

# 2. 写入模型清单文件
Write-Host "  2/4 写入模型清单..."

$CatalogJson = @'
{
  "models": [
    {
      "slug": "deepseek-ai/DeepSeek-V4.1-Flash",
      "display_name": "DeepSeek V4.1 Flash (SiliconFlow)",
      "description": "DeepSeek V4.1 Flash via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 1048576,
      "max_context_window": 1048576,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 0
    },
    {
      "slug": "deepseek-ai/DeepSeek-V4-Flash",
      "display_name": "DeepSeek V4 Flash (SiliconFlow)",
      "description": "DeepSeek V4 Flash via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 1048576,
      "max_context_window": 1048576,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 1
    },
    {
      "slug": "deepseek-ai/DeepSeek-V4-Pro",
      "display_name": "DeepSeek V4 Pro (SiliconFlow)",
      "description": "DeepSeek V4 Pro via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 1048576,
      "max_context_window": 1048576,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 2
    },
    {
      "slug": "deepseek-ai/DeepSeek-V3.2",
      "display_name": "DeepSeek V3.2 (SiliconFlow)",
      "description": "DeepSeek V3.2 via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 163840,
      "max_context_window": 163840,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 3
    },
    {
      "slug": "Pro/deepseek-ai/DeepSeek-V3.2",
      "display_name": "DeepSeek V3.2 Pro (SiliconFlow)",
      "description": "DeepSeek V3.2 Pro via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 163840,
      "max_context_window": 163840,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 4
    },
    {
      "slug": "zai-org/GLM-5.2",
      "display_name": "GLM-5.2 (SiliconFlow)",
      "description": "Z.ai GLM-5.2 via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 1048576,
      "max_context_window": 1048576,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 5
    },
    {
      "slug": "zai-org/GLM-5.3",
      "display_name": "GLM-5.3 (SiliconFlow)",
      "description": "Z.ai GLM-5.3 via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 1048576,
      "max_context_window": 1048576,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 6
    },
    {
      "slug": "zai-org/GLM-5.3-Flash",
      "display_name": "GLM-5.3 Flash (SiliconFlow)",
      "description": "Z.ai GLM-5.3 Flash via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 1048576,
      "max_context_window": 1048576,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 7
    },
    {
      "slug": "THUDM/GLM-4-9B-0414",
      "display_name": "GLM-4 9B (SiliconFlow)",
      "description": "THUDM GLM-4-9B-0414 via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 32768,
      "max_context_window": 32768,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 8
    },
    {
      "slug": "moonshotai/Kimi-K2.7-Code",
      "display_name": "Kimi K2.7 Code (SiliconFlow)",
      "description": "Moonshot Kimi K2.7 Code via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 262144,
      "max_context_window": 262144,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 9
    },
    {
      "slug": "Pro/moonshotai/Kimi-K2.6",
      "display_name": "Kimi K2.6 Pro (SiliconFlow)",
      "description": "Moonshot Kimi K2.6 Pro via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 262144,
      "max_context_window": 262144,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 10
    },
    {
      "slug": "Qwen/Qwen3-14B",
      "display_name": "Qwen3 14B (SiliconFlow)",
      "description": "Qwen3 14B via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 131072,
      "max_context_window": 131072,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 11
    },
    {
      "slug": "Qwen/Qwen3-8B",
      "display_name": "Qwen3 8B (SiliconFlow)",
      "description": "Qwen3 8B via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 131072,
      "max_context_window": 131072,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 12
    },
    {
      "slug": "Qwen/Qwen2.5-7B-Instruct",
      "display_name": "Qwen2.5 7B Instruct (SiliconFlow)",
      "description": "Qwen2.5 7B Instruct via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 32768,
      "max_context_window": 32768,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 13
    },
    {
      "slug": "XingChenAGI/Xing4.1-Preview",
      "display_name": "Xing4.1 Preview (SiliconFlow)",
      "description": "XingChenAGI Xing4.1 Preview via SiliconCloud Responses API",
      "prefer_websockets": false,
      "support_verbosity": true,
      "default_verbosity": "low",
      "apply_patch_tool_type": null,
      "input_modalities": [
        "text",
        "image"
      ],
      "truncation_policy": {
        "mode": "tokens",
        "limit": 10000
      },
      "supports_parallel_tool_calls": true,
      "experimental_supported_tools": [],
      "context_window": 1048576,
      "max_context_window": 1048576,
      "effective_context_window_percent": 95,
      "reasoning_summary_format": "experimental",
      "default_reasoning_summary": "none",
      "default_reasoning_level": "medium",
      "supported_reasoning_levels": [
        {
          "effort": "low",
          "description": "快速响应，轻量推理"
        },
        {
          "effort": "medium",
          "description": "平衡速度与推理深度"
        },
        {
          "effort": "high",
          "description": "深度推理，适合复杂任务"
        }
      ],
      "shell_type": "shell_command",
      "visibility": "list",
      "supported_in_api": true,
      "base_instructions": "You are a helpful, concise coding assistant running inside Codex. Use the provided function tools directly via structured tool calls whenever you need to inspect files, run shell commands, or edit code. Never print raw <tool_call> tags as plain text.",
      "priority": 14
    }
  ]
}
'@

Write-Utf8NoBom -Path $CatalogFile -Content ($CatalogJson + "`n")
Write-Host "     已写入 $CatalogFile" -ForegroundColor Green

# 3. 更新 config.toml（TOML 中路径统一用正斜杠避免反斜杠转义问题）
Write-Host "  3/4 更新配置文件..."

$CatalogPathForToml = $CatalogFile.Replace("\", "/")
$ConfigLines = New-Object System.Collections.Generic.List[string]
$HeaderToml = @"
model = "$DefaultModel"
model_provider = "siliconflow"
forced_login_method = "api"
model_reasoning_effort = "medium"
show_raw_agent_reasoning = true
suppress_unstable_features_warning = true
model_catalog_json = "$CatalogPathForToml"

[model_providers.siliconflow]
name = "SiliconCloud"
base_url = "$BaseUrl"
wire_api = "responses"
experimental_bearer_token = "$ApiKey"

[model_providers.siliconflow.capabilities]
remote_compaction = "unsupported"

[desktop]
enabled-reasoning-efforts = ["low", "medium", "high"]
"@
$ConfigLines.Add($HeaderToml)

# 如果旧配置存在，保留 projects、mcp_servers、plugins 等段
if (Test-Path $ConfigFile) {
    $oldLines = [System.IO.File]::ReadAllLines($ConfigFile, [System.Text.Encoding]::UTF8)
    $keep = $false
    foreach ($line in $oldLines) {
        if ($line -match '^\[(projects\.|mcp_servers\.|plugins\.|marketplaces\.|tui|shell_environment_policy)') {
            $keep = $true
            $ConfigLines.Add($line)
            continue
        }
        if ($line -match '^\[' -and $keep) {
            $keep = $false
            continue
        }
        if ($keep) {
            $ConfigLines.Add($line)
        }
    }
}

$NewConfigContent = ($ConfigLines -join "`n") + "`n"

# 4. 校验并替换
Write-Host "  4/4 检查并替换配置文件..."

try {
    $parsedCatalog = $CatalogJson | ConvertFrom-Json
    if (-not $parsedCatalog.models -or $parsedCatalog.models.Count -eq 0) {
        throw "empty catalog"
    }
    if (($NewConfigContent -notmatch 'siliconflow') -or ($NewConfigContent -notmatch 'wire_api') -or ($NewConfigContent -notmatch 'remote_compaction')) {
        throw "missing required config keys"
    }
    Write-Utf8NoBom -Path $ConfigFile -Content $NewConfigContent
    Write-Host "     配置文件已更新" -ForegroundColor Green
} catch {
    Write-Host "     配置文件校验失败，未替换: $_" -ForegroundColor Red
    Wait-Exit
    return
}

Write-Host ""
Write-Host "==========================================" -ForegroundColor Green
Write-Host "  配置成功！" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Green
Write-Host ""
Write-Host "配置摘要:"
Write-Host "  默认模型: $DefaultModel"
Write-Host "  已配置列表: DeepSeek (5), GLM (4), Kimi (2), Qwen (3), XingChenAGI (1)（共 15 个）"
Write-Host "  提供方:   SiliconCloud"
Write-Host "  API 地址: $BaseUrl"
Write-Host "  协议:     Responses API（客户端本地压缩）"
Write-Host "  模型清单: $CatalogFile"
Write-Host "  备份位置: $BackupFile"
Write-Host ""
Write-Host "下一步:"
Write-Host "  1. 进入项目目录: cd C:\path\to\my-project"
Write-Host "  2. 启动 Codex:  codex"
Write-Host "  3. 在 Codex 中输入 /model（或在桌面端模型选择器中）随时切换模型"
Write-Host "  4. 如使用 ChatGPT 桌面端，请重启应用生效"
Write-Host ""
Write-Host "如需还原原配置:"
Write-Host "  重新运行本脚本，选择第 2 项"
Write-Host ""
Wait-Exit
