-- MoveLog: a log of everything that moves in the rows of icons, to find out WHO moves an icon and WHEN, in combat or out
-- of it. Off by default and free while off.
--   /bb movelog          starts / stops the recording
--   /bb movelog chat     also prints every line to the chat as it happens (on / off)
--   /bb movelog show [n] prints the last n lines (30 by default)
--   /bb movelog stats    prints what happened in the last seconds, by cause
--   /bb movelog clear    empties the log
-- The lines are saved with the character's settings (diagnosticoMovimiento): after /reload they can be read from the saved
-- variables file with tools/read-movelog.js.
--
-- What it watches, every frame, for each icon of the rows: shown or hidden, visible or faded out, the anchor frame, the place,
-- the size. When one of those changes it writes a line, marked with [C] in combat, and with the cause: our own code tags the
-- writes it makes (Tag), so a change that nobody tagged is marked "other?" (another part of the game or another addon wrote
-- it). The rest of the addon counts what it does (Count) and notes the decisions that matter (Note); every second the
-- counters are written as one summary line.
local _, ns = ...
local issecret = issecretvalue or function() return false end

local Log = { active = false }
ns.MoveLog = Log

local MAX_LINES = 600
local lines = {}                       -- the text lines, the newest last
local seen = setmetatable({}, { __mode = "k" })   -- per icon: what was seen the last time
local tags = setmetatable({}, { __mode = "k" })   -- per icon: { who, when } of the last write made by this addon
local counters = {}                    -- what the addon did since the last summary: name -> times
local recent = {}                      -- the last summaries, for /bb movelog stats
local startTime, lastCheck, lastSecond = 0, 0, 0
local echo, wasFighting = false, false

local function Stamp()
    return ("%8.3f %s"):format(GetTime() - startTime, InCombatLockdown() and "[C]" or "[ ]")
end

local function Add(text)
    lines[#lines + 1] = text
    if #lines > MAX_LINES + 100 then
        for _ = 1, 100 do table.remove(lines, 1) end
    end
    if echo then print("|cff66ccffmove|r " .. text) end
end

-- a decision or an event worth a line
function Log.Note(text)
    if not Log.active then return end
    Add(Stamp() .. "  " .. text)
end

-- the addon did something (a draw, an event...): counted, and written in the summary of the second
function Log.Count(name)
    if not Log.active then return end
    counters[name] = (counters[name] or 0) + 1
end

-- the addon is about to write the position of this icon
function Log.Tag(icon, who)
    if not Log.active then return end
    tags[icon] = { who = who, time = GetTime() }
end

local function Round(value)
    if type(value) ~= "number" or issecret(value) then return value end
    return math.floor(value * 10 + 0.5) / 10
end

local function AnchorName(frame)
    if not frame then return "none" end
    if frame == UIParent then return "UIParent" end
    local ok, name = pcall(frame.GetName, frame)
    if ok and name then return name end
    return "row" .. tostring(frame.id or "")
end

local function Name(icon)
    return tostring(icon.clave or icon.identidad or icon.registro or icon:GetName() or "icon")
end

-- what is written about one icon when it changes
local function Describe(icon, now)
    local shown = icon:IsShown() and true or false
    local alpha = icon:GetAlpha()
    if issecret(alpha) then alpha = 1 end
    local visible = shown and alpha > 0.05
    local point, rel, relPoint, x, y
    if icon:GetNumPoints() >= 1 then point, rel, relPoint, x, y = icon:GetPoint(1) end
    if issecret(x) or issecret(y) then return end
    local info = { shown = shown, visible = visible, rel = AnchorName(rel), x = Round(x), y = Round(y), size = Round(icon:GetWidth()) }
    local before = seen[icon]
    seen[icon] = info
    if not before then
        if shown then
            Add(("%s  %s appears: rel=%s x=%s y=%s size=%s alpha=%.2f"):format(Stamp(), Name(icon), info.rel, tostring(info.x),
                tostring(info.y), tostring(info.size), alpha))
        end
        return
    end
    local changes = {}
    if before.shown ~= shown then changes[#changes + 1] = shown and "shown" or "hidden" end
    if before.visible ~= visible and before.shown == shown then changes[#changes + 1] = visible and "faded in" or "faded out" end
    if before.rel ~= info.rel then changes[#changes + 1] = "rel " .. before.rel .. "->" .. info.rel end
    local moved = type(info.x) == "number" and type(before.x) == "number"
        and (math.abs(info.x - before.x) > 0.5 or math.abs(info.y - before.y) > 0.5)
    if moved then changes[#changes + 1] = ("pos %s,%s->%s,%s"):format(before.x, before.y, info.x, info.y) end
    if info.size ~= before.size then changes[#changes + 1] = ("size %s->%s"):format(tostring(before.size), tostring(info.size)) end
    if #changes == 0 then return end
    local tag = tags[icon]
    local who = (tag and tag.time >= lastCheck) and tag.who or "other?"
    counters["changed:" .. who] = (counters["changed:" .. who] or 0) + 1
    -- a slide moves an icon on every frame for a quarter of a second: counted, its start is written by the code that starts it
    if who == "slide" and moved and #changes == 1 then
        counters["slide-frames"] = (counters["slide-frames"] or 0) + 1
        return
    end
    Add(("%s  %s %s  | by %s"):format(Stamp(), Name(icon), table.concat(changes, ", "), who))
end

local function Summary()
    local parts = {}
    for name, times in pairs(counters) do parts[#parts + 1] = name .. "=" .. times end
    if #parts > 0 then
        table.sort(parts)
        local text = table.concat(parts, " ")
        Add(Stamp() .. "  1s: " .. text)
        recent[#recent + 1] = text
        if #recent > 10 then table.remove(recent, 1) end
        wipe(counters)
    end
end

local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function()
    if not Log.active then return end
    local now = GetTime()
    local fighting = InCombatLockdown() and true or false
    if fighting ~= wasFighting then
        wasFighting = fighting
        Add(Stamp() .. "  ---- combat " .. (fighting and "started" or "ended"))
    end
    local icons = ns.Notice and ns.Notice.IconList and ns.Notice.IconList()
    if icons then
        for _, icon in ipairs(icons) do Describe(icon, now) end
    end
    lastCheck = now
    if now - lastSecond >= 1 then
        lastSecond = now
        Summary()
    end
end)
ns.Envolver(watcher, "OnUpdate", "movelog")

function Log.On()
    if Log.active then return end
    Log.active = true
    startTime, lastCheck, lastSecond = GetTime(), GetTime(), GetTime()
    wasFighting = InCombatLockdown() and true or false
    wipe(seen)
    wipe(counters)
    if ns.db then ns.db.diagnosticoMovimiento = lines end
    Add(Stamp() .. "  ---- recording started")
end

function Log.Off()
    if not Log.active then return end
    Summary()
    Add(Stamp() .. "  ---- recording stopped")
    Log.active = false
end

function Log.Clear()
    wipe(lines)
    wipe(recent)
end

-- toggles the echo to the chat and returns the new state
function Log.ToggleEcho()
    echo = not echo
    return echo
end

function Log.Show(count)
    local first = math.max(1, #lines - (count or 30) + 1)
    for k = first, #lines do print("|cff66ccffmove|r " .. lines[k]) end
    if #lines == 0 then print("|cff66ccffmove|r the log is empty") end
end

function Log.Stats()
    if #recent == 0 then print("|cff66ccffmove|r nothing yet") return end
    for _, text in ipairs(recent) do print("|cff66ccffmove|r " .. text) end
end
