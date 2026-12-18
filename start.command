#!/bin/sh
set -eu
cd "$(dirname "$0")"

for engine in "${GODOT_BIN:-godot}" /Applications/Godot.app/Contents/MacOS/Godot \
    "$HOME/Applications/Godot.app/Contents/MacOS/Godot" ./.godot-local
do
    if command -v "$engine" >/dev/null 2>&1; then
        if [ -L "$engine" ]; then
            engine="$(realpath "$engine")"
        fi
        if [ ! -d .godot/imported ] || [ ! -f .godot/art-imported ] ||
            [ -n "$(find art -newer .godot/art-imported -print)" ]; then
            "$engine" --headless --path "$PWD" --import
            touch .godot/art-imported
        fi
        exec "$engine" --path "$PWD" "$@"
    fi
done

echo "未找到 Godot 4.5.1，请安装 Godot 或设置 GODOT_BIN 指向可执行文件。" >&2
exit 1
