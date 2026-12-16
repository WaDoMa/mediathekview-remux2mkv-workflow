#!/usr/bin/env bash
set -uo pipefail

SRC_DIR="${1:?Usage: $0 SOURCE_DIRECTORY OUTPUT_DIRECTORY [MUX_SCRIPT]}"
OUT_DIR="${2:?Usage: $0 SOURCE_DIRECTORY OUTPUT_DIRECTORY [MUX_SCRIPT]}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MUX_SCRIPT="${3:-$SCRIPT_DIR/mtvdl2mkv_remux.sh}"

if [[ ! -d "$SRC_DIR" ]]; then
    printf 'Error: Source directory not found: %s\n' "$SRC_DIR" >&2
    exit 1
fi

if [[ ! -x "$MUX_SCRIPT" ]]; then
    printf 'Error: Mux script is not executable: %s\n' "$MUX_SCRIPT" >&2
    exit 1
fi

mkdir -p "$OUT_DIR"

declare -A seen=()
failure_count=0
title_count=0

while IFS= read -r -d '' file; do
    filename=${file##*/}
    base_name=""

    if [[ "$filename" =~ ^(.*)\ \((Englisch|Audiodeskription)\)\ \[[^]]+\]\.mp4$ ]]; then
        base_name=${BASH_REMATCH[1]}
    elif [[ "$filename" =~ ^(.*)\ \[[^]]+\]\.mp4$ && "$filename" != *"("* ]]; then
        base_name=${BASH_REMATCH[1]}
    else
        continue
    fi

    [[ -n "$base_name" ]] || continue
    [[ -n "${seen["$base_name"]+x}" ]] && continue
    seen["$base_name"]=1
    title_count=$((title_count + 1))

    printf 'Processing: %s\n' "$base_name"

    if ! "$MUX_SCRIPT" "$SRC_DIR" "$OUT_DIR" "$base_name"; then
        printf 'Error: Failed to mux: %s\n' "$base_name" >&2
        failure_count=$((failure_count + 1))
    fi
done < <(find "$SRC_DIR" -maxdepth 1 -type f -name '*.mp4' -print0 | sort -z)

if (( title_count == 0 )); then
    printf 'Error: No matching MP4 files found in: %s\n' "$SRC_DIR" >&2
    exit 1
fi

if (( failure_count > 0 )); then
    printf 'Finished with %d failed title(s).\n' "$failure_count" >&2
    exit 1
fi

printf 'Finished successfully. Processed %d title(s).\n' "$title_count"
