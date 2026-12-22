hs.autoLaunch(true)

obsidianMenu = require("obsidian_menu")
hs.hotkey.bind({ "alt" }, "space", obsidianMenu.toggle)

-- Reminder: after 3 days without the menu, show how to open it. Checked each hour, 09:00 to 18:00.
local THREE_DAYS = 259200
if not hs.settings.get("obsidianMenuLastSeen") then hs.settings.set("obsidianMenuLastSeen", os.time()) end

function nudge()
  local hour = tonumber(os.date("%H"))
  if hour < 9 or hour >= 18 or os.time() - hs.settings.get("obsidianMenuLastSeen") < THREE_DAYS then return false end
  hs.alert.show("Option+Space: new note, or find a note", 6)
  hs.settings.set("obsidianMenuLastSeen", os.time())
  return true
end
nudgeTimer = hs.timer.doEvery(3600, nudge)

-- Always visible in the menu bar. A click opens the menu.
menuBarItem = hs.menubar.new():setTitle("⌥␣ Notes"):setClickCallback(obsidianMenu.toggle)

-- Tool review: `tool-review` decides if a review is due. This only asks it, and opens the page.
local TOOL_REVIEW = os.getenv("HOME") .. "/.local/bin/tool-review"
local lastFailure

function toolReview(args, onDone)
  toolReviewTask = hs.task.new(TOOL_REVIEW, function(code, out, err)
    if code == 0 then return onDone((out:gsub("%s+$", ""))) end
    if args[1] == "--if-due" then -- the timer tries again each 10 minutes, so show one message a day
      if lastFailure == os.date("%F") then return end
      lastFailure = os.date("%F")
    end
    hs.alert.show("Tool review failed: " .. (err:match("([^\n]+)%s*$") or "no reason given"), 15)
  end, args)
  if not toolReviewTask or not toolReviewTask:start() then hs.alert.show("Tool review did not start", 15) end
end

function checkToolReview()
  toolReview({ "--if-due" }, function(out)
    if out == "RETIRED" then
      hs.alert.show("You did not answer two tool reviews, so they stopped. Run: tool-review on", 15)
    elseif out ~= "" then
      hs.execute("/usr/bin/open '" .. out .. "'")
    end
  end)
end
toolReviewTimer = hs.timer.doEvery(600, checkToolReview)
checkToolReview()

-- VoiceType (~/Projects/personal/voice-type) says "start dictation": press the macOS Dictation shortcut, Control twice.
hs.urlevent.bind("dictation-toggle", function()
  local ctrl = hs.keycodes.map.ctrl
  for _ = 1, 2 do
    hs.eventtap.event.newKeyEvent(ctrl, true):post(); hs.timer.usleep(30000)
    hs.eventtap.event.newKeyEvent(ctrl, false):post(); hs.timer.usleep(60000)
  end
end)

-- The links on the review page. The command refuses a name that it does not know.
hs.urlevent.bind("tool-review", function(_, params)
  local args = params.keep and { "keep", params.keep } or params.seen and { "seen" }
  if args then toolReview(args, function(out) hs.alert.show(out, 3) end) end
end)


