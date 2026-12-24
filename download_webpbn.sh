#!/bin/bash
# Helper until https://github.com/ianprime0509/nonograms/issues/23 is implemented
set -euo pipefail
die() { echo "$@" >&2; exit 1; }
data_dir=${XDG_DATA_HOME:-$HOME/.local/share}/dev.ianjohnson.Nonograms
n=${1:?missing puzzle number to download}
filename=$(printf "webpbn%06d.xml" $n)
output_file=$data_dir/$filename
[[ -e "$output_file" ]] && die "$output_file already exists"
# Remove DOCTYPE line until zig-xml supports it
curl -f "https://webpbn.com/export.cgi/$filename" -d go=1 -d id="$n" -d fmt=xml -d xml_clue=on -d xml_soln=on | sed '/^<!DOCTYPE /d' >"$output_file"
echo "Downloaded puzzle $n to $output_file"
