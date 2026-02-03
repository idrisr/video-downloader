#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

files=( *.srt )
if ((${#files[@]} == 0)); then
  echo "No .srt files found" >&2
  exit 0
fi

cores="$(nproc)"
parallel="${PARALLEL:-$((cores * 2))}"

# shellcheck disable=SC2016
printf '%s\0' "${files[@]}" |
  xargs -0 -n 1 -P "$parallel" bash -c '
    file="$1"
    stem="${file%%.*}"
    if [ ! -e "${stem}.md" ]; then
      echo "transcribe: ${file}"
      cat "$file" | fabric -p youtube_summary > "${stem}.md"
      mdformat --wrap 80 "${stem}.md"
    fi
  ' bash
