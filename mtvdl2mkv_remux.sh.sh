#!/usr/bin/env bash
set -euo pipefail

SRC_DIR="${1:-$HOME/Downloads/mtv_dl/James_Bond}"
OUT_DIR="${2:-$HOME/Downloads/mtv_dl/muxed}"
BASE_NAME="${3:-James Bond 007 - Skyfall}"

if [[ ! -d "$SRC_DIR" ]]; then
    printf 'Error: Source directory not found: %s\n' "$SRC_DIR" >&2
    exit 1
fi

if ! command -v mkvmerge >/dev/null 2>&1; then
    printf 'Error: mkvmerge is not available in PATH.\n' >&2
    exit 1
fi

mkdir -p "$OUT_DIR"

de_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${BASE_NAME} [*.mp4" ! -name "*(*" -print -quit)"

en_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${BASE_NAME} (Englisch) [*.mp4" -print -quit)"

ad_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${BASE_NAME} (Audiodeskription) [*.mp4" -print -quit)"

nfo_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${BASE_NAME} [*.nfo" ! -name "*(*" -print -quit)"

if [[ -z "$nfo_file" ]]; then
    nfo_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
        -name "${BASE_NAME}*.nfo" -print -quit)"
fi

srt_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${BASE_NAME}*.srt" -print -quit || true)"

if [[ -z "$de_file" || ! -f "$de_file" ]]; then
    printf 'Error: Required German video not found for: %s\n' "$BASE_NAME" >&2
    exit 1
fi

if [[ -z "$en_file" ]]; then
    printf 'Warning: English video not found for: %s\n' "$BASE_NAME" >&2
fi

if [[ -z "$ad_file" ]]; then
    printf 'Warning: Audio-description video not found for: %s\n' "$BASE_NAME" >&2
fi

out_file="${OUT_DIR}/${BASE_NAME}.mkv"
xml_tags_file="$(mktemp /tmp/mkv_tags_XXXXXX.xml)"
trap 'rm -f "$xml_tags_file"' EXIT

title_val="$BASE_NAME"
plot_val=""
year_val=""
have_tags=false

if [[ -n "$nfo_file" && -f "$nfo_file" ]]; then
    if metadata="$(python3 - "$nfo_file" <<'PYEOF'
import sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()

def clean_text(tag_name):
    value = root.findtext(tag_name) or ""
    return " ".join(value.split())

print(clean_text("title"))
print(clean_text("plot"))
print(clean_text("year"))
PYEOF
    )"; then
        mapfile -t metadata_values <<< "$metadata"
        title_val="${metadata_values[0]:-$BASE_NAME}"
        plot_val="${metadata_values[1]:-}"
        year_val="${metadata_values[2]:-}"
        have_tags=true
    else
        printf 'Warning: Could not read NFO metadata; continuing without tags: %s\n' \
            "$nfo_file" >&2
    fi
else
    printf 'Warning: NFO file not found for: %s; continuing without tags.\n' \
        "$BASE_NAME" >&2
fi

xml_escape() {
    local text="$1"
    text="${text//&/&amp;}"
    text="${text//</&lt;}"
    text="${text//>/&gt;}"
    printf '%s' "$text"
}

if [[ "$have_tags" == true ]]; then
    {
        printf '<?xml version="1.0" encoding="UTF-8"?>\n'
        printf '<Tags>\n'
        printf '  <Tag>\n'
        printf '    <Targets/>\n'

        if [[ -n "$title_val" ]]; then
            printf '    <Simple><Name>TITLE</Name><String>%s</String></Simple>\n' \
                "$(xml_escape "$title_val")"
        fi

        if [[ -n "$plot_val" ]]; then
            printf '    <Simple><Name>DESCRIPTION</Name><String>%s</String></Simple>\n' \
                "$(xml_escape "$plot_val")"
        fi

        if [[ -n "$year_val" ]]; then
            printf '    <Simple><Name>DATE_RELEASED</Name><String>%s</String></Simple>\n' \
                "$(xml_escape "$year_val")"
        fi

        printf '  </Tag>\n'
        printf '</Tags>\n'
    } > "$xml_tags_file"
fi

cmd=(
    mkvmerge
    -o "$out_file"
    --title "$title_val"
)

if [[ "$have_tags" == true ]]; then
    cmd+=(--global-tags "$xml_tags_file")
fi

cmd+=(
    --language "0:deu" --track-name "0:Deutsch" --default-track-flag "0:yes"
    --language "1:deu" --track-name "1:Deutsch" --default-track-flag "1:yes"
    "$de_file"
)

if [[ -n "$en_file" && -f "$en_file" ]]; then
    cmd+=(
        -D --language "1:eng" --track-name "1:English" --default-track-flag "1:no"
        "$en_file"
    )
fi

if [[ -n "$ad_file" && -f "$ad_file" ]]; then
    cmd+=(
        -D --language "1:deu" --track-name "1:Audiodeskription" --default-track-flag "1:no"
        "$ad_file"
    )
fi

if [[ -n "$srt_file" && -f "$srt_file" ]]; then
    cmd+=(
        --language "0:deu"
        --track-name "0:Deutsch"
        --default-track-flag "0:no"
        "$srt_file"
    )
fi

"${cmd[@]}"

