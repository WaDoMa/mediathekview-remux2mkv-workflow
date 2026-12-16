#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: check_videos.sh [-r] [-c] <directory>

Check all video files for container and stream integrity using ffprobe.

Options:
  -r    Search subdirectories recursively
  -c    Remove defective entries from mtv_dl history when [hash] is present in filename
  -h    Show this help message
EOF
}

recursive=0
clean_history=0

while getopts ":rch" opt; do
    case "$opt" in
        r) recursive=1 ;;
        c) clean_history=1 ;;
        h) usage; exit 0 ;;
        \?) usage >&2; exit 1 ;;
    esac
done
shift "$((OPTIND - 1))"

if [[ $# -lt 1 ]]; then
    usage >&2
    exit 1
fi

target_dir="$1"
if [[ ! -d "$target_dir" ]]; then
    printf 'Error: Directory not found: %s\n' "$target_dir" >&2
    exit 1
fi

if ! command -v ffprobe >/dev/null 2>&1; then
    printf 'Error: ffprobe is not available in PATH.\n' >&2
    exit 1
fi

find_args=("$target_dir")
if [[ "$recursive" -eq 0 ]]; then
    find_args+=(-maxdepth 1)
fi
find_args+=(
    -type f
    \( -iname "*.mp4" -o -iname "*.mkv" -o -iname "*.webm" -o -iname "*.ts" -o -iname "*.m4v" \)
    -print0
)

total_count=0
ok_count=0
broken_count=0

while IFS= read -r -d '' file; do
    ((total_count += 1))
    probe_output=""
    if probe_output="$(ffprobe -v error -show_format -show_streams "$file" 2>&1)"; then
        ((ok_count += 1))
        printf '[OK]     %s\n' "$file"
    else
        ((broken_count += 1))
        printf '[BROKEN] %s\n' "$file"
        if [[ -n "$probe_output" ]]; then
            printf '         %s\n' "$probe_output" | head -n 5
        fi

        if [[ "$clean_history" -eq 1 ]]; then
            base_name="$(basename "$file")"
            if [[ "$base_name" =~ \[([0-9a-fA-F]+)\] ]]; then
                show_hash="${BASH_REMATCH[1]}"
                if command -v mtv_dl >/dev/null 2>&1; then
                    mtv_dl history --remove "$show_hash" || true
                    printf '         Removed history entry: %s\n' "$show_hash"
                fi
            fi
        fi
    fi
done < <(find "${find_args[@]}" | sort -z)

printf '\nSummary: %d checked | %d ok | %d broken\n' \
    "$total_count" "$ok_count" "$broken_count"

if [[ "$broken_count" -gt 0 ]]; then
    exit 2
fi
