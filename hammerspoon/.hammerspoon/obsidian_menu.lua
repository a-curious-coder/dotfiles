-- One menu for Obsidian: create a note from a template, or find a file and open it.
local M = {}

local VAULT = "the-vault"
local ROOT = os.getenv("HOME") .. "/Desktop/" .. VAULT
local CLI = "/Applications/Obsidian.app/Contents/MacOS/obsidian"
local MAX_ROWS = 40

-- askTitle: the template needs a real title. Other notes get a timestamp, as Cmd+N does.
local NOTE_TYPES = {
  { text = "New quick note", template = "Fleeting Template" },
  { text = "New friend advice", template = "Friend Advice Template" },
  { text = "New idea", template = "Idea Template" },
  { text = "New meeting", template = "Meeting Template" },
  { text = "New todo", template = "Todo Template", folder = "Todos/", askTitle = true },
}
for _, noteType in ipairs(NOTE_TYPES) do
  noteType.subText = "Create a note"
end

-- One line for each use, so that `tool-review` can say if the menu earns its place.
local function record(action)
  local log = io.open(os.getenv("HOME") .. "/.local/state/tool-review/menu.jsonl", "a")
  if not log then return end
  log:write(hs.json.encode({ ts = os.time(), action = action }) .. "\n")
  log:close()
end

local files = {}

local function scan(dir, prefix, found)
  for name in hs.fs.dir(dir) do
    if name:sub(1, 1) ~= "." then
      local path = dir .. "/" .. name
      local attributes = hs.fs.attributes(path)
      if attributes and attributes.mode == "directory" then
        scan(path, prefix .. name .. "/", found)
      elseif attributes and (name:match("%.md$") or name:match("%.canvas$") or name:match("%.base$")) then
        table.insert(found, {
          text = (name:gsub("%.md$", "")),
          subText = prefix == "" and "Vault root" or prefix,
          file = prefix .. name,
          modified = attributes.modification,
        })
      end
    end
  end
  return found
end

local function matches(row, words)
  local haystack = (row.text .. " " .. row.subText):lower()
  for _, word in ipairs(words) do
    if not haystack:find(word, 1, true) then return false end
  end
  return true
end

-- Note types first, then files whose name starts with the query, then the newest files.
function M.rows(query)
  query = query:lower()
  local words = hs.fnutils.split(query, "%s+")
  words = hs.fnutils.ifilter(words, function(word) return word ~= "" end)
  local rows, starts, others = {}, {}, {}
  for _, noteType in ipairs(NOTE_TYPES) do
    if matches(noteType, words) then table.insert(rows, noteType) end
  end
  for _, file in ipairs(files) do
    if matches(file, words) then
      table.insert(file.text:lower():sub(1, #query) == query and starts or others, file)
    end
  end
  for _, group in ipairs({ starts, others }) do
    for _, file in ipairs(group) do
      if #rows >= MAX_ROWS then return rows end
      table.insert(rows, file)
    end
  end
  return rows
end

function M.refresh()
  files = scan(ROOT, "", {})
  table.sort(files, function(a, b) return a.modified > b.modified end)
  return #files
end

-- Obsidian can take some seconds to start, so try again until it reports the new note.
local function runCreate(args, triesLeft)
  M.task = hs.task.new(CLI, function(_, out, err)
    if out:find("Created", 1, true) then
      hs.application.launchOrFocusByBundleID("md.obsidian")
    elseif triesLeft > 0 then
      M.retry = hs.timer.doAfter(1, function() runCreate(args, triesLeft - 1) end)
    else
      hs.alert.show("Obsidian did not create the note: " .. (err ~= "" and err or out), 5)
    end
  end, args)
  M.task:start()
end

function M.create(noteType)
  local title = os.date("%Y-%m-%d %H%M")
  if noteType.askTitle then
    hs.focus()
    local button, typed = hs.dialog.textPrompt(noteType.text, "Title", "", "Create", "Cancel")
    title = typed:gsub('[/\\:*?"<>|#^%[%]]', " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if button ~= "Create" or title == "" then return end
  end
  if not hs.application.get("md.obsidian") then hs.application.launchOrFocusByBundleID("md.obsidian") end
  local path = (noteType.folder or "") .. title .. ".md"
  if hs.fs.attributes(ROOT .. "/" .. path) then return M.open(path) end
  runCreate({ "vault=" .. VAULT, "create", "path=" .. path, "template=" .. noteType.template, "open", "newtab" }, 10)
end

function M.open(file)
  local encoded = file:gsub("[^%w%-%._~]", function(char) return string.format("%%%02X", char:byte()) end)
  hs.urlevent.openURL("obsidian://open?vault=" .. VAULT .. "&file=" .. encoded)
end

M.chooser = hs.chooser.new(function(row)
  if not row then return end
  record(row.file and "Found a file" or row.text)
  if row.file then M.open(row.file) else M.create(row) end
end)
M.chooser:placeholderText("Find a note, or type 'new'")
M.chooser:queryChangedCallback(function(query) M.chooser:choices(M.rows(query)) end)

function M.toggle()
  if M.chooser:isVisible() then return M.chooser:hide() end
  hs.settings.set("obsidianMenuLastSeen", os.time()) -- init.lua reads this for the reminder
  record("open")
  M.refresh()
  M.chooser:query("")
  M.chooser:choices(M.rows(""))
  M.chooser:show()
end

return M
