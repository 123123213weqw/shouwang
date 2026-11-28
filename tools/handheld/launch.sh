#!/bin/bash
# 在掌机上从应用菜单启动《守望》，全屏。每次启动都先关掉上一次没退干净的游戏。
# 部署脚本（tools/playtest/deploy_handheld.sh）会把它装到掌机的 ~/apps/shouwang/launch.sh，可执行文件在同一个目录里。
# 带一个数字参数（launch.sh 13）是直接从第几关打起，试玩新关卡用（main.gd 读 SW_START_LEVEL）：这种局不记成绩、不解锁角色。
# 应用菜单里的"守望 · 第四章（试玩）"就是这么启动的
START="${1:-}"
BIN="$HOME/apps/shouwang/shouwang.x86_64"
RUN="$HOME/apps/shouwang"
for p in $(pgrep -u "$(id -un)" -x shouwang.x86_64); do kill "$p" 2>/dev/null; done
sleep 1
cd "$HOME"
export XDG_RUNTIME_DIR="/run/user/$(id -u)" WAYLAND_DISPLAY=wayland-0 XDG_SESSION_TYPE=wayland DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"
[ -n "$START" ] && export SW_START_LEVEL="$START"
setsid nohup "$BIN" --fullscreen </dev/null >"$RUN/game.log" 2>&1 &
echo launched
