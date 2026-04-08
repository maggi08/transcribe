#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
VENV="$PROJECT_DIR/.venv"

# Audio/video extensions to look for in folder mode
MEDIA_EXTENSIONS="mp3 mp4 m4a wav flac ogg opus aac wma webm mkv avi mov"

usage() {
  echo "Usage: transcribe.sh <audio-file-or-folder> [extra-flags...]"
  echo ""
  echo "  If a folder is given, all audio/video files inside it are transcribed."
  echo "  Supported extensions: $MEDIA_EXTENSIONS"
  exit 1
}

if [ $# -lt 1 ]; then
  usage
fi

INPUT="$1"
shift
EXTRA_FLAGS="$*"

# Resolve absolute path
if [ -d "$INPUT" ]; then
  INPUT="$(cd "$INPUT" && pwd)"
elif [ -f "$INPUT" ]; then
  INPUT="$(cd "$(dirname "$INPUT")" && pwd)/$(basename "$INPUT")"
else
  echo "Error: not found: $INPUT"
  exit 1
fi

# Bootstrap venv on first run
if [ ! -f "$VENV/bin/mlx_whisper" ]; then
  echo "First run — setting up venv and installing mlx-whisper..."
  python3 -m venv "$VENV"
  "$VENV/bin/pip" install --quiet mlx-whisper
fi

# Collect files to transcribe
FILES=()
if [ -d "$INPUT" ]; then
  for ext in $MEDIA_EXTENSIONS; do
    while IFS= read -r -d '' f; do
      FILES+=("$f")
    done < <(find "$INPUT" -iname "*.$ext" -print0 2>/dev/null)
  done
  # Sort for consistent order
  if [ ${#FILES[@]} -eq 0 ]; then
    echo "No audio/video files found in: $INPUT"
    exit 1
  fi
  IFS=$'\n' FILES=($(sort <<<"${FILES[*]}")); unset IFS
  echo "Found ${#FILES[@]} file(s) to transcribe in: $INPUT"
else
  FILES=("$INPUT")
fi

# Transcribe each file
for AUDIO_FILE in "${FILES[@]}"; do
  BASENAME="$(basename "$AUDIO_FILE")"
  OUTPUT_DIR="$(dirname "$AUDIO_FILE")"
  TXT_FILE="$OUTPUT_DIR/${BASENAME%.*}.txt"

  # Skip if already transcribed
  if [ -f "$TXT_FILE" ]; then
    echo "Skipping (already transcribed): $BASENAME"
    continue
  fi

  echo ""
  echo "Transcribing: $BASENAME"

  # shellcheck disable=SC2086
  "$VENV/bin/mlx_whisper" "$AUDIO_FILE" \
    --output-dir "$OUTPUT_DIR" \
    --output-format txt \
    --model mlx-community/whisper-large-v3-mlx \
    --condition-on-previous-text False \
    --compression-ratio-threshold 1.8 \
    --temperature 0 \
    --word-timestamps True \
    --hallucination-silence-threshold 2.0 \
    $EXTRA_FLAGS

  echo ""
  echo "=== Transcription: $BASENAME ==="
  cat "$TXT_FILE"
  echo ""
  echo "Output saved to: $TXT_FILE"
done

echo ""
echo "=== Done ==="
