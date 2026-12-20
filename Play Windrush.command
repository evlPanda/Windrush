#!/bin/zsh

project_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
godot="/Applications/Godot.app/Contents/MacOS/Godot"

if [[ ! -x "$godot" ]]; then
    print -u2 'Godot was not found in /Applications/Godot.app.'
    exit 1
fi

exec "$godot" --path "$project_dir"
