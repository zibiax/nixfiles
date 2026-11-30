#!/usr/bin/env bash
# Restarts the bar and wallpaper. Run by hyprland.lua at startup and on every
# config reload.

# One run at a time: a reload can fire this twice at once, and both runs then
# kill before either has started its bar, leaving two bars.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/relaunch.lock"
flock 9

# Every instance, not just one: `qs kill` stops a single instance, so a
# leftover second bar would never go away.
# Matched on the path: NixOS wraps it, so the process is named ".quickshell-wra".
pkill -f '/bin/quickshell( |$)'
while pgrep -f '/bin/quickshell( |$)' >/dev/null; do sleep 0.1; done
# Software rendering: needs no VRAM, so the bar and launcher keep working when
# a game has filled the GPU memory (they failed to create GL surfaces then)
# 9>&-: background processes must not inherit the lock, or it is never released.
QT_QUICK_BACKEND=software qs -d 9>&- # bar, launcher, power menu and clipboard (~/.config/quickshell)

pkill -f "^swaybg " # the process is named .swaybg-wrapped on NixOS
WALLPAPER=$(find ~/Pictures/Wallpapers/*/ -type f \( -name "*.jpg" -o -name "*.png" \) | shuf -n 1)
exec swaybg -m fill -i "$WALLPAPER" 9>&-
