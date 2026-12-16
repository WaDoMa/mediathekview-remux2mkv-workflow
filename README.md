# MediathekView to MKV – Download, Inspection & Remux Workflow

Workflow for listing, downloading, inspecting, and losslessly remuxing television broadcast recordings into standardized `.mkv` Matroska containers with embedded metadata tags, multiple audio tracks (German, English, Audio Description), and subtitles.

## Installation and Tools

### System Dependencies

```bash
sudo apt update
sudo apt install -y python3 mkvtoolnix mediainfo pipx
pipx ensurepath
```

### Install `mtv_dl` via `pipx`

```bash
pipx install mtv_dl
```

Verify the installation:

```bash
mtv_dl --help
```

### Optional Inspection Tool (`audio-offset-finder`)

```bash
pipx install audio-offset-finder
```

### Download MediathekView (Linux)

Downloadpage of [MediathekView](https://mediathekview.de/download/).

## Scripts and Naming Conventions

- **`mtv2mkv_remux.sh`**: Remuxes a single title into `.mkv` via `mkvmerge`, normalizes title matching and output filenames (`- Spielfilm, ...` suffixes stripped, `/` replaced with `-`, underscores normalized), and injects `TITLE` and `DESCRIPTION` tags from accompanying `.txt` metadata files (omitting `DATE_RELEASED` to avoid player parsing issues).
- **`mtv2mkv_remux_all.sh`**: Batch wrapper iterating over `.mp4` files in a source directory, deduplicating titles, skipping `(Englisch)` and `(Audiodeskription)` primary candidates, and invoking `mtv2mkv_remux.sh` per title.
- **`mtvdl2mkv_remux.sh`** and **`mtvdl2mkv_remux_all.sh`**: Single-title and batch variants tailored to `mtv_dl` target paths and `[hash]` naming conventions.

## Listing and Downloading with `mtv_dl`

List available entries filtered by title/topic and channel:

```bash
mtv_dl list --count 0 title="James Bond 007" channel="3Sat"
mtv_dl list topic="Westend Girl" channel="WDR"
```

Force a list refresh and show a single item:

```bash
mtv_dl --refresh-after 0 list --count 1
```

Download high-quality media (including available subtitles/CC files) into structured target directories:

```bash
mtv_dl download --high \
  --target "$HOME/Downloads/mtv_dl/James_Bond/{title} [{hash}]{ext}" \
  title="James Bond 007" \
  channel="ZDF"

mtv_dl download --high \
  --target "$HOME/Downloads/mtv_dl/Westend Girl/{topic} - {title} [{hash}]{ext}" \
  topic="Westend Girl" \
  channel="WDR"
```

### Status Notes

- **Not released yet:** `James Bond 007 - Keine Zeit zu Sterben`

## Pre-Mux Inspection

Check audio/video sync offset between language variants before remuxing:

```bash
audio-offset-finder \
  --find-offset-of "James Bond 007 - Casino Royale (Englisch) [95335997f38851bc7d635d8bac3e6037bb977896].mp4" \
  --within "James Bond 007 - Casino Royale [df9e987f077931aacbb767bee2a1decd9f33afb8].mp4" \
  --trim 600 \
  --show-plot
```

Inspect video frame counts across matching files:

```bash
mediainfo --Inform="Video;%FrameCount%\n" "~/Downloads/mtv_dl/James_Bond/James Bond 007 - Skyfall"*.mp4
```

## Remuxing Workflows

### Files saved by MediathekView

#### `mtv2mkv_remux.sh` (Single Title)

```bash
./mtv2mkv_remux.sh \
  "$HOME/Downloads/mtv_dl/James_Bond" \
  "$HOME/Downloads/mtv_dl/muxed" \
  "James Bond 007 - Skyfall"
```

#### `mtv2mkv_remux_all.sh` (Batch Processing)

```bash
./mtv2mkv_remux_all.sh \
  "$HOME/Downloads/mtv_dl/James_Bond" \
  "$HOME/Downloads/mtv_dl/muxed"
```

### Files saved by mtv_dl

#### `mtvdl2mkv_remux.sh` (Single Title, `mtv_dl` / Hash Naming)

```bash
./mtvdl2mkv_remux.sh \
  "$HOME/Downloads/mtv_dl/James_Bond" \
  "$HOME/Downloads/mtv_dl/muxed" \
  "James Bond 007 - Skyfall"
```

#### `mtvdl2mkv_remux_all.sh` (Batch Processing, `mtv_dl` / Hash Naming)

```bash
./mtvdl2mkv_remux_all.sh \
  "$HOME/Downloads/mtv_dl/James_Bond" \
  "$HOME/Downloads/mtv_dl/muxed"
```
