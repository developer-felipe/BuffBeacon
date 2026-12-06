-- Perf: what this addon (and its sibling) costs, measured by the game's own addon profiler (C_AddOnProfiler), the same
-- numbers the AddOns list shows. The share is computed the way WoW Forever does it in Blizzard_AddOnList/AddonList.lua
-- (AddonListMixin:GetAddonMetricPercent and FormatProfilerPercent): the addon's time over the time of the game itself
-- plus that addon.
--   /<cmd> perf        the numbers right now
--   /<cmd> perf 30     samples for 30 seconds (one sample a second) and prints the average and the worst second
-- Every result is also kept in the saved variables (db.perfLog, the last 30), with the situation it was taken in, so it
-- can be read after a /reload or logout.
local addonName, ns = ...

-- both addons carry this file: each one signs up here, so one measurement takes the phases of both
VPB_PERF_ADDONS = VPB_PERF_ADDONS or {}
VPB_PERF_ADDONS[addonName] = ns

local ADDONS = { "VanillaPartyBuffs", "BuffBeacon" }
local MAX_LOG = 30

-- copied from Blizzard_AddOnList/AddonList.lua (local there)
local function FormatProfilerPercent(pct)
    if pct >= 1 then
        return string.format("%.0f%%", pct)
    elseif pct >= 0.1 then
        return string.format("%.1f%%", pct)
    elseif pct >= 0.01 then
        return string.format("%.2f%%", pct)
    else
        return "0%"
    end
end

local function Share(name, metric)
    local P = C_AddOnProfiler
    local appVal = P.GetApplicationMetric(metric)
    local overallVal = P.GetOverallMetric(metric)
    local addonVal = P.GetAddOnMetric(name, metric)
    local relativeTotal = appVal - overallVal + addonVal
    if relativeTotal <= 0 then return 0 end
    return addonVal / relativeTotal * 100
end

local function OverallShare(metric)
    local P = C_AddOnProfiler
    local appVal = P.GetApplicationMetric(metric)
    if appVal <= 0 then return 0 end
    return P.GetOverallMetric(metric) / appVal * 100
end

local function Loaded(name)
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
end

local function Memory(name)
    local kb = GetAddOnMemoryUsage and GetAddOnMemoryUsage(name) or 0
    if kb > 1024 then return ("%.1f MB"):format(kb / 1024) end
    return ("%.0f KB"):format(kb)
end

-- where the measurement was taken: group size, combat, resting, instance
local function Situation()
    local members = GetNumGroupMembers and GetNumGroupMembers() or 0
    local _, instanceType = IsInInstance()
    return ("group=%d combat=%s resting=%s instance=%s"):format(members, tostring(InCombatLockdown() and true or false),
        tostring(IsResting and IsResting() and true or false), tostring(instanceType or "none"))
end

-- prints the lines and keeps them in the saved variables
local function Report(prefix, title, lines, situation)
    print(prefix .. title)
    for _, line in ipairs(lines) do print(line) end
    local db = ns.db
    if type(db) ~= "table" then return end
    db.perfLog = type(db.perfLog) == "table" and db.perfLog or {}
    table.insert(db.perfLog, { when = date("%Y-%m-%d %H:%M:%S"), title = title, situation = situation, lines = lines })
    while #db.perfLog > MAX_LOG do table.remove(db.perfLog, 1) end
end

-- Breakdown by phase, only while a sampling runs: the time and the memory each piece of this addon takes.
-- ns.Medir(name, fn, ...) calls fn(...) and, while measuring, adds its time (debugprofilestop) and the memory it
-- allocated (collectgarbage("count") before and after: nothing else runs in between) to ns.perfFases[name].
-- (if the collector runs inside the call the memory comes out negative and is not counted: a small underestimate)
ns.perfFases = nil

function ns.Medir(nombre, fn, ...)
    local fases = ns.perfFases
    if not fases then return fn(...) end
    local t0, m0 = debugprofilestop(), collectgarbage("count")
    local a, b = fn(...)
    local ms, kb = debugprofilestop() - t0, collectgarbage("count") - m0
    local d = fases[nombre]
    if not d then
        d = { ms = 0, kb = 0, n = 0, max = 0 }
        fases[nombre] = d
    end
    d.ms, d.n = d.ms + ms, d.n + 1
    if ms > d.max then d.max = ms end
    if kb > 0 then d.kb = d.kb + kb end
    return a, b
end

-- counts something that happened (shown as calls per second, no time)
function ns.Contar(nombre)
    local fases = ns.perfFases
    if not fases then return end
    local d = fases[nombre]
    if not d then
        d = { ms = 0, kb = 0, n = 0, max = 0 }
        fases[nombre] = d
    end
    d.n = d.n + 1
end

-- measures a whole script of a frame (OnUpdate, or OnEvent split by event); call it after the script is set
function ns.Envolver(frame, script, nombre)
    local original = frame:GetScript(script)
    if not original then return end
    frame:SetScript(script, function(self, a1, ...)
        if not ns.perfFases then return original(self, a1, ...) end
        local clave = script == "OnEvent" and (nombre .. " " .. tostring(a1)) or nombre
        return ns.Medir(clave, original, self, a1, ...)
    end)
end

local function LineasFases(nombreAddon, fases, seconds)
    local lista = {}
    for nombre, d in pairs(fases) do lista[#lista + 1] = { nombre = nombre, d = d } end
    table.sort(lista, function(x, y) return x.d.ms > y.d.ms end)
    local lines = { ("  %s phases (time per second, worst call, calls per second, memory per second):"):format(nombreAddon) }
    for i = 1, math.min(30, #lista) do
        local d = lista[i].d
        lines[#lines + 1] = ("    %s: %.3f ms/s, worst %.2f ms, %.0f/s, %.1f KB/s"):format(lista[i].nombre, d.ms / seconds, d.max,
            d.n / seconds, d.kb / seconds)
    end
    return lines
end

local sampling = nil   -- the ticker of a sampling in progress

function ns.Perf(prefix, arg)
    local P = C_AddOnProfiler
    if not (P and P.GetAddOnMetric and Enum and Enum.AddOnProfilerMetric) then
        print(prefix .. "the game's addon profiler is not available")
        return
    end
    if P.IsEnabled and not P.IsEnabled() then
        print(prefix .. "the game's addon profiler is off")
        return
    end
    local M = Enum.AddOnProfilerMetric
    local seconds = tonumber(arg)
    if UpdateAddOnMemoryUsage then UpdateAddOnMemoryUsage() end
    if not seconds then
        local lines = {}
        for _, name in ipairs(ADDONS) do
            if Loaded(name) then
                lines[#lines + 1] = ("  %s: %s / %s / %s, %s"):format(name, FormatProfilerPercent(Share(name, M.RecentAverageTime)),
                    FormatProfilerPercent(Share(name, M.SessionAverageTime)), FormatProfilerPercent(Share(name, M.PeakTime)),
                    Memory(name))
            end
        end
        lines[#lines + 1] = ("  all addons: %s now"):format(FormatProfilerPercent(OverallShare(M.RecentAverageTime)))
        Report(prefix, "CPU now / session average / peak, memory", lines, Situation())
        return
    end
    if sampling then
        print(prefix .. "a measurement is already running")
        return
    end
    for _, otro in pairs(VPB_PERF_ADDONS) do
        if otro.perfFases then
            print(prefix .. "a measurement is already running")
            return
        end
    end
    seconds = math.max(5, math.min(600, math.floor(seconds)))
    local data, startOver1, startOver5 = {}, {}, {}
    for _, name in ipairs(ADDONS) do
        if Loaded(name) then
            data[name] = { sum = 0, max = 0, n = 0 }
            startOver1[name] = P.GetAddOnMetric(name, M.CountTimeOver1Ms)
            startOver5[name] = P.GetAddOnMetric(name, M.CountTimeOver5Ms)
        end
    end
    for _, otro in pairs(VPB_PERF_ADDONS) do otro.perfFases = {} end
    local situationStart = Situation()
    local combatSeconds, allSum = 0, 0
    print(prefix .. ("measuring for %d seconds..."):format(seconds))
    local done = 0
    sampling = C_Timer.NewTicker(1, function()
        done = done + 1
        if InCombatLockdown() then combatSeconds = combatSeconds + 1 end
        allSum = allSum + OverallShare(M.RecentAverageTime)
        for name, d in pairs(data) do
            local value = Share(name, M.RecentAverageTime)
            d.sum, d.n = d.sum + value, d.n + 1
            if value > d.max then d.max = value end
        end
        if done < seconds then return end
        sampling:Cancel()
        sampling = nil
        local fasesPorAddon = {}
        for nombre, otro in pairs(VPB_PERF_ADDONS) do
            fasesPorAddon[nombre] = otro.perfFases
            otro.perfFases = nil
        end
        if UpdateAddOnMemoryUsage then UpdateAddOnMemoryUsage() end
        local lines = {}
        for _, name in ipairs(ADDONS) do
            local d = data[name]
            if d and d.n > 0 then
                lines[#lines + 1] = ("  %s: %s / %s, %d and %d, %s"):format(name, FormatProfilerPercent(d.sum / d.n),
                    FormatProfilerPercent(d.max), P.GetAddOnMetric(name, M.CountTimeOver1Ms) - startOver1[name],
                    P.GetAddOnMetric(name, M.CountTimeOver5Ms) - startOver5[name], Memory(name))
            end
        end
        lines[#lines + 1] = ("  all addons: %s average"):format(FormatProfilerPercent(allSum / done))
        for _, name in ipairs(ADDONS) do
            if fasesPorAddon[name] then
                for _, line in ipairs(LineasFases(name, fasesPorAddon[name], done)) do lines[#lines + 1] = line end
            end
        end
        Report(prefix, ("%d seconds: average CPU / worst second, frames over 1 ms and 5 ms, memory"):format(seconds), lines,
            ("start: %s | end: %s | seconds in combat: %d"):format(situationStart, Situation(), combatSeconds))
    end)
end
