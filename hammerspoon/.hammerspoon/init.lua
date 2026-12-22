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

-- Hands-free Dictation: VoiceType.app (dotfiles/voice-type) hears "wake up", "send message" and "go to sleep";
-- this starts and stops macOS Dictation in the front app. Dictation has typed the spoken command, so erase it first.
-- "Computer" holds Freefall's talk key (Ctrl+Space) until the next phrase ends, or 20 s.
local ERASE = { send = #" send message.", sleep = #" go to sleep." }
local freefallTimer
local function freefallKey(down)
  if freefallTimer then freefallTimer:stop(); freefallTimer = nil end
  hs.eventtap.event.newKeyEvent({ "ctrl" }, "space", down):post()
  if down then freefallTimer = hs.timer.doAfter(20, function() freefallKey(false) end) end
end

local function dictation(on)
  local app = hs.application.frontmostApplication()
  local ok = app and app:selectMenuItem(on and "^Start Dictation" or "^Stop Dictation", true)
  if not ok and on then hs.alert.show("This app has no Start Dictation menu item", 2) end
end

local function erase(n)
  for _ = 1, n do hs.eventtap.keyStroke({}, "delete", 0) end
end

hs.urlevent.bind("voice-type", function(_, params)
  if params.freefall then
    if params.freefall == "down" then hs.alert.show("Freefall: say the command", 1.5) end
    return freefallKey(params.freefall == "down")
  end
  if params.state == "on" then hs.alert.show("🎙 Dictation on", 1); return dictation(true) end
  if not params.send and params.state ~= "off" then return end
  dictation(false)
  hs.timer.doAfter(0.5, function() -- let Dictation finish typing
    erase(params.send and ERASE.send or ERASE.sleep)
    if params.send then hs.eventtap.keyStroke({}, "return") end
    if params.state == "off" then hs.alert.show("Dictation off", 1) else hs.timer.doAfter(0.3, function() dictation(true) end) end
  end)
end)

-- The links on the review page. The command refuses a name that it does not know.
hs.urlevent.bind("tool-review", function(_, params)
  local args = params.keep and { "keep", params.keep } or params.seen and { "seen" }
  if args then toolReview(args, function(out) hs.alert.show(out, 3) end) end
end)
