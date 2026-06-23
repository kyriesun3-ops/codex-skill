#!/bin/bash
# ═══════════════════════════════════════════════════════════════
#  autosync.sh — 原型文件变更自动同步到 GitHub
#  (fswatch + FSEvents 事件驱动版)
#
#  用法:
#    ./autosync.sh                前台运行
#    ./autosync.sh status         查看最近同步记录
#    ./autosync.sh install-agent  安装 LaunchAgent（开机自启）
#    ./autosync.sh uninstall-agent  卸载 LaunchAgent

set -uo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"
LOG_FILE="$PROJECT_DIR/.autosync.log"
LATENCY=5
WATCH_TARGETS="src docs public"
WATCH_FILES="index.html package.json vite.config.js README.md .github"

watch_loop() {
  if ! command -v fswatch &>/dev/null; then
    echo "  ❌ 需要 fswatch，请先安装：brew install fswatch"
    exit 1
  fi
  echo "" >> "$LOG_FILE"
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] ===== 自动同步启动 =====" >> "$LOG_FILE"
  while true; do
    fswatch -1 -l "$LATENCY" \
      --exclude='\.git/' --exclude='/node_modules/' --exclude='/dist/' \
      --exclude='/修改意见/' --exclude='\.bak\.' --exclude='\.autosync\.' \
      $WATCH_TARGETS $WATCH_FILES 2>/dev/null || true
    poll_once
  done
}

poll_once() {
    if [ -d ".git/rebase-merge" ] || [ -d ".git/rebase-apply" ] || [ -f ".git/MERGE_HEAD" ]; then
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] ⚠️  Git 异常（rebase/merge），跳过" >> "$LOG_FILE"
      return 0
    fi
    if git diff --quiet && git diff --cached --quiet && git ls-files --others --exclude-standard --quiet; then
      return 0
    fi
    git add -A 2>>"$LOG_FILE" || { echo "[$(date '+%Y-%m-%d %H:%M:%S')] ⚠️  git add 失败" >> "$LOG_FILE"; return 0; }
    if git diff --cached --quiet; then return 0; fi
    CHANGED=$(git diff --cached --name-only)
    FILE_COUNT=$(echo "$CHANGED" | wc -l | tr -d ' ')
    PREVIEW=$(echo "$CHANGED" | head -5)
    if [ "$FILE_COUNT" -le 5 ]; then
      COMMIT_MSG="auto-sync: $(date '+%Y-%m-%d %H:%M')\n${PREVIEW}"
    else
      COMMIT_MSG="auto-sync: $(date '+%Y-%m-%d %H:%M')\n${PREVIEW}\n… +$((FILE_COUNT - 5)) more"
    fi
    if git commit -m "$(echo -e "$COMMIT_MSG")" >> "$LOG_FILE" 2>&1; then
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] ✓ 提交 ${FILE_COUNT} 个文件" >> "$LOG_FILE"
    else
      return 0
    fi
    if git push origin main >> "$LOG_FILE" 2>&1; then
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] ✓ 推送到 GitHub" >> "$LOG_FILE"
    else
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] ⚠️  git push 失败，下次自动重试" >> "$LOG_FILE"
    fi
}

show_status() {
  echo ""
  if [ -f "$LOG_FILE" ] && [ -s "$LOG_FILE" ]; then
    echo "  ● 最近同步记录:"
    echo ""
    grep -E "=====|提交|推送到|启动|Error|异常|失败" "$LOG_FILE" | tail -8 | while IFS= read -r line; do echo "    $line"; done
  else
    echo "  ○ 暂无同步记录"
  fi
  if launchctl list com.observability.autosync &>/dev/null 2>&1; then
    echo ""; echo "  ● LaunchAgent: 已加载（登录后自动运行）"
  else
    echo ""; echo "  ○ LaunchAgent: 未加载"
  fi
  echo ""
}

PLIST_NAME="com.observability.autosync.plist"
PLIST_DEST="$HOME/Library/LaunchAgents/$PLIST_NAME"

install_launchd_agent() {
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$PLIST_DEST" << PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.observability.autosync</string>
    <key>ProgramArguments</key>
    <array>
        <string>${PROJECT_DIR}/autosync.sh</string>
        <string>launchd</string>
    </array>
    <key>WorkingDirectory</key>
    <string>${PROJECT_DIR}</string>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>WatchPaths</key>
    <array>
        <string>${PROJECT_DIR}/src</string>
        <string>${PROJECT_DIR}/docs</string>
        <string>${PROJECT_DIR}/public</string>
    </array>
    <key>StandardErrorPath</key>
    <string>${LOG_FILE}</string>
    <key>StandardOutPath</key>
    <string>${LOG_FILE}</string>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    </dict>
    <key>ThrottleInterval</key>
    <integer>5</integer>
</dict>
</plist>
PLIST_EOF
  chmod 644 "$PLIST_DEST"
  launchctl load "$PLIST_DEST" 2>&1
  echo "  ✅ LaunchAgent 已安装并加载"
}

uninstall_launchd_agent() {
  if [ -f "$PLIST_DEST" ]; then
    launchctl unload "$PLIST_DEST" 2>/dev/null || true
    rm -f "$PLIST_DEST"
    echo "  ✅ LaunchAgent 已卸载"
  else
    echo "  ○ LaunchAgent 尚未安装"
  fi
}

case "${1:-live}" in
  live|--live) watch_loop ;;
  launchd|--launchd) watch_loop ;;
  status|--status) show_status ;;
  install-agent) install_launchd_agent ;;
  uninstall-agent) uninstall_launchd_agent ;;
  *)
    echo "用法: $0 {live|launchd|status|install-agent|uninstall-agent}"
    exit 1
    ;;
esac
