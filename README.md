# Setup Guide — OBS Auto-Upload to Google Drive

This guide documents exactly how this project was built, in the order things were done, and why each decision was made.

---

## What this does

Automatically uploads OBS recordings to Google Drive the moment you stop recording. No manual steps. Runs in the background, logs everything, and sends a desktop notification with the result.

---

## Prerequisites

- Ubuntu (or any Debian-based distro)
- OBS Studio installed
- A Google account with Drive

---

## Step 1 — Install rclone

rclone is the tool that handles the actual file transfer to Google Drive.

```bash
sudo apt install rclone
```

---

## Step 2 — Set up Google Cloud OAuth credentials

rclone needs permission to access your Google Drive. The cleanest way to do this is through a personal OAuth 2.0 client, which requires a Google Cloud project.

1. Go to [console.cloud.google.com](https://console.cloud.google.com)
2. Create a new project (name it anything)
3. Go to **APIs & Services → Library** and enable the **Google Drive API**
4. Go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**
5. Set application type to **Desktop app**
6. Download the client ID and client secret — you'll need these in the next step

> **Note:** Google Cloud requires a billing account to create OAuth credentials, which involves a one-time $10 identity verification charge. This does not mean you are paying for anything — the OAuth client itself is free, and it stays alive after any trial period ends. You will not be charged automatically.

---

## Step 3 — Configure rclone

Run the interactive setup:

```bash
rclone config
```

Walk through the prompts:

- Choose `n` for new remote
- Name it `gdrive` (this name is referenced in the upload script)
- Select **Google Drive** as the storage type
- Enter your OAuth **client ID** and **client secret** from Step 2
- Choose the default Drive scope (full access)
- Leave root folder ID blank
- Leave service account file blank
- Say `y` to advanced config if prompted, otherwise `n`
- Say `y` to auto config — a browser window will open, log in and authorize
- Choose `1` for personal Drive (not Shared Drive)

Verify it works:

```bash
rclone lsd gdrive:
```

You should see your Drive folders listed.

---

## Step 4 — Create the upload script

This bash script is what rclone actually runs. The Lua script calls this when recording stops.

Place it at `~/bin/upload_lecture.sh`:

```bash
mkdir -p ~/bin
nano ~/bin/upload_lecture.sh
```

Paste:

```bash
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
```

Make it executable:

```bash
chmod +x ~/bin/upload_lecture.sh
```

### CONFIG block

Edit only the `CONFIG` block at the top to match your setup:

| Variable | What it does |
|---|---|
| `REMOTE_NAME` | The rclone remote name you chose in Step 3 |
| `REMOTE_FOLDER` | The folder on Google Drive to upload into |
| `LOG` | Where the log file is written |

---

## Step 5 — Create the OBS Lua script

The Lua script hooks into OBS's internal event system. It listens for the recording stopped event, reads the output file path directly from OBS, and calls the upload script in the background.

Save as `obs-auto-upload.lua` anywhere accessible (e.g. `~/bin/`):

```lua
local obs = obslua

-- CONFIG
local WATCH_DIR     = "/AI-Lessons/"
local UPLOAD_SCRIPT = os.getenv("HOME") .. "/bin/upload_lecture.sh"
-- END CONFIG

function script_description()
  return "Auto-upload recording to Google Drive after stopping"
end

function on_event(event)
  if event == obs.OBS_FRONTEND_EVENT_RECORDING_STOPPED then
    local output = obs.obs_frontend_get_recording_output()
    local settings = obs.obs_output_get_settings(output)
    local path = obs.obs_data_get_string(settings, "path")
    obs.obs_data_release(settings)
    obs.obs_output_release(output)

    if path and path ~= "" and path:find(WATCH_DIR, 1, true) then
      os.execute('bash "' .. UPLOAD_SCRIPT .. '" "' .. path .. '" &')
    end
  end
end

function script_load(settings)
  obs.obs_frontend_add_event_callback(on_event)
end
```

### CONFIG block

| Variable | What it does |
|---|---|
| `WATCH_DIR` | Only uploads recordings whose path contains this string. Prevents uploading unrelated recordings. |
| `UPLOAD_SCRIPT` | Path to the bash script from Step 4. Uses `$HOME` automatically. |

### Why `path:find(WATCH_DIR)` matters

OBS fires `RECORDING_STOPPED` for every recording, regardless of where it saves to. Without the directory filter, every recording you make — regardless of project — would get uploaded. The filter makes the script only activate when you're saving into the right folder.

### Memory management

```lua
obs.obs_data_release(settings)
obs.obs_output_release(output)
```

Lua doesn't have automatic garbage collection for OBS objects. These two lines manually free them after use to avoid memory leaks inside OBS.

### Background execution

```lua
os.execute('bash "' .. UPLOAD_SCRIPT .. '" "' .. path .. '" &')
```

The `&` at the end runs the upload in the background. Without it, OBS would freeze and wait for the upload to finish before continuing — which could be several minutes for a long recording.

---

## Step 6 — Load the script in OBS

1. Open OBS
2. Go to **Tools → Scripts**
3. Click **+** and select `obs-auto-upload.lua`
4. The script loads immediately — no restart needed

---

## Why not inotify?

An earlier version of this setup used `inotifywait` watching the recordings directory as a systemd user service. The problem: the `close_write` filesystem event fires when OBS **creates** the file at the start of recording, not when it finishes. This caused rclone to start uploading while recording was still in progress — a bad idea for 2–3 hour sessions.

The OBS Lua approach fires exactly once, exactly when the file is fully written and recording has stopped.

---

## Checking logs

View the full log:

```bash
cat ~/bin/upload.log
```

Watch it live during an upload:

```bash
tail -f ~/bin/upload.log
```

---

## Full flow

```
Stop recording in OBS
  → OBS fires RECORDING_STOPPED event
  → Lua checks path contains WATCH_DIR
  → Calls upload_lecture.sh in background
  → rclone copies file to gdrive:AI-Lessons
  → Desktop notification sent
  → Timestamp + result written to upload.log
```

---

## Repo structure

```
obs-auto-upload/
├── README.md
├── setup.md                  ← you are here
├── obs-auto-upload.lua       ← load via OBS → Tools → Scripts
└── upload_lecture.sh         ← place in ~/bin/, chmod +x
```
