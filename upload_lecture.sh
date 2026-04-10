#!/bin/bash

# CONFIG
REMOTE_NAME="gdrive"
REMOTE_FOLDER="AI-Lessons"
LOG="$HOME/bin/upload.log"
# END CONFIG

FILE="$1"
REMOTE="$REMOTE_NAME:$REMOTE_FOLDER"

if [ -z "$FILE" ]; then
  echo "No file passed" >> "$LOG"
  exit 1
fi

echo "[$(date)] Uploading: $FILE" >> "$LOG"

if rclone copy "$FILE" "$REMOTE" --progress 2>> "$LOG"; then
  echo "[$(date)] Done." >> "$LOG"
  DISPLAY=:0 notify-send "OBS Upload" "✅ $(basename "$FILE") uploaded to Drive" --icon=emblem-ok
else
  echo "[$(date)] FAILED." >> "$LOG"
  DISPLAY=:0 notify-send "OBS Upload" "❌ Upload failed! Check ~/bin/upload.log" --icon=dialog-error --urgency=critical
fi

