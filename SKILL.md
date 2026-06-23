---
name: prototype-auto-sync
description: >
  Set up automatic GitHub sync and GitHub Pages deployment for a local prototype project.
  Use when the user wants to: (1) publish their local prototype to a public GitHub Pages URL,
  (2) auto-sync file changes to GitHub via fswatch + macOS LaunchAgent,
  (3) set up a complete prototype→GitHub→Pages pipeline with zero manual steps after initial config.
  Works with any static web project (Vite, React, HTML, etc.).
---

# Prototype Auto-Sync to GitHub Pages

## Overview

Set up a pipeline: **local prototype → GitHub → GitHub Pages** with automatic sync on every file change.

### What this does

1. Initialize git + GitHub remote (if not already set up)
2. Create a GitHub Actions workflow to deploy to GitHub Pages
3. Install fswatch-based auto-sync with macOS LaunchAgent
4. Provide double-click `.command` files to start/stop the sync
5. Verify end-to-end: file change → auto commit → auto push → Pages deploy

 ### Requirements
 
 - **macOS**: FSEvents + LaunchAgent（仅 macOS）
 - **[fswatch](https://github.com/emcrisostomo/fswatch)**: `brew install fswatch`
 - **GitHub account**: SSH key 已配置
 - **项目位置**: 不要放在 `~/Documents/`、`~/Desktop/`、`~/Downloads/` 等 TCC 隐私保护目录下，否则 LaunchAgent 会因权限被拒无法读写文件。推荐 `~/projects/`。
 
### Architecture

```
文件变更 → FSEvents(macOS内核) → fswatch → git add → git commit → git push
                                                                    ↓
                                                      GitHub Actions → GitHub Pages
                                                                    ↓
                                                      用户可访问公网URL
```

- **事件驱动**：利用 macOS 原生 FSEvents API，空闲零 CPU 占用
- **5 秒防抖**：文件停止变更后等待 5 秒再触发，避免连续保存时频繁提交
- **LaunchAgent 托管**：登录后自动运行后台守护进程，无需用户操作

## Setup Steps

Follow these steps in order. If the user already completed some steps, skip them.

### Step 1: Initialize Git & GitHub

```bash
cd /path/to/prototype
git init
git add -A && git commit -m "init: prototype"
```

Create a GitHub repo (through `gh` CLI or browser), then:

```bash
git remote add origin git@github.com:<user>/<repo>.git
git branch -M main
git push -u origin main
```

### Step 2: Create GitHub Actions Pages Deployment

Create `.github/workflows/deploy.yml` from the template in `assets/deploy.yml`.

The workflow:
- Triggers on push to `main`
- Builds the Vite/static project
- Deploys to GitHub Pages
- Outputs the public URL

After first push with the workflow, tell user:
1. Go to GitHub repo → **Settings → Pages**
2. Under "Source", select **GitHub Actions** (not "Deploy from a branch")
3. The URL will be `https://<user>.github.io/<repo>/`
4. Wait for the first Action run to complete

### Step 3: Install Auto-Sync Infrastructure

Copy the following files to the project root, maintaining their paths:

| Asset | Destination | Purpose |
|---|---|---|
| `assets/autosync.sh` | `{project}/autosync.sh` | Core sync script (event-driven) |
| `assets/autosync-start.command` | `{project}/autosync-start.command` | Double-click to start sync + install LaunchAgent |
| `assets/autosync-stop.command` | `{project}/autosync-stop.command` | Double-click to stop sync |
| `assets/post-commit` | `{project}/.githooks/post-commit` | Auto-push on manual commit (backup) |

Make all scripts executable:

```bash
chmod +x autosync.sh autosync-start.command autosync-stop.command
chmod +x .githooks/post-commit
```

Configure git to use the custom hooks path:

```bash
git config --local core.hooksPath .githooks
```

### Step 4: Install & Launch Auto-Sync

The user double-clicks `autosync-start.command` from Finder. This:

1. **First time only**: Installs the LaunchAgent (~/Library/LaunchAgents/com.observability.autosync.plist)
   - Registers `autosync.sh launchd` as a LaunchAgent
   - Sets `RunAtLoad` and `KeepAlive` — starts on login, restarts if crashed
   - Sets `WatchPaths` on src/, docs/, public/
   - Loads the plist via `launchctl load`

2. Starts the live monitoring in the Terminal window (foreground, shows log)

If `launchctl load` fails (sandbox block), tell the user to run from a real Terminal instead.

### Step 5: Verify

After setup, trigger a test change:

```bash
echo "# test sync $(date)" >> README.md
```

Wait ~10 seconds (5s debounce + git ops), then check:

```bash
./autosync.sh status
```

A successful sync shows:
```
✓ 提交 N 个文件
✓ 推送到 GitHub
```

Also verify the GitHub Actions run succeeded and the Pages URL is live.

## File Reference

### `autosync.sh`

The core sync script. Usage:

| Command | Description |
|---|---|
| `./autosync.sh` or `./autosync.sh live` | Start foreground monitoring (show log in terminal) |
| `./autosync.sh launchd` | Start in LaunchAgent mode (log to file only) |
| `./autosync.sh status` | Show recent sync records |
| `./autosync.sh install-agent` | Install LaunchAgent plist |
| `./autosync.sh uninstall-agent` | Uninstall LaunchAgent |

Key configuration (inside autosync.sh):
- `LATENCY=5` — debounce seconds after last file change
- `WATCH_TARGETS="src docs public"` — directories to watch
- `WATCH_FILES="index.html package.json vite.config.js README.md .github"` — files to watch

### `autosync-start.command`

- Double-click from Finder → opens Terminal → installs LaunchAgent (if needed) → starts live monitoring
- Can also be added to macOS **System Settings → General → Login Items** to auto-start on login

### `autosync-stop.command`

- Double-click from Finder → stops LaunchAgent + kills any foreground sync processes

### `.githooks/post-commit`

- Auto-runs `git push origin main` after any manual commit
- Provides double insurance if the watcher isn't running

## Troubleshooting

### `launchctl load` fails
If running from a sandboxed environment (Codex), `launchctl load` will fail with "Input/output error".
The user must run `autosync-start.command` from a real Terminal (Finder double-click works).

 ### LaunchAgent 持续崩溃（exit 78/126）
 
 LaunchAgent 启动后立即退出，状态码 78（EX_CONFIG）或 126 通常是 **macOS TCC（隐私权限）** 导致的。
 
 **根因**：macOS 的 LaunchAgent 进程没有完整的文件访问权限。如果项目位于 TCC 保护的目录下（`~/Documents/`、`~/Desktop/`、`~/Downloads/`、`~/Library/` 等），LaunchAgent 直接读写文件会返回 `Operation not permitted`。
 
 **解决方案**：
 1. 将项目移动到非 TCC 保护目录（推荐 `~/projects/`）：
    ```bash
    mkdir -p ~/projects
    mv /path/to/your-project ~/projects/
    ```
 2. 如需要在 Finder 或 Codex 中原路径访问，可创建 symlink：
    ```bash
    ln -s ~/projects/your-project /path/to/original/location
    ```
 3. 重新安装 LaunchAgent：
    ```bash
    cd ~/projects/your-project && ./autosync.sh install-agent
    ```
 4. 验证运行状态：
    ```bash
    launchctl print gui/$(id -u)/com.observability.autosync | grep -E "state|program"
    ```
    正常状态应显示 `state = running`。
 
 **注意**：plist 中的 `ProgramArguments` 必须使用 `/bin/bash` 显式调用脚本，否则也会触发 TCC 权限不足：
 ```xml
 <array>
     <string>/bin/bash</string>
     <string>${PROJECT_DIR}/autosync.sh</string>
     <string>launchd</string>
 </array>
 ```
 
### fswatch not installed
```bash
brew install fswatch
```

### Auto-sync not detecting changes
Check that `autosync.sh` excludes match the project structure. Adjust `WATCH_TARGETS` and `WATCH_FILES` for the specific project.

### GitHub Pages not deploying
1. Check GitHub Actions tab for workflow errors
2. Ensure Settings → Pages → Source is set to "GitHub Actions" (not a branch)
3. For Vite projects, verify `vite.config.js` has the correct `base` path (repo name)

## Notes

- The LaunchAgent plist references `/opt/homebrew/bin` in PATH for fswatch (Apple Silicon). Adjust for Intel Macs (`/usr/local/bin`).
- The post-commit hook suppresses errors with `2>/dev/null || true` so it never blocks a commit.
- `.autosync.log` and `*.bak.*` are git-ignored by default.
