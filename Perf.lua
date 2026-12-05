-- Perf: what this addon (and its sibling) costs, measured by the game's own addon profiler (C_AddOnProfiler), the same
-- numbers the AddOns list shows. The share is computed the way WoW Forever does it in Blizzard_AddOnList/AddonList.lua
-- (AddonListMixin:GetAddonMetricPercent and FormatProfilerPercent): the addon's time over the time of the game itself
-- plus that addon.
--   /<cmd> perf        the numbers right now
--   /<cmd> perf 30     samples for 30 seconds (one sample a second) and prints the average and the worst second
local _, ns = ...

local ADDONS = { "VanillaPartyBuffs", "BuffBeacon" }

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
        print(prefix .. "CPU now / session average / peak, memory")
        for _, name in ipairs(ADDONS) do
            if Loaded(name) then
                print(("  %s: %s / %s / %s, %s"):format(name, FormatProfilerPercent(Share(name, M.RecentAverageTime)),
                    FormatProfilerPercent(Share(name, M.SessionAverageTime)), FormatProfilerPercent(Share(name, M.PeakTime)),
                    Memory(name)))
            end
        end
        print(("  all addons: %s now"):format(FormatProfilerPercent(OverallShare(M.RecentAverageTime))))
        return
    end
    if sampling then
        print(prefix .. "a measurement is already running")
        return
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
    print(prefix .. ("measuring for %d seconds..."):format(seconds))
    local done = 0
    sampling = C_Timer.NewTicker(1, function()
        done = done + 1
        for name, d in pairs(data) do
            local value = Share(name, M.RecentAverageTime)
            d.sum, d.n = d.sum + value, d.n + 1
            if value > d.max then d.max = value end
        end
        if done < seconds then return end
        sampling:Cancel()
        sampling = nil
        if UpdateAddOnMemoryUsage then UpdateAddOnMemoryUsage() end
        print(prefix .. ("%d seconds: average CPU / worst second, frames over 1 ms and 5 ms, memory"):format(seconds))
        for _, name in ipairs(ADDONS) do
            local d = data[name]
            if d and d.n > 0 then
                print(("  %s: %s / %s, %d and %d, %s"):format(name, FormatProfilerPercent(d.sum / d.n), FormatProfilerPercent(d.max),
                    P.GetAddOnMetric(name, M.CountTimeOver1Ms) - startOver1[name],
                    P.GetAddOnMetric(name, M.CountTimeOver5Ms) - startOver5[name], Memory(name)))
            end
        end
    end)
end
