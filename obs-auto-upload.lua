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
