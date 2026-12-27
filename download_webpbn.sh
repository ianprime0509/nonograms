#!/bin/bash
# Helper until https://github.com/ianprime0509/nonograms/issues/23 is implemented
set -euo pipefail
die() { echo "$@" >&2; exit 1; }
data_dir=${XDG_DATA_HOME:-$HOME/.local/share}/dev.ianjohnson.Nonograms
n=${1:?missing puzzle number to download}
filename=$(printf "webpbn%06d.xml" $n)
output_file=$data_dir/$filename
[[ -e "$output_file" ]] && die "$output_file already exists"
# Remove DOCTYPE line until zig-xml supports it, and copy some puzzle metadata
# to the puzzleset for display.
curl -f "https://webpbn.com/export.cgi/$filename" -d go=1 -d id="$n" -d fmt=xml -d xml_clue=on \
  | xmlstarlet fo --dropdtd \
  | xmlstarlet ed \
    --insert /puzzleset/source -t elem -n title \
    --update /puzzleset/title -x 'string(/puzzleset/puzzle/title)' \
    --insert /puzzleset/source -t elem -n author \
    --update /puzzleset/author -x 'string(/puzzleset/puzzle/author)' \
    --insert /puzzleset/source -t elem -n authorid \
    --update /puzzleset/authorid -x 'string(/puzzleset/puzzle/authorid)' \
    --insert /puzzleset/source -t elem -n copyright \
    --update /puzzleset/copyright -x 'string(/puzzleset/puzzle/copyright)' \
  >"$output_file"
echo "Downloaded puzzle $n to $output_file"
