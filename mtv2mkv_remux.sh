#!/usr/bin/env bash
set -euo pipefail

SRC_DIR="${1:-$HOME/Downloads/mtv_dl/James_Bond}"
OUT_DIR="${2:-$HOME/Downloads/mtv_dl/muxed}"
BASE_NAME="${3:-James Bond 007 - Der Mann mit dem goldenen Colt}"

if [[ ! -d "$SRC_DIR" ]]; then
    printf 'Error: Source directory not found: %s\n' "$SRC_DIR" >&2
    exit 1
fi

if ! command -v mkvmerge >/dev/null 2>&1; then
    printf 'Error: mkvmerge is not available in PATH.\n' >&2
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    printf 'Error: python3 is not available in PATH.\n' >&2
    exit 1
fi

mkdir -p "$OUT_DIR"

normalize_title() {
    python3 - "$1" <<'PYEOF'
import re
import sys

text = sys.argv[1].lower()
text = re.sub(r"[^a-z0-9äöüß]+", " ", text)
print(" ".join(text.split()))
PYEOF
}

norm_target="$(normalize_title "$BASE_NAME")"
core_name="${BASE_NAME%% - Spielfilm*}"
norm_core="$(normalize_title "$core_name")"

# Passende Haupt-MP4 suchen (ohne (Englisch) oder (Audiodeskription))
mapfile -t candidate_mp4s < <(
    find "$SRC_DIR" -maxdepth 1 -type f -name "*.mp4" \
        ! -name "*_(Englisch)-*" \
        ! -name "*_(Audiodeskription)-*" | sort
)

de_file=""
for f in "${candidate_mp4s[@]}"; do
    base_no_ext="${f%.mp4}"
    prefix_no_id="${base_no_ext%-*}"
    norm_prefix="$(normalize_title "$prefix_no_id")"
    if [[ "$norm_prefix" == *"$norm_target"* || ( -n "$norm_core" && "$norm_prefix" == *"$norm_core"* ) ]]; then
        de_file="$f"
        break
    fi
done

if [[ -z "$de_file" || ! -f "$de_file" ]]; then
    printf 'Error: Required German video not found for: %s\n' "$BASE_NAME" >&2
    exit 1
fi

de_stem="${de_file%.mp4}"
de_prefix="${de_stem%-*}"

de_stem_name="${de_stem##*/}"
de_prefix_name="${de_prefix##*/}"

en_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${de_prefix_name}_(Englisch)-*.mp4" -print -quit || true)"

ad_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${de_prefix_name}_(Audiodeskription)-*.mp4" -print -quit || true)"

srt_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${de_stem_name}.srt" -print -quit || true)"

txt_file="$(find "$SRC_DIR" -maxdepth 1 -type f \
    -name "${de_stem_name}.txt" -print -quit || true)"

if [[ -z "$en_file" ]]; then
    printf 'Warning: English video not found for: %s\n' "$BASE_NAME" >&2
fi

if [[ -z "$ad_file" ]]; then
    printf 'Warning: Audio-description video not found for: %s\n' "$BASE_NAME" >&2
fi

if [[ -z "$srt_file" ]]; then
    printf 'Warning: SRT subtitle not found for: %s\n' "$BASE_NAME" >&2
fi

clean_base_name="${BASE_NAME%% - Spielfilm*}"
clean_base_name="${clean_base_name%%_-_Spielfilm*}"
clean_base_name="${clean_base_name//_-_/ - }"
clean_base_name="${clean_base_name//_/ }"
clean_base_name="$(printf '%s' "$clean_base_name" | sed -E 's/[[:space:]]+/ /g; s/^[[:space:]]+//; s/[[:space:]]+$//')"
safe_base_name="${clean_base_name//\//-}"
out_file="${OUT_DIR}/${safe_base_name}.mkv"
xml_tags_file="$(mktemp /tmp/mkv_tags_XXXXXX.xml)"
trap 'rm -f "$xml_tags_file"' EXIT

title_val="$clean_base_name"
plot_val=""
date_val=""
have_tags=false

if [[ -n "$txt_file" && -f "$txt_file" ]]; then
    if metadata="$(python3 - "$txt_file" <<'PYEOF'
import pathlib
import sys

lines = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace").splitlines()

title = ""
date_str = ""
plot_lines = []
seen_url_block = False

for line in lines:
    stripped = line.strip()
    if stripped.startswith("Titel:"):
        title = stripped.split(":", 1)[1].strip()
    elif stripped.startswith("Datum:"):
        date_str = stripped.split(":", 1)[1].strip()
    elif stripped in ("Website", "URL", "Subtitle-URL") or stripped.startswith("http://") or stripped.startswith("https://"):
        seen_url_block = True
    elif seen_url_block and stripped:
        plot_lines.append(stripped)

plot = " ".join(plot_lines)
print(title)
print(plot)
print(date_str)
PYEOF
    )"; then
        mapfile -t metadata_values <<< "$metadata"
        raw_title="${metadata_values[0]:-$clean_base_name}"
        title_val="${raw_title%% - Spielfilm*}"
        plot_val="${metadata_values[1]:-}"
        date_val="${metadata_values[2]:-}"
        have_tags=true
    else
        printf 'Warning: Could not read TXT metadata; continuing without tags: %s\n' \
            "$txt_file" >&2
    fi
else
    printf 'Warning: TXT file not found for: %s; continuing without tags.\n' \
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

        # if [[ -n "$date_val" ]]; then
        #     printf '    <Simple><Name>DATE_RELEASED</Name><String>%s</String></Simple>\n' \
        #         "$(xml_escape "$date_val")"
        # fi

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
