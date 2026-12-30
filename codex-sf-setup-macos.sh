#!/bin/bash
# codex-sf-setup-macos.sh
# 硅基流动 Codex 一键配置脚本 (macOS / Linux / WSL)
# 版本: 1.1.0
# 用法: bash <(curl -fsSL https://docs.siliconflow.cn/scripts/codex-sf-setup-macos.sh)

set -euo pipefail

VERSION="1.1.0"
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
CONFIG_FILE="$CODEX_HOME/config.toml"
BACKUP_DIR="$CODEX_HOME/backup-siliconflow"
ORIGINAL_BACKUP="$BACKUP_DIR/config.toml.original"
CATALOG_FILE="$CODEX_HOME/sf-catalog.json"

# 颜色
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${CYAN}╔══════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║  硅基流动 Codex 配置脚本 v${VERSION}          ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════╝${NC}"
echo ""

# 检查 codex 目录
if [ ! -d "$CODEX_HOME" ]; then
    echo -e "${RED}错误: 未找到 Codex 配置目录 $CODEX_HOME${NC}"
    echo "请先安装 Codex CLI 或 ChatGPT 桌面端并运行一次。"
    exit 1
fi

# 从现有 config.toml 中读取已配置的 SiliconCloud API Key（不再单独落盘缓存文件）
STORED_KEY=""
if [ -f "$CONFIG_FILE" ]; then
    STORED_KEY=$(python3 - "$CONFIG_FILE" << 'PYEOF' 2>/dev/null || true
import re, sys
in_sf = False
for line in open(sys.argv[1], encoding="utf-8"):
    s = line.strip()
    m = re.match(r'^\[([^\]]+)\]\s*$', s)
    if m:
        in_sf = (m.group(1) == "model_providers.siliconflow")
        continue
    if in_sf:
        km = re.match(r'^experimental_bearer_token\s*=\s*"([^"]+)"', s)
        if km:
            print(km.group(1))
            break
PYEOF
)
fi

# 默认 API 地址与默认模型（可通过 SILICONFLOW_BASE_URL 环境变量覆盖）
BASE_URL="${SILICONFLOW_BASE_URL:-https://api.siliconflow.cn/v1}"
DEFAULT_MODEL="deepseek-ai/DeepSeek-V4.1-Flash"

show_menu() {
    echo -e "请选择操作:"
    echo -e "  ${BOLD}1${NC}) 修改 Codex 配置"
    echo -e "  ${BOLD}2${NC}) 还原 Codex 配置"
    echo -e "  ${BOLD}3${NC}) 退出"
    echo ""
    read -p "请输入选项 [1-3]: " choice
}

show_menu

case "$choice" in
    1)
        ;;
    2)
        echo -e "${YELLOW}恢复默认配置...${NC}"
        RESTORED=0

        is_sf_config() {
            grep -qE 'siliconflow\.cn|model_provider[[:space:]]*=[[:space:]]*"(siliconflow|sf_uat2)"' "$1" 2>/dev/null
        }

        if [ -f "$ORIGINAL_BACKUP" ] && ! is_sf_config "$ORIGINAL_BACKUP"; then
            cp "$ORIGINAL_BACKUP" "$CONFIG_FILE"
            chmod 600 "$CONFIG_FILE"
            echo -e "${GREEN}已恢复到最初备份: $ORIGINAL_BACKUP${NC}"
            RESTORED=1
        elif [ -d "$BACKUP_DIR" ]; then
            while IFS= read -r cand; do
                if [ -f "$cand" ] && ! is_sf_config "$cand"; then
                    cp "$cand" "$CONFIG_FILE"
                    chmod 600 "$CONFIG_FILE"
                    echo -e "${GREEN}已恢复到备份: $cand${NC}"
                    RESTORED=1
                    break
                fi
            done < <(ls -tr "$BACKUP_DIR"/config.toml.bak.* 2>/dev/null || true)
        fi

        if [ "$RESTORED" -eq 0 ] && [ -f "$CONFIG_FILE" ]; then
            echo -e "${YELLOW}未找到不含 SiliconCloud 的原始备份，将直接从 config.toml 移除 SiliconCloud 配置...${NC}"
            python3 - "$CONFIG_FILE" << 'PYEOF'
import re, sys

path = sys.argv[1]
lines = open(path, encoding="utf-8").readlines()
drop_top_keys = {
    "model", "model_provider", "forced_login_method", "review_model",
    "model_catalog_json", "show_raw_agent_reasoning", "suppress_unstable_features_warning",
}
out = []
in_section = False
skip_section = False

for line in lines:
    stripped = line.strip()
    m = re.match(r'^\[([^\]]+)\]\s*$', stripped)
    if m:
        in_section = True
        sec = m.group(1)
        skip_section = bool(re.match(r'^model_providers\.(siliconflow|sf_uat2)(\.|$)', sec))
        if not skip_section:
            out.append(line)
        continue
    if skip_section:
        continue
    if not in_section:
        km = re.match(r'^([A-Za-z0-9_-]+)\s*=', stripped)
        if km and km.group(1) in drop_top_keys:
            continue
    out.append(line)

with open(path, "w", encoding="utf-8") as f:
    f.writelines(out)
PYEOF
            chmod 600 "$CONFIG_FILE"
            echo -e "${GREEN}已从 $CONFIG_FILE 移除 SiliconCloud 相关配置${NC}"
        fi

        # 删除 sf 相关文件
        rm -f "$CATALOG_FILE"
        rm -f "$CODEX_HOME/.sf-api-key"

        echo ""
        echo -e "${GREEN}╔══════════════════════════════════════════╗${NC}"
        echo -e "${GREEN}║  还原成功！已恢复默认 Codex 配置           ║${NC}"
        echo -e "${GREEN}╚══════════════════════════════════════════╝${NC}"
        echo ""
        echo -e "  已清理模型清单与缓存 Key（如使用 ChatGPT 桌面端，请重启应用生效）"
        echo ""
        if [ -t 0 ]; then
            read -p "按回车键退出..." _
        fi
        exit 0
        ;;
    3)
        echo "退出"
        exit 0
        ;;
    *)
        echo -e "${RED}无效选项${NC}"
        exit 1
        ;;
esac

echo ""
echo -e "${BOLD}API 地址: ${BASE_URL}${NC}"
echo -e "${BOLD}默认模型: ${DEFAULT_MODEL}（进入 Codex 后可随时切换）${NC}"
echo ""

# 获取 API Key
if [ -n "$STORED_KEY" ]; then
    echo -e "找到已存储的 API Key: ${STORED_KEY:0:8}...${STORED_KEY: -4}"
    read -p "是否使用此 Key？[Y/n]: " use_stored
    if [[ "$use_stored" =~ ^[Yy]$ || -z "$use_stored" ]]; then
        API_KEY="$STORED_KEY"
    else
        read -p "请输入 SiliconCloud API Key: " API_KEY
    fi
else
    read -p "请输入 SiliconCloud API Key: " API_KEY
fi

if [ -z "$API_KEY" ]; then
    echo -e "${RED}错误: API Key 不能为空${NC}"
    exit 1
fi

echo ""
echo -e "${CYAN}开始配置...${NC}"

# 1. 备份现有配置
echo -e "  ${BOLD}1/4${NC} 备份现有配置..."
mkdir -p "$BACKUP_DIR"
BACKUP_TIMESTAMP=$(date +%Y%m%d%H%M%S)
if [ -f "$CONFIG_FILE" ]; then
    cp "$CONFIG_FILE" "$BACKUP_DIR/config.toml.bak.$BACKUP_TIMESTAMP"
    chmod 600 "$BACKUP_DIR/config.toml.bak.$BACKUP_TIMESTAMP"
    echo -e "     ${GREEN}已备份到 $BACKUP_DIR/config.toml.bak.$BACKUP_TIMESTAMP${NC}"
    if [ ! -f "$ORIGINAL_BACKUP" ] && ! grep -qE 'siliconflow\.cn|model_provider[[:space:]]*=[[:space:]]*"(siliconflow|sf_uat2)"' "$CONFIG_FILE" 2>/dev/null; then
        cp "$CONFIG_FILE" "$ORIGINAL_BACKUP"
        chmod 600 "$ORIGINAL_BACKUP"
        echo -e "     ${GREEN}已保存初始备份 $ORIGINAL_BACKUP${NC}"
    fi
else
    echo -e "     ${YELLOW}配置文件不存在，将新建${NC}"
fi

# 2. 写入模型目录文件（包含常用模型列表，用户可在 Codex 内自由切换）
echo -e "  ${BOLD}2/4${NC} 写入模型目录..."

cat > "$CATALOG_FILE" << 'EOF'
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
EOF

echo -e "     ${GREEN}已写入 $CATALOG_FILE${NC}"

# 3. 更新 config.toml
echo -e "  ${BOLD}3/4${NC} 更新配置文件..."

TEMP_CONFIG=$(mktemp)

cat > "$TEMP_CONFIG" << EOF
model = "$DEFAULT_MODEL"
model_provider = "siliconflow"
forced_login_method = "api"
model_reasoning_effort = "medium"
show_raw_agent_reasoning = true
suppress_unstable_features_warning = true
model_catalog_json = "$CATALOG_FILE"

[model_providers.siliconflow]
name = "SiliconCloud"
base_url = "$BASE_URL"
wire_api = "responses"
experimental_bearer_token = "$API_KEY"

[model_providers.siliconflow.capabilities]
remote_compaction = "unsupported"

[desktop]
enabled-reasoning-efforts = ["low", "medium", "high"]
EOF

# 如果旧配置存在，保留 projects、mcp_servers、plugins 等段
if [ -f "$CONFIG_FILE" ]; then
    awk '
    BEGIN { keep = 0 }
    /^\[projects\./ { keep = 1; print; next }
    /^\[mcp_servers\./ { keep = 1; print; next }
    /^\[plugins\./ { keep = 1; print; next }
    /^\[marketplaces\./ { keep = 1; print; next }
    /^\[tui/ { keep = 1; print; next }
    /^\[shell_environment_policy/ { keep = 1; print; next }
    /^\[/ && keep == 1 { keep = 0 }
    keep == 1 { print }
    ' "$CONFIG_FILE" >> "$TEMP_CONFIG"
fi

# 4. 检查并替换
echo -e "  ${BOLD}4/4${NC} 检查并替换配置文件..."

if python3 -c "
import json, sys
with open('$CATALOG_FILE') as f:
    catalog = json.load(f)
assert catalog.get('models'), 'empty catalog'
with open('$TEMP_CONFIG') as f:
    content = f.read()
for key in ('siliconflow', 'wire_api', 'remote_compaction'):
    if key not in content:
        sys.exit(1)
" 2>/dev/null; then
    cp "$TEMP_CONFIG" "$CONFIG_FILE"
    chmod 600 "$CONFIG_FILE"
    echo -e "     ${GREEN}配置文件已更新${NC}"
else
    echo -e "     ${RED}配置文件校验失败，未替换${NC}"
    echo "      临时文件: $TEMP_CONFIG"
    exit 1
fi

rm -f "$TEMP_CONFIG"

echo ""
echo -e "${GREEN}╔══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║  配置成功！                                ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════╝${NC}"
echo ""
echo -e "${BOLD}配置摘要:${NC}"
echo -e "  默认模型: $DEFAULT_MODEL"
echo -e "  已配置列表: DeepSeek (5), GLM (4), Kimi (2), Qwen (3), XingChenAGI (1)（共 15 个）"
echo -e "  提供方:   SiliconCloud"
echo -e "  API 地址: $BASE_URL"
echo -e "  协议:     Responses API（客户端本地压缩）"
echo -e "  模型清单: $CATALOG_FILE"
echo -e "  备份位置: $BACKUP_DIR/config.toml.bak.$BACKUP_TIMESTAMP"
echo ""
echo -e "${BOLD}下一步:${NC}"
echo -e "  1. 进入项目目录: cd /path/to/my-project"
echo -e "  2. 启动 Codex:  codex"
echo -e "  3. 在 Codex 中输入 /model（或在桌面端模型选择器中）随时切换模型"
echo -e "  4. 如使用 ChatGPT 桌面端，请重启应用生效"
echo ""
echo -e "${BOLD}如需还原原配置:${NC}"
echo -e "  重新运行本脚本，选择第 2 项"
echo ""
if [ -t 0 ]; then
    read -p "按回车键退出..." _
fi
