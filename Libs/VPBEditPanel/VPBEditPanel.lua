-- VPBEditPanel: the panel of check boxes shown in WoW's Edit Mode, shared by the addons that embed this file.
-- Every addon registers its own row; the panel is one frame with a row for each addon that is installed, or a frame of its
-- own when there is only one. Each addon carries a copy of this file; the copy with the highest MINOR is the one in use.
--
--   VPBEditPanel:Register(key, {
--       title   = "Addon name",              -- the label of the check box
--       tip     = "What the box does",       -- tooltip (optional)
--       order   = 1,                         -- rows go from the lowest number to the highest
--       get     = function() return true end,   -- is the box on
--       set     = function(on) end,             -- the player clicked it
--       apply   = function(show) end,           -- called about four times a second in Edit Mode: show = Edit Mode is on and the box too
--       onEnter = function() end,            -- Edit Mode started (optional)
--       onExit  = function() end,            -- Edit Mode ended (optional)
--   })
--   VPBEditPanel:Refresh(key)                -- redraws the box after the addon changed its value
local MINOR = 3
local previous = _G.VPBEditPanel
if previous and (previous.minor or 0) >= MINOR then return end

local lib = previous or {}
_G.VPBEditPanel = lib
lib.minor = MINOR
lib.entries = lib.entries or {}   -- key -> registered entry
lib.sorted = lib.sorted or {}     -- the entries in the order of the rows
lib.active = lib.active or false  -- Edit Mode is on

local ROW_HEIGHT, PAD = 32, 16

local function SortEntries()
    wipe(lib.sorted)
    for _, entry in pairs(lib.entries) do lib.sorted[#lib.sorted + 1] = entry end
    table.sort(lib.sorted, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.key < b.key
    end)
end

local function BuildRow(entry)
    local panel = lib.panel
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb.text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    cb.text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    cb.text:SetText(entry.title)
    cb:SetHitRectInsets(0, -cb.text:GetStringWidth() - 4, 0, 0)
    cb:SetScript("OnClick", function(self)
        entry.set(self:GetChecked() and true or false)
        entry.apply(lib.active and entry.get() and true or false)
    end)
    cb:SetScript("OnEnter", function(self)
        if not entry.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(entry.title, 1, 1, 1)
        GameTooltip:AddLine(entry.tip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", GameTooltip_Hide)
    entry.cb = cb
end

-- Other addons (Plumber) put a panel of their own in the very same place, beside the Edit Mode window. It has no name, so
-- it is found among the children of UIParent: a frame that keeps EditModeManagerFrame as its `owner`, the way Plumber's does.
-- When it is shown, this panel goes right under it instead of on top of it.
local vecino, ultimaBusqueda = nil, 0
local function BuscarVecino()
    if vecino then return vecino end
    local ahora = GetTime()
    if ahora - ultimaBusqueda < 1 then return nil end   -- (not found yet: looked for again once a second at most)
    ultimaBusqueda = ahora
    for _, hijo in ipairs({ UIParent:GetChildren() }) do
        if hijo ~= lib.panel then
            local correcto, dueno = pcall(function() return rawget(hijo, "owner") end)
            if correcto and dueno ~= nil and dueno == EditModeManagerFrame then
                vecino = hijo
                return vecino
            end
        end
    end
    return nil
end

-- where the panel goes: under the list of Edit Mode's own options, or beside the Edit Mode window; under the other
-- addon's panel when there is one shown in that same place
local function Place()
    local panel = lib.panel
    local otro = BuscarVecino()
    if otro and otro:IsShown() and otro:GetTop() then
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", otro, "BOTTOMLEFT", 0, -4)
        return EditModeManagerFrame and EditModeManagerFrame:IsShown() or false
    end
    if EditModeManagerExpandedFrame and EditModeManagerExpandedFrame:IsShown() then
        local anchor = EditModeExpandedWarningFrame
        if not anchor or not anchor:IsShown() then anchor = EditModeManagerExpandedFrame end
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
        return true
    end
    local owner = EditModeManagerFrame
    if owner and owner:IsShown() then
        local x, y = owner:GetRight(), owner:GetTop()
        if not x or not y then return false end
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x - 16, y - 104)
        return true
    end
    return false
end

function lib:Layout()
    local panel = self.panel
    if not panel then return end
    local y, widest = -PAD, 0
    for _, entry in ipairs(self.sorted) do
        if not entry.cb then BuildRow(entry) end
        entry.cb:ClearAllPoints()
        entry.cb:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
        entry.cb:Show()
        y = y - ROW_HEIGHT
        widest = math.max(widest, entry.cb.text:GetStringWidth())
    end
    panel:SetSize(math.ceil(widest + 80), PAD * 2 + #self.sorted * ROW_HEIGHT)
end

local function Tick()
    if not lib.active then return end
    lib:Layout()
    lib.panel:SetShown(Place())
    for _, entry in ipairs(lib.sorted) do
        entry.apply(lib.active and entry.get() and true or false)
    end
end

local function BuildPanel()
    if lib.panel then return end
    local panel = CreateFrame("Frame", "VPBEditPanelFrame", UIParent)
    panel:Hide()
    panel.owner = EditModeManagerFrame
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel((EditModeManagerFrame and EditModeManagerFrame:GetFrameLevel() or 1) + 2)
    local border = CreateFrame("Frame", nil, panel, "DialogBorderTranslucentTemplate")
    border:SetAllPoints(panel)
    panel:SetScript("OnUpdate", function(self, elapsed)
        self.waited = (self.waited or 0) + elapsed
        if self.waited < 0.25 then return end
        self.waited = 0
        Tick()
    end)
    lib.panel = panel
end

local function EnterEntry(entry)
    if entry.onEnter then entry.onEnter() end
    if entry.cb then entry.cb:SetChecked(entry.get()) end
end

-- Edit Mode opened in combat: the rows cannot be placed then (their click buttons are protected), so the panel waits and
-- joins as soon as the fight ends, if Edit Mode is still open. Before, it was left out until Edit Mode was opened again.
lib.eventos = lib.eventos or CreateFrame("Frame")
lib.eventos:RegisterEvent("PLAYER_REGEN_ENABLED")
lib.eventos:SetScript("OnEvent", function()
    if not lib.pendiente then return end
    lib.pendiente = false
    if EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive() then
        lib:Enter()
    end
end)

function lib:Enter()
    if self.active or not EditModeManagerFrame then return end
    if InCombatLockdown() then
        self.pendiente = true
        return
    end
    self.pendiente = false
    self.active = true
    BuildPanel()
    self:Layout()
    for _, entry in ipairs(self.sorted) do EnterEntry(entry) end
    self.panel:Show()
    Tick()
end

function lib:Exit()
    self.pendiente = false
    if not self.active then return end
    self.active = false
    if self.panel then self.panel:Hide() end
    for _, entry in ipairs(self.sorted) do
        if entry.onExit then entry.onExit() end
    end
end

function lib:Register(key, spec)
    local entry = self.entries[key] or { key = key }
    entry.title, entry.tip, entry.order = spec.title or key, spec.tip, spec.order or 100
    entry.get, entry.set, entry.apply = spec.get, spec.set, spec.apply
    entry.onEnter, entry.onExit = spec.onEnter, spec.onExit
    self.entries[key] = entry
    SortEntries()
    if not self.hooked and EventRegistry and EventRegistry.RegisterCallback then
        self.hooked = true
        EventRegistry:RegisterCallback("EditMode.Enter", function() lib:Enter() end, lib)
        EventRegistry:RegisterCallback("EditMode.Exit", function() lib:Exit() end, lib)
    end
    if self.active then
        -- Edit Mode is already on: this row joins the panel now
        if self.panel then self:Layout() end
        EnterEntry(entry)
    elseif EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive() then
        self:Enter()
    end
end

function lib:Refresh(key)
    local entry = self.entries[key]
    if entry and entry.cb and entry.get then entry.cb:SetChecked(entry.get()) end
end
