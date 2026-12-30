# Everything in one go. From the project folder: tools/caves/make.sh <godot> [work folder]
set -e
G=$1; T=${2:-/tmp/caves}; mkdir -p $T
"$G" --headless --path . -s res://tools/caves/heights.gd -- $T
python3 tools/caves/sculpt.py $T crystal city hive
"$G" --headless --path . -s res://tools/caves/pack.gd -- $T crystal city hive
