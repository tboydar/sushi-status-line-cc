#!/usr/bin/env bash
# 🍣 一鍵準備：chmod + 印出要貼進 settings.json 的 JSON 片段
# 不會自動改你的 settings.json，貼上動作留給你自己。
#
#   ./install.sh          印出說明與片段
#   ./install.sh --json   只印 JSON 物件（給想用 jq 自己合併的人）
#   ./install.sh --write  備份後把 statusLine 合併進 ~/.claude/settings.json（原子寫入）
#   ./install.sh --restore 還原最近一次 --write 之前的設定
#   ./install.sh --write --settings FILE  指定設定檔（--restore 同樣可用）

set -e
export LC_ALL=C   # 下面的 [A-Za-z…] 要照 byte 比對，不能跟著使用者的定序走

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/sushi-statusline.sh"
DEMO="$HERE/demo.sh"

if [ ! -f "$SCRIPT" ]; then
  echo "❌ 找不到 sushi-statusline.sh，確認你在正確的資料夾執行" >&2
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "❌ 需要 jq（status line 本身也要用）。macOS：brew install jq；Debian / Ubuntu：sudo apt install jq" >&2
  exit 1
fi

chmod +x "$SCRIPT" "$DEMO" 2>/dev/null || true

# shq 路徑 → REPLY：路徑裡有空白或特殊字元時包成單引號字串（' 本身寫成 '\''），可以直接貼進 shell。
# 取代用的字串先放進變數：直接在 ${…//…/…} 裡寫反斜線，各版 bash 的解讀不一樣。
SQ="'"
SQ_ESCAPED="'\\''"
shq() {
  case $1 in
    *[!A-Za-z0-9_./-]*) REPLY="'${1//$SQ/$SQ_ESCAPED}'" ;;
    *) REPLY=$1 ;;
  esac
}
# Claude Code 會把 command 整串交給 shell 執行，所以先做 shell 引號，再交給 jq 做 JSON 跳脫
shq "$SCRIPT"; COMMAND=$REPLY
shq "$DEMO";   DEMO_COMMAND=$REPLY
shq "$HERE/install.sh"; INSTALL_COMMAND=$REPLY
SNIPPET=$(jq -n --arg command "$COMMAND" \
  '{statusLine: {type: "command", command: $command, refreshInterval: 1}}')

# ── 參數 ──
MODE=print
SETTINGS=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json
while [ $# -gt 0 ]; do
  case $1 in
    --json | --write | --restore)
      MODE=${1#--}
      shift
      ;;
    --settings)
      if [ $# -lt 2 ] || [ -z "$2" ]; then
        echo "❌ --settings 需要一個檔案路徑" >&2
        exit 2
      fi
      SETTINGS=$2
      shift 2
      ;;
    -h | --help)
      cat <<'EOF'
用法：
  ./install.sh                         印出設定片段與說明（預設，不改任何檔案）
  ./install.sh --json                  只印 statusLine 的 JSON 物件
  ./install.sh --write                 備份後把 statusLine 寫進 ~/.claude/settings.json
  ./install.sh --restore               還原最近一次 --write 之前的設定
  ./install.sh --write --settings FILE 指定要寫入的設定檔（--restore 同樣可用）

預設設定檔：~/.claude/settings.json（若有設 CLAUDE_CONFIG_DIR 則在其下）
EOF
      exit 0
      ;;
    *)
      echo "❌ 不認得的參數：$1（用 --help 看用法）" >&2
      exit 2
      ;;
  esac
done

# 先寫到目標檔同一目錄的暫存檔，再用 mv 原子替換；中途失敗不會留下寫一半的 settings.json
write_atomic() {  # write_atomic 目標檔 來源檔（- 代表從 stdin 讀）
  local dest=$1 src=$2 dir tmp
  dir=$(dirname "$dest")
  mkdir -p "$dir" || return 1
  tmp=$(mktemp "$dir/.sushi-settings.XXXXXX") || return 1
  if [ "$src" = "-" ]; then
    cat >"$tmp" || { rm -f "$tmp"; return 1; }
  else
    cp -p "$src" "$tmp" || { rm -f "$tmp"; return 1; }
  fi
  mv -f "$tmp" "$dest" || { rm -f "$tmp"; return 1; }
}

BACKUP="$SETTINGS.sushi-backup"
ABSENT_MARK="$BACKUP.absent"

if [ "$MODE" = "write" ]; then
  if [ -f "$SETTINGS" ]; then
    if ! jq -e 'type == "object"' "$SETTINGS" >/dev/null 2>&1; then
      echo "❌ $SETTINGS 不是合法的 JSON 物件；沒有做任何修改" >&2
      exit 1
    fi
    MERGED=$(jq --argjson snippet "$SNIPPET" '.statusLine = $snippet.statusLine' "$SETTINGS") || {
      echo "❌ 無法合併 $SETTINGS；沒有做任何修改" >&2
      exit 1
    }
    if [ ! -e "$BACKUP" ] && [ ! -e "$ABSENT_MARK" ]; then
      cp -p "$SETTINGS" "$BACKUP" || { echo "❌ 無法建立備份 $BACKUP；沒有做任何修改" >&2; exit 1; }
    fi
  else
    MERGED=$SNIPPET
    if [ ! -e "$BACKUP" ] && [ ! -e "$ABSENT_MARK" ]; then
      mkdir -p "$(dirname "$SETTINGS")" || { echo "❌ 無法建立設定目錄" >&2; exit 1; }
      : >"$ABSENT_MARK" || { echo "❌ 無法標記原始檔案不存在；沒有做任何修改" >&2; exit 1; }
    fi
  fi
  printf '%s\n' "$MERGED" | write_atomic "$SETTINGS" - || {
    echo "❌ 寫入 $SETTINGS 失敗；原設定未被替換" >&2
    exit 1
  }
  echo "✅ 已把 statusLine 寫入 $SETTINGS"
  if [ -f "$BACKUP" ]; then
    echo "   原始設定已備份到：$BACKUP"
  else
    echo "   原本沒有這支檔案；之後執行 --restore 會將它移除"
  fi
  echo "   重啟 Claude Code session 後生效；還原：$INSTALL_COMMAND --restore --settings \"$SETTINGS\""
  exit 0
fi

if [ "$MODE" = "restore" ]; then
  if [ -f "$BACKUP" ]; then
    write_atomic "$SETTINGS" "$BACKUP" || { echo "❌ 還原 $SETTINGS 失敗；備份仍在 $BACKUP" >&2; exit 1; }
    rm -f "$BACKUP" "$ABSENT_MARK"
    echo "✅ 已從備份還原 $SETTINGS（備份已移除）"
    exit 0
  fi
  if [ -e "$ABSENT_MARK" ]; then
    rm -f "$SETTINGS" "$ABSENT_MARK"
    echo "✅ 原本沒有設定檔，已移除 $SETTINGS"
    exit 0
  fi
  echo "❌ 找不到備份：$BACKUP（沒有可還原的內容）" >&2
  exit 1
fi

if [ "$MODE" = "json" ]; then
  printf '%s\n' "$SNIPPET"
  exit 0
fi

# 給人複製的片段：只有 "statusLine" 這個 key，整段往右縮兩格
# （heredoc 裡不會解讀 $'\n'，所以先在外面把每個換行換成「換行 + 兩格」）
NL=$'\n'
FRAGMENT=$(printf '%s' "$SNIPPET" | jq '.statusLine')
FRAGMENT=${FRAGMENT//$NL/$NL  }

cat <<EOF

🍣 準備完成！

請把以下片段加入 ~/.claude/settings.json 的最上層（若已有其他欄位，只要合併 "statusLine" key）：

  "statusLine": $FRAGMENT

步驟：
  1. 打開 ~/.claude/settings.json
  2. 貼入上面片段（注意跟現有內容間的逗號）
  3. 存檔
  4. 重啟 Claude Code session

想先看效果？
  $DEMO_COMMAND

或者讓安裝程式備份後直接寫入（可還原）？
  $INSTALL_COMMAND --write

EOF
