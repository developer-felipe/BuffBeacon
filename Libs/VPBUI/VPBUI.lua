-- VPBUI: the shared look for the addons (dark glass, red details). Embedded library: every
-- addon ships a copy and the newest MINOR wins, like LibStub.
--
-- Everything is drawn from tokens (theme, accent, density, corner radius, row layout,
-- toggle type, slider type, navigation, preview). Every widget registers itself, so
-- lib:SetStyle(key, value) restyles all of them live. Depth comes from generated textures
-- (soft shadows, glows, sheen, grain, vignette) and motion from a small tween driver.
--
-- Textures live in Art/ (white with alpha, tinted at run time); the host addon points the
-- library at them with lib:SetArtPath().
local MINOR = 3
local lib = _G.VPBUI
if lib and lib.minor and lib.minor >= MINOR then return end
lib = lib or {}
_G.VPBUI = lib
lib.minor = MINOR
lib.art = lib.art or "Interface\\AddOns\\VPBUIKit\\Art\\"
lib.styled = {}
lib.style = lib.style or {
    theme = "blizzard", accent = "blizzard", density = "comoda", radius = "suave",
    rows = "lista", ctl = "casilla", slider = "rombo", nav = "lateral", preview = "derecha",
}

-- the first addon that loads points the library at its Art folder; every copy is identical
function lib:SetArtPath(path)
    if not self.artSet then self.art, self.artSet = path, true end
end
local function art(name) return lib.art .. name .. ".png" end

---------------------------------------------------------------- tokens
local function hex(h, a)
    return { tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255, tonumber(h:sub(6, 7), 16) / 255, a or 1 }
end
local function rgba(r, g, b, a) return { r / 255, g / 255, b / 255, a } end

local MORPHEUS, SKURRI, ARIALN, FRIZ = "Fonts\\MORPHEUS.TTF", "Fonts\\SKURRI.TTF", "Fonts\\ARIALN.TTF", "Fonts\\FRIZQT__.TTF"

-- depth: 0..1, how much sheen / shade / grain / light the theme gets
lib.themes = {
    blizzard = { label = "A · Blizzard moderno", depth = 0.55, bevel = true,
        win = hex("#14100d", 0.98), head = hex("#1c1712"), side = hex("#110e0b", 0.96), foot = hex("#17130f"),
        surface = hex("#1e1913"), inset = hex("#0b0806"), border = hex("#3a2d1d"), line = hex("#86652f"),
        text = hex("#f1e7d3"), muted = hex("#ad9d7e"), faint = hex("#7a6f58"), title = hex("#ffd100"),
        fontTitle = FRIZ, fontBody = FRIZ },
    cristal = { label = "C · Cristal carmesí", depth = 1,
        win = rgba(14, 10, 15, 0.84), head = rgba(255, 255, 255, 0.05), side = rgba(0, 0, 0, 0.30), foot = rgba(255, 255, 255, 0.045),
        surface = rgba(255, 255, 255, 0.07), inset = rgba(0, 0, 0, 0.46), border = rgba(255, 255, 255, 0.13), line = rgba(255, 255, 255, 0.28),
        text = hex("#f4eef0"), muted = hex("#b7a9ae"), faint = hex("#8d7f85"), title = hex("#ffffff"),
        fontTitle = FRIZ, fontBody = FRIZ },
    obsidiana = { label = "A · Obsidiana", depth = 0.85,
        win = hex("#0f0b0c", 0.97), head = hex("#1a1211"), side = hex("#100c0c", 0.9), foot = hex("#150f0f"),
        surface = hex("#1b1514"), inset = hex("#0a0707"), border = hex("#2b1d17"), line = hex("#7a5a37"),
        text = hex("#e9dfd2"), muted = hex("#9a8c7d"), faint = hex("#6f6256"), title = hex("#f3e9da"),
        fontTitle = MORPHEUS, fontBody = FRIZ },
    forja = { label = "B · Forja", depth = 0.5,
        win = hex("#121214", 0.97), head = hex("#17171a"), side = hex("#141417", 0.9), foot = hex("#17171a"),
        surface = hex("#1a1a1e"), inset = hex("#0d0d0f"), border = hex("#2a2a30"), line = hex("#3a3a42"),
        text = hex("#e6e6ea"), muted = hex("#8a8a94"), faint = hex("#6a6a74"), title = hex("#ffffff"),
        fontTitle = ARIALN, fontBody = ARIALN },
    acero = { label = "D · Acero y sangre", upper = true, depth = 0.75,
        win = hex("#0f1113", 0.97), head = hex("#171b1f"), side = hex("#12151a", 0.9), foot = hex("#15191d"),
        surface = hex("#1b2025"), inset = hex("#0a0c0e"), border = hex("#2c3237"), line = hex("#5d6770"),
        text = hex("#dfe4e8"), muted = hex("#8b959e"), faint = hex("#66707a"), title = hex("#ffffff"),
        fontTitle = SKURRI, fontBody = ARIALN },
    grafito = { label = "E · Grafito mínimo", depth = 0.15,
        win = hex("#0b0b0c", 0.98), head = hex("#0f0f10"), side = hex("#0d0d0e"), foot = hex("#0f0f10"),
        surface = hex("#131315"), inset = hex("#09090a"), border = hex("#1f1f22"), line = hex("#2c2c30"),
        text = hex("#ececef"), muted = hex("#85858e"), faint = hex("#5f5f68"), title = hex("#ffffff"),
        fontTitle = ARIALN, fontBody = ARIALN },
}
lib.themeOrder = { "blizzard", "forja", "cristal", "obsidiana", "acero", "grafito" }

lib.accents = {
    blizzard = { label = "Rojo Blizzard", a = hex("#8f1515"), b = hex("#ffd100"), d = hex("#3d0808"),
        chk = hex("#ffd100"), btn = hex("#ffd100"), thumb = hex("#ffd100") },
    carmesi = { label = "Carmesí", a = hex("#c4262e"), b = hex("#ee5a60"), d = hex("#5c1014") },
    escarlata = { label = "Escarlata", a = hex("#e03a3e"), b = hex("#ff7276"), d = hex("#7a1619") },
    rubi = { label = "Rubí", a = hex("#a3121f"), b = hex("#e04856"), d = hex("#44070e") },
    coral = { label = "Coral", a = hex("#e5533d"), b = hex("#ff8c76"), d = hex("#7d2417") },
    magenta = { label = "Magenta", a = hex("#c2185b"), b = hex("#f2639c"), d = hex("#5c0b2d") },
}
lib.accentOrder = { "blizzard", "carmesi", "escarlata", "rubi", "coral", "magenta" }

local RADII = { recta = 0, suave = 4, redonda = 10 }

function lib:Tokens()
    local s = self.style
    local compact = s.density == "compacta"
    local th = self.themes[s.theme] or self.themes.blizzard
    return {
        s = s,
        th = th,
        ac = self.accents[s.accent] or self.accents.blizzard,
        depth = th.depth or 0.5,
        r = RADII[s.radius] or 4,
        rowH = compact and 32 or 44,
        fs = compact and 12 or 13,
        pad = compact and 20 or 28,
    }
end

local function colorOf(T, key)
    if key == "acc" then return T.ac.a end
    if key == "acc2" then return T.ac.b end
    if key == "accd" then return T.ac.d end
    return T.th[key]
end

-- every styled object registers a function fn(obj, T); lib:Restyle() calls them all
function lib:Reg(obj, fn)
    self.styled[#self.styled + 1] = { obj = obj, fn = fn }
    fn(obj, self.T or self:Tokens())
end

function lib:Restyle()
    local T = self:Tokens()
    self.T = T
    for _, e in ipairs(self.styled) do e.fn(e.obj, T) end
    if self.onRestyle then self.onRestyle(T) end
end

function lib:SetStyle(key, value)
    self.style[key] = value
    self:Restyle()
    if self.onStyleChanged then self.onStyleChanged(key, value) end
end

---------------------------------------------------------------- tweens (smooth motion)
-- lib:Tween(obj, "field", target, seconds): obj[field] glides to target and obj:VPBTween(field, value)
-- is called every frame, so the object decides what the number means (alpha, size, offset...).
local tweens = {}
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function()
    local now = GetTime()
    for obj, fields in pairs(tweens) do
        for key, tw in pairs(fields) do
            local p = math.min(1, (now - tw.t0) / tw.d)
            local e = 1 - (1 - p) ^ 3                       -- ease out
            local v = tw.from + (tw.to - tw.from) * e
            obj[key] = v
            obj:VPBTween(key, v)
            if p >= 1 then fields[key] = nil end
        end
        if next(fields) == nil then tweens[obj] = nil end
    end
    if next(tweens) == nil then driver:Hide() end
end)

function lib:Tween(obj, key, target, duration)
    local cur = obj[key]
    if cur == nil then cur = target end
    if math.abs(cur - target) < 0.0005 then
        obj[key] = target
        obj:VPBTween(key, target)
        return
    end
    local fields = tweens[obj]
    if not fields then fields = {} tweens[obj] = fields end
    fields[key] = { from = cur, to = target, t0 = GetTime(), d = duration or 0.15 }
    driver:Show()
end

-- set a value with no animation
function lib:Snap(obj, key, value)
    obj[key] = value
    if tweens[obj] then tweens[obj][key] = nil end
    obj:VPBTween(key, value)
end

---------------------------------------------------------------- small helpers
local function setFont(fs, path, size, flags)
    local ok, result = pcall(fs.SetFont, fs, path, size, flags or "")
    if not ok or result == false then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end
lib.SetFont = setFont

local function tint(tex, c, a) tex:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1) end
local function solid(tex, c) tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
local function lerp(a, b, t) return a + (b - a) * t end
local function mix(c1, c2, t) return { lerp(c1[1], c2[1], t), lerp(c1[2], c2[2], t), lerp(c1[3], c2[3], t), lerp(c1[4] or 1, c2[4] or 1, t) } end

local function slice(tex, m)
    if tex.SetTextureSliceMargins then
        tex:SetTextureSliceMargins(m, m, m, m)
        if tex.SetTextureSliceMode then tex:SetTextureSliceMode(0) end
    end
end
local function noSlice(tex)
    if tex.SetTextureSliceMargins then tex:SetTextureSliceMargins(0, 0, 0, 0) end
end
-- min colour = bottom (vertical) or left (horizontal)
local function gradient(tex, orientation, c1, c2)
    tex:SetColorTexture(1, 1, 1, 1)
    if tex.SetGradient and CreateColor then
        pcall(tex.SetGradient, tex, orientation,
            CreateColor(c1[1], c1[2], c1[3], c1[4] or 1), CreateColor(c2[1], c2[2], c2[3], c2[4] or 1))
    end
end
local function roundedKey(r)
    if r >= 8 then return 10 end
    if r > 0 then return 4 end
    return 0
end

---------------------------------------------------------------- text
-- kind: title, text, muted, faint, accent, section
function lib:Text(parent, kind, size, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs.kind, fs.baseSize = kind, size
    function fs:SetLabel(text)
        self.raw = text
        self:VPBApplyText(lib.T or lib:Tokens())
    end
    function fs:VPBApplyText(T)
        local t = self.raw or ""
        if T.th.upper and (self.kind == "title" or self.kind == "section") then t = t:upper() end
        self:SetText(t)
    end
    self:Reg(fs, function(self, T)
        local path = (self.kind == "title") and T.th.fontTitle or T.th.fontBody
        setFont(self, path, self.baseSize or T.fs, "")
        local c
        if self.kind == "accent" or self.kind == "section" then c = T.ac.b
        elseif self.kind == "title" then c = T.th.title
        else c = T.th[self.kind] or T.th.text end
        self:SetTextColor(c[1], c[2], c[3], 1)
        self:SetShadowColor(0, 0, 0, 0.9)
        self:SetShadowOffset(1, -1)
        self:VPBApplyText(T)
    end)
    return fs
end

---------------------------------------------------------------- icons
-- names: Check, Chevron (points down), Play, Pause, Close, Plus, Search, Filter, Diamond
function lib:Icon(parent, name, size, layer)
    local t = parent:CreateTexture(nil, layer or "OVERLAY")
    t:SetTexture(art("Icon" .. name))
    if size then t:SetSize(size, size) end
    return t
end

---------------------------------------------------------------- shadow and glow
-- soft shadow behind a frame (textures may reach outside the frame)
function lib:Shadow(frame, big, alpha, drop)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    local inset = big and 44 or 20
    local dy = drop or (big and 10 or 3)
    t:SetTexture(art(big and "Shadow" or "ShadowS"))
    slice(t, big and 52 or 26)
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", -inset, inset - dy)
    t:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", inset, -inset - dy)
    t:SetVertexColor(0, 0, 0, alpha or 0.6)
    return t
end

-- accent coloured glow around a frame; g:SetAmount(0..1) sets how strong it is
function lib:Glow(frame, big, key)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    local inset = big and 40 or 20
    t:SetTexture(art(big and "Glow" or "GlowS"))
    slice(t, big and 48 or 26)
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", -inset, inset)
    t:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", inset, -inset)
    t.amount, t.colorKey = 0, key or "acc"
    function t:SetAmount(a)
        self.amount = a
        local T = lib.T or lib:Tokens()
        local c = colorOf(T, self.colorKey)
        self:SetVertexColor(c[1], c[2], c[3], math.max(0, math.min(1, a)))
    end
    lib:Reg(t, function(self) self:SetAmount(self.amount) end)
    return t
end

---------------------------------------------------------------- surface (rounded glass panel)
-- fillKey / ringKey: a theme colour name, or acc / acc2 / accd; ringKey nil = no border.
-- flat = no sheen / shade. Decorate paints on an existing frame; Surface makes a new one.
function lib:Decorate(f, fillKey, ringKey, maxR, flat)
    f.fillKey, f.ringKey, f.maxR, f.flat = fillKey, ringKey, maxR, flat
    f.fill = f:CreateTexture(nil, "BACKGROUND", nil, -4)
    f.sheen = f:CreateTexture(nil, "BACKGROUND", nil, -3)
    f.shade = f:CreateTexture(nil, "BACKGROUND", nil, -3)
    f.ring = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    for _, t in ipairs({ f.fill, f.sheen, f.shade, f.ring }) do t:SetAllPoints() end
    f.edges = {}
    for i = 1, 4 do f.edges[i] = f:CreateTexture(nil, "BACKGROUND", nil, -2) end
    f.edges[1]:SetPoint("TOPLEFT"); f.edges[1]:SetPoint("TOPRIGHT"); f.edges[1]:SetHeight(1)
    f.edges[2]:SetPoint("BOTTOMLEFT"); f.edges[2]:SetPoint("BOTTOMRIGHT"); f.edges[2]:SetHeight(1)
    f.edges[3]:SetPoint("TOPLEFT"); f.edges[3]:SetPoint("BOTTOMLEFT"); f.edges[3]:SetWidth(1)
    f.edges[4]:SetPoint("TOPRIGHT"); f.edges[4]:SetPoint("BOTTOMRIGHT"); f.edges[4]:SetWidth(1)
    local function style(self, T)
        local radius = T.r
        if self.maxR then radius = math.min(radius, self.maxR) end
        local k = roundedKey(radius)
        local fillC = self.fillKey and colorOf(T, self.fillKey)
        local ringC = self.ringKey and colorOf(T, self.ringKey)
        if not fillC then self.fill:Hide() else
            self.fill:Show()
            if k == 0 then noSlice(self.fill) solid(self.fill, fillC)
            else
                self.fill:SetTexture(art("Fill" .. k))
                slice(self.fill, k)
                tint(self.fill, fillC)
            end
        end
        -- depth: a light gradient from the top and a dark one gathering at the bottom
        local depth = (self.flat or not fillC) and 0 or T.depth
        if depth <= 0.02 then
            self.sheen:Hide(); self.shade:Hide()
        else
            self.sheen:Show(); self.shade:Show()
            if k == 0 then
                noSlice(self.sheen); noSlice(self.shade)
                gradient(self.sheen, "VERTICAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.1 * depth })
                gradient(self.shade, "VERTICAL", { 0, 0, 0, 0.2 * depth }, { 0, 0, 0, 0 })
            else
                self.sheen:SetTexture(art("Sheen" .. k)); slice(self.sheen, k); self.sheen:SetVertexColor(1, 1, 1, depth)
                self.shade:SetTexture(art("Shade" .. k)); slice(self.shade, k); self.shade:SetVertexColor(0, 0, 0, depth)
            end
        end
        if not ringC then
            self.ring:Hide()
            for _, e in ipairs(self.edges) do e:Hide() end
        elseif k == 0 then
            self.ring:Hide()
            for _, e in ipairs(self.edges) do solid(e, ringC) e:Show() end
        else
            for _, e in ipairs(self.edges) do e:Hide() end
            self.ring:Show()
            self.ring:SetTexture(art("Ring" .. k))
            slice(self.ring, k)
            tint(self.ring, ringC)
        end
    end
    function f:SetKeys(fk, rk)
        self.fillKey, self.ringKey = fk, rk
        style(self, lib.T or lib:Tokens())
    end
    lib:Reg(f, style)
    return f
end

function lib:Surface(parent, fillKey, ringKey, maxR, flat)
    return lib:Decorate(CreateFrame("Frame", nil, parent), fillKey, ringKey, maxR, flat)
end

---------------------------------------------------------------- buttons
-- kind: normal, primary, icon, danger. SetIcon(name, size) puts an icon instead of text.
function lib:Button(parent, text, kind, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.kind = kind or "normal"
    b.shadow = lib:Shadow(b, false, 0.5)
    b.glow = lib:Glow(b, false)
    lib:Decorate(b, "surface", "line")
    b.bg = b
    b.over = b:CreateTexture(nil, "OVERLAY", nil, -1)
    b.over:SetAllPoints()
    b.over:SetColorTexture(1, 1, 1, 1)
    b.over:SetAlpha(0)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetPoint("CENTER", 0, 0)
    b.icon:Hide()
    b.text = lib:Text(b, "text")
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetLabel(text or "")
    b.hover = 0
    function b:VPBTween(key, v)
        if key == "hover" then
            self.glow:SetAmount((self.glowBase or 0) + v * 0.4)
            self.over:SetAlpha(v * 0.1)
        end
    end
    function b:SetLabel(t)
        self.text:SetLabel(t)
        self:SetWidth(math.max(self.minW or 0, self.text:GetStringWidth() + 34))
    end
    function b:SetIcon(name, size)
        self.icon:SetTexture(art("Icon" .. name))
        self.icon:SetSize(size or 14, size or 14)
        self.icon:Show()
        self.text:Hide()
        self.iconName = name
    end
    b:SetScript("OnEnter", function(self) lib:Tween(self, "hover", 1, 0.12) end)
    b:SetScript("OnLeave", function(self) lib:Tween(self, "hover", 0, 0.2) end)
    b:SetScript("OnMouseDown", function(self)
        self.text:SetPoint("CENTER", 0, -1)
        self.icon:SetPoint("CENTER", 0, -1)
    end)
    b:SetScript("OnMouseUp", function(self)
        self.text:SetPoint("CENTER", 0, 0)
        self.icon:SetPoint("CENTER", 0, 0)
    end)
    if onClick then b:SetScript("OnClick", onClick) end
    lib:Reg(b, function(self, T)
        local k = self.kind
        local btnC = T.ac.btn or { 1, 1, 1, 1 }
        if k == "primary" then
            self.bg:SetKeys("acc", "acc2")
            self.text:SetTextColor(btnC[1], btnC[2], btnC[3], 1)
            self.icon:SetVertexColor(btnC[1], btnC[2], btnC[3], 1)
            self.glowBase = 0.3
        elseif k == "danger" then
            self.bg:SetKeys("acc", "acc2")
            self.text:SetTextColor(btnC[1], btnC[2], btnC[3], 1)
            self.icon:SetVertexColor(btnC[1], btnC[2], btnC[3], 1)
            self.glowBase = 0
        else
            self.bg:SetKeys("surface", "line")
            self.glowBase = 0
            if k == "icon" then
                self.text:SetTextColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 1)
                self.icon:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 1)
            else
                self.icon:SetVertexColor(T.th.text[1], T.th.text[2], T.th.text[3], 1)
            end
        end
        self:VPBTween("hover", self.hover or 0)
    end)
    -- the primary button breathes
    if b.kind == "primary" then
        local ag = b.glow:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.45)
        a:SetDuration(1.6)
        ag:Play()
    end
    return b
end

---------------------------------------------------------------- toggle (checkbox or switch)
function lib:Toggle(parent, get, set)
    local t = CreateFrame("Button", nil, parent)
    t.glow = lib:Glow(t, false)
    t.box = lib:Decorate(t, "inset", "line", 4)
    t.check = lib:Icon(t, "Check", 14)
    t.check:SetPoint("CENTER", 0, 0)
    t.knob = t:CreateTexture(nil, "OVERLAY")
    t.knob:SetTexture(art("Circle"))
    t.pos = 0
    function t:VPBTween(key, v)
        if key ~= "pos" then return end
        local T = lib.T or lib:Tokens()
        if T.s.ctl == "interruptor" then
            self.knob:ClearAllPoints()
            self.knob:SetPoint("LEFT", self, "LEFT", 3 + v * 17, 0)
            local c = mix(T.th.muted, { 1, 1, 1, 1 }, v)
            self.knob:SetVertexColor(c[1], c[2], c[3], 1)
        else
            self.check:SetSize(math.max(1, 14 * v), math.max(1, 14 * v))
            self.check:SetAlpha(v)
        end
        self.glow:SetAmount(v * 0.45)
    end
    function t:Refresh(animate)
        local T = lib.T or lib:Tokens()
        local on = get() and true or false
        local switch = T.s.ctl == "interruptor"
        self:SetSize(switch and 38 or 20, switch and 20 or 20)
        self.knob:SetShown(switch)
        self.check:SetShown(not switch)
        self.knob:SetSize(14, 14)
        if on then self.box:SetKeys("acc", "acc2") else self.box:SetKeys("inset", "line") end
        local chk = T.ac.chk or { 1, 1, 1, 1 }
        self.check:SetVertexColor(chk[1], chk[2], chk[3], 1)
        if animate then lib:Tween(self, "pos", on and 1 or 0, 0.16)
        else lib:Snap(self, "pos", on and 1 or 0) end
    end
    t:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh(true)
    end)
    lib:Reg(t, function(self) self:Refresh(false) end)
    return t
end

---------------------------------------------------------------- dropdown
local popup, catcher
local function EnsurePopup()
    if popup then return end
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetAllPoints(UIParent)
    catcher:Hide()
    popup = lib:Surface(UIParent, "win", "line")
    popup.shadow = lib:Shadow(popup, false, 0.75, 6)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(catcher:GetFrameLevel() + 10)
    popup:EnableMouse(true)
    popup.rows = {}
    popup.open = 0
    function popup:VPBTween(key, v) self:SetAlpha(v) end
    popup:Hide()
    local function close()
        popup:Hide()
        catcher:Hide()
        if popup.owner then popup.owner:SetOpen(false) end
    end
    catcher:SetScript("OnClick", close)
    popup.Close = close
end

function lib:OpenMenu(anchor, options, current, onSelect, width)
    EnsurePopup()
    popup.owner = anchor.SetOpen and anchor or nil
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    popup:SetWidth(width or anchor:GetWidth())
    popup:SetHeight(#options * 28 + 10)
    for i, opt in ipairs(options) do
        local row = popup.rows[i]
        if not row then
            row = CreateFrame("Button", nil, popup)
            row:SetHeight(28)
            row.wash = row:CreateTexture(nil, "BACKGROUND")
            row.wash:SetAllPoints()
            row.wash:SetTexture(art("FadeRight"))
            row.wash:SetAlpha(0)
            row.mark = row:CreateTexture(nil, "OVERLAY")
            row.mark:SetSize(3, 14)
            row.mark:SetPoint("LEFT", 0, 0)
            row.check = lib:Icon(row, "Check", 12)
            row.check:SetPoint("RIGHT", -8, 0)
            row.text = lib:Text(row, "text")
            row.text:SetPoint("LEFT", 12, 0)
            row.hov = 0
            function row:VPBTween(key, v) self.wash:SetAlpha(v * 0.55) end
            lib:Reg(row, function(self, T)
                solid(self.mark, T.ac.a)
                tint(self.wash, T.ac.a)
                self.check:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 1)
            end)
            row:SetScript("OnEnter", function(self) lib:Tween(self, "hov", 1, 0.1) end)
            row:SetScript("OnLeave", function(self) lib:Tween(self, "hov", 0, 0.15) end)
            row:SetScript("OnClick", function(self)
                popup.Close()
                if self.onSelect then self.onSelect(self.value) end
            end)
            popup.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", popup, "TOPLEFT", 5, -5 - (i - 1) * 28)
        row:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -5, -5 - (i - 1) * 28)
        row.value, row.onSelect = opt.value, onSelect
        row.text:SetLabel(opt.label)
        local selected = opt.value == current
        row.mark:SetShown(selected)
        row.check:SetShown(selected)
        row:Show()
    end
    for i = #options + 1, #popup.rows do popup.rows[i]:Hide() end
    catcher:Show()
    popup:Show()
    popup:SetAlpha(0)
    popup.open = 0
    lib:Tween(popup, "open", 1, 0.14)
end

-- getOptions() -> { {value=, label=} ... }; get() -> current value; set(value)
function lib:Dropdown(parent, width, getOptions, get, set)
    local d = CreateFrame("Button", nil, parent)
    d:SetSize(width, 32)
    d.glow = lib:Glow(d, false)
    lib:Decorate(d, "inset", "line")
    d.bg = d
    d.text = lib:Text(d, "text")
    d.text:SetPoint("LEFT", 30, 0)   -- centred between equal margins; the arrow sits in the right one
    d.text:SetPoint("RIGHT", -30, 0)
    d.text:SetJustifyH("CENTER")
    d.arrow = lib:Icon(d, "Chevron", 12)
    d.arrow:SetPoint("RIGHT", -10, -1)
    d.minWidth = width
    -- invisible text used to measure the options, so the button always fits the longest one
    d.measure = lib:Text(d, "text")
    d.measure:SetAlpha(0)
    d.hover = 0
    function d:VPBTween(key, v)
        if key == "hover" then self.glow:SetAmount(v * 0.28) end
    end
    function d:SetOpen(o)
        self.isOpen = o
        self.arrow:SetRotation(o and math.rad(180) or 0)
    end
    function d:Fit()
        local widest = 0
        for _, o in ipairs(getOptions()) do
            self.measure:SetLabel(tostring(o.label or ""))
            widest = math.max(widest, self.measure:GetStringWidth() or 0)
        end
        local wanted = math.max(self.minWidth or 0, math.ceil(widest) + 66)   -- 30 + 30 margins and some air
        if math.abs(self:GetWidth() - wanted) > 0.5 then self:SetWidth(wanted) end
    end
    function d:Refresh()
        self:Fit()
        local cur = get()
        for _, o in ipairs(getOptions()) do
            if o.value == cur then self.text:SetLabel(o.label) return end
        end
        self.text:SetLabel(tostring(cur))
    end
    d:SetScript("OnEnter", function(self) lib:Tween(self, "hover", 1, 0.12) end)
    d:SetScript("OnLeave", function(self) lib:Tween(self, "hover", 0, 0.2) end)
    d:SetScript("OnClick", function(self)
        self:SetOpen(true)
        lib:OpenMenu(self, getOptions(), get(), function(v)
            set(v)
            self:Refresh()
        end, self:GetWidth())
    end)
    lib:Reg(d, function(self, T)
        self.arrow:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 1)
        self:VPBTween("hover", self.hover or 0)
        self:Refresh()
    end)
    return d
end

---------------------------------------------------------------- slider
-- Four looks (rombo, circulo, flechas, segmentos), chosen by the slider token
function lib:Slider(parent, min, max, step, fmt, onChange)
    local s = CreateFrame("Frame", nil, parent)
    s:SetHeight(26)
    s.min, s.max, s.step, s.fmt, s.onChange = min, max, step, fmt or tostring, onChange
    s.value = min
    s.minus = lib:Button(s, "", "icon", function() s:SetValue(s.value - s.step, true) end)
    s.minus:SetSize(24, 24)
    s.minus:SetIcon("Chevron", 10)
    s.minus.icon:SetRotation(math.rad(-90))
    s.plus = lib:Button(s, "", "icon", function() s:SetValue(s.value + s.step, true) end)
    s.plus:SetSize(24, 24)
    s.plus:SetIcon("Chevron", 10)
    s.plus.icon:SetRotation(math.rad(90))
    s.label = lib:Text(s, "accent")
    s.label:SetJustifyH("CENTER")   -- every value sits centred in the same column, on one line
    s.label:SetWordWrap(false)
    s.label:SetWidth(64)
    s.label:SetPoint("RIGHT", 0, 0)
    s.track = CreateFrame("Frame", nil, s)
    s.track:SetHeight(20)
    s.track:EnableMouse(true)
    s.bg = s.track:CreateTexture(nil, "BACKGROUND")
    s.fill = s.track:CreateTexture(nil, "ARTWORK")
    s.thumbGlow = s.track:CreateTexture(nil, "OVERLAY", nil, 1)
    s.thumbGlow:SetTexture(art("CircleSoft"))
    s.thumb = s.track:CreateTexture(nil, "OVERLAY", nil, 2)
    s.segs = {}
    for i = 1, 10 do s.segs[i] = s.track:CreateTexture(nil, "ARTWORK") end
    s.grow = 0

    function s:VPBTween(key, v)
        if key == "grow" then self:Paint() end
    end

    function s:Layout(T)
        T = T or lib.T or lib:Tokens()
        local arrows = T.s.slider == "flechas"
        self.minus:SetShown(arrows)
        self.plus:SetShown(arrows)
        self.track:ClearAllPoints()
        self.track:SetPoint("LEFT", self, "LEFT", arrows and 30 or 0, 0)
        self.track:SetPoint("RIGHT", self.label, "LEFT", arrows and -36 or -12, 0)
        self.minus:ClearAllPoints()
        self.minus:SetPoint("LEFT", self, "LEFT", 0, 0)
        self.plus:ClearAllPoints()
        self.plus:SetPoint("RIGHT", self.label, "LEFT", -8, 0)
    end

    function s:Paint(T)
        T = T or lib.T or lib:Tokens()
        local w = self.track:GetWidth()
        if not w or w <= 0 then return end
        local pct = (self.value - self.min) / (self.max - self.min)
        local look = T.s.slider
        local grow = 1 + 0.28 * (self.grow or 0)
        for _, seg in ipairs(self.segs) do seg:Hide() end
        self.bg:ClearAllPoints()
        self.fill:ClearAllPoints()
        if look == "segmentos" then
            self.bg:Hide(); self.fill:Hide(); self.thumb:Hide(); self.thumbGlow:Hide()
            local gap = 3
            local sw = (w - 9 * gap) / 10
            for i = 1, 10 do
                local seg = self.segs[i]
                seg:ClearAllPoints()
                seg:SetPoint("LEFT", self.track, "LEFT", (i - 1) * (sw + gap), 0)
                seg:SetSize(sw, 10)
                if (i / 10) <= pct + 0.0001 then
                    gradient(seg, "VERTICAL", T.ac.a, T.ac.b)
                else
                    solid(seg, T.th.inset)
                end
                seg:Show()
            end
            return
        end
        self.bg:Show(); self.fill:Show(); self.thumb:Show(); self.thumbGlow:Show()
        local h = (look == "circulo") and 4 or 6
        self.bg:SetPoint("LEFT"); self.bg:SetPoint("RIGHT"); self.bg:SetHeight(h)
        solid(self.bg, T.th.inset)
        self.fill:SetPoint("LEFT"); self.fill:SetHeight(h)
        self.fill:SetWidth(math.max(1, w * pct))
        gradient(self.fill, "HORIZONTAL", T.ac.d, T.ac.a)
        self.thumbGlow:ClearAllPoints()
        self.thumbGlow:SetPoint("CENTER", self.track, "LEFT", w * pct, 0)
        self.thumbGlow:SetSize(36 * grow, 36 * grow)
        self.thumbGlow:SetVertexColor(T.ac.a[1], T.ac.a[2], T.ac.a[3], 0.35 + 0.4 * (self.grow or 0))
        self.thumb:ClearAllPoints()
        self.thumb:SetPoint("CENTER", self.track, "LEFT", w * pct, 0)
        if look == "circulo" then
            self.thumb:SetTexture(art("Circle"))
            self.thumb:SetRotation(0)
            self.thumb:SetSize(16 * grow, 16 * grow)
            self.thumb:SetVertexColor(1, 1, 1, 1)
        else
            self.thumb:SetTexture(art("IconDiamond"))
            self.thumb:SetRotation(0)
            self.thumb:SetSize(15 * grow, 15 * grow)
            local tc = T.ac.thumb or T.th.text
            self.thumb:SetVertexColor(tc[1], tc[2], tc[3], 1)
        end
    end

    function s:SetValue(v, fire)
        v = math.max(self.min, math.min(self.max, v))
        v = self.min + math.floor((v - self.min) / self.step + 0.5) * self.step
        v = math.floor(v * 100 + 0.5) / 100
        local changed = v ~= self.value
        self.value = v
        self.label:SetLabel(self.fmt(v))
        self:Paint()
        if fire and changed and self.onChange then self.onChange(v) end
    end

    s.track:SetScript("OnEnter", function() lib:Tween(s, "grow", 1, 0.12) end)
    s.track:SetScript("OnLeave", function(self)
        if not self.dragging then lib:Tween(s, "grow", 0, 0.18) end
    end)
    s.track:SetScript("OnMouseDown", function(self) self.dragging = true lib:Tween(s, "grow", 1, 0.08) end)
    s.track:SetScript("OnMouseUp", function(self)
        self.dragging = false
        if not self:IsMouseOver() then lib:Tween(s, "grow", 0, 0.18) end
    end)
    s.track:SetScript("OnHide", function(self) self.dragging = false end)
    s.track:SetScript("OnUpdate", function(self)
        if not self.dragging then return end
        local x = GetCursorPosition() / self:GetEffectiveScale() - (self:GetLeft() or 0)
        local pct = math.max(0, math.min(1, x / math.max(1, self:GetWidth())))
        s:SetValue(s.min + pct * (s.max - s.min), true)
    end)
    s.track:SetScript("OnSizeChanged", function() s:Paint() end)
    lib:Reg(s, function(self, T)
        self:Layout(T)
        self:Paint(T)
    end)
    return s
end

---------------------------------------------------------------- search box
function lib:SearchBox(parent, placeholder, onChange)
    local box = CreateFrame("Frame", nil, parent)
    box:SetHeight(34)
    box.glow = lib:Glow(box, false)
    lib:Decorate(box, "inset", "border")
    box.bg = box
    local icon = lib:Icon(box, "Search", 14)
    icon:SetPoint("LEFT", 11, 0)
    box.edit = CreateFrame("EditBox", nil, box)
    box.edit:SetAutoFocus(false)
    box.edit:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    box.edit:SetPoint("RIGHT", -8, 0)
    box.edit:SetHeight(24)
    box.hint = lib:Text(box, "faint")
    box.hint:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    box.hint:SetLabel(placeholder or "")
    box.focus = 0
    function box:VPBTween(key, v) self.glow:SetAmount(v * 0.4) end
    box.edit:SetScript("OnTextChanged", function(self)
        box.hint:SetShown((self:GetText() or "") == "")
        if onChange then onChange(self:GetText() or "") end
    end)
    box.edit:SetScript("OnEditFocusGained", function()
        box.bg:SetKeys("inset", "acc2")
        lib:Tween(box, "focus", 1, 0.15)
    end)
    box.edit:SetScript("OnEditFocusLost", function()
        box.bg:SetKeys("inset", "border")
        lib:Tween(box, "focus", 0, 0.2)
    end)
    box.edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    lib:Reg(box.edit, function(self, T)
        setFont(self, T.th.fontBody, T.fs, "")
        self:SetTextColor(T.th.text[1], T.th.text[2], T.th.text[3], 1)
    end)
    lib:Reg(icon, function(self, T) self:SetVertexColor(T.th.muted[1], T.th.muted[2], T.th.muted[3], 1) end)
    return box
end

---------------------------------------------------------------- navigation item
function lib:NavItem(parent, label, count, onClick)
    local n = CreateFrame("Button", nil, parent)
    n.wash = n:CreateTexture(nil, "BACKGROUND")
    n.wash:SetAllPoints()
    n.wash:SetTexture(art("FadeRight"))
    n.hoverWash = n:CreateTexture(nil, "BACKGROUND", nil, 1)
    n.hoverWash:SetAllPoints()
    n.hoverWash:SetTexture(art("FadeRight"))
    n.barGlow = n:CreateTexture(nil, "ARTWORK", nil, 1)
    n.barGlow:SetTexture(art("GlowS"))
    n.barGlow:SetPoint("TOPLEFT", n, "TOPLEFT", -14, -2)
    n.barGlow:SetPoint("BOTTOMRIGHT", n, "BOTTOMLEFT", 16, 2)
    slice(n.barGlow, 26)
    n.bar = n:CreateTexture(nil, "ARTWORK", nil, 2)
    n.bar:SetWidth(3)
    n.bar:SetPoint("TOPLEFT", 0, -9)
    n.bar:SetPoint("BOTTOMLEFT", 0, 9)
    n.badge = lib:Surface(n, "surface", "border", 10)
    n.badge:SetSize(32, 32)
    n.initial = lib:Text(n.badge, "title", 15)
    n.initial:SetPoint("CENTER", 0, 0)
    n.text = lib:Text(n, "text", 14)
    n.pill = lib:Surface(n, "surface", "border", 10, true)
    n.pill:SetSize(28, 18)
    n.num = lib:Text(n.pill, "muted", 11)
    n.num:SetPoint("CENTER", 0, 0)
    n.fullLabel, n.short = label, label:match("^(%S+)") or label
    n.num:SetLabel(tostring(count or 0))
    n.initial:SetLabel(label:sub(1, 1))
    n.act, n.hov = 0, 0
    if onClick then n:SetScript("OnClick", function(self) onClick(self) end) end
    function n:VPBTween(key, v)
        local T = lib.T or lib:Tokens()
        if key == "act" then
            self.wash:SetAlpha(v * 0.42)
            self.bar:SetAlpha(v)
            self.barGlow:SetAlpha(v * 0.8)
            local c = mix(T.th.muted, T.th.title, v)
            self.text:SetTextColor(c[1], c[2], c[3], 1)
        elseif key == "hov" then
            self.hoverWash:SetAlpha(v * 0.18)
        end
    end
    function n:SetActive(a)
        self.active = a and true or false
        self.badge:SetKeys(self.active and "acc" or "surface", self.active and "acc2" or "border")
        self.pill:SetKeys(self.active and "accd" or "surface", self.active and "acc" or "border")
        lib:Tween(self, "act", self.active and 1 or 0, 0.2)
    end
    n:SetScript("OnEnter", function(self) lib:Tween(self, "hov", 1, 0.1) end)
    n:SetScript("OnLeave", function(self) lib:Tween(self, "hov", 0, 0.18) end)
    lib:Reg(n, function(self, T)
        local rail = T.s.nav == "rail"
        self.text:SetLabel(rail and self.short or self.fullLabel)
        self.text:ClearAllPoints()
        self.badge:SetShown(rail)
        self.pill:Hide()   -- no option counter: it told nothing useful
        if rail then
            self:SetHeight(64)
            self.badge:ClearAllPoints()
            self.badge:SetPoint("TOP", self, "TOP", 0, -7)
            self.text:SetPoint("BOTTOM", self, "BOTTOM", 0, 7)
            self.text:SetJustifyH("CENTER")
        else
            self:SetHeight(42)
            self.text:SetPoint("LEFT", 16, 0)
            self.text:SetPoint("RIGHT", self, "RIGHT", -12, 0)
            self.text:SetJustifyH("LEFT")
        end
        tint(self.wash, T.ac.a)
        tint(self.hoverWash, { 1, 1, 1, 1 })
        solid(self.bar, T.ac.b)
        tint(self.barGlow, T.ac.a)
        self.badge:SetKeys(self.active and "acc" or "surface", self.active and "acc2" or "border")
        self.pill:SetKeys(self.active and "accd" or "surface", self.active and "acc" or "border")
        lib:Snap(self, "act", self.active and 1 or 0)
        self:VPBTween("hov", self.hov or 0)
    end)
    return n
end

---------------------------------------------------------------- list rows and sections
-- A row of the option list: a fading hairline (list) or a card. Put controls in row.inner.
function lib:Row(parent, height)
    local row = CreateFrame("Frame", nil, parent)
    row.baseH = height
    row.card = lib:Surface(row, "surface", "border")
    row.card:SetAllPoints()
    row.card:EnableMouse(false)
    row.line = row:CreateTexture(nil, "BACKGROUND")
    row.line:SetTexture(art("LineFade"))
    row.line:SetPoint("BOTTOMLEFT"); row.line:SetPoint("BOTTOMRIGHT"); row.line:SetHeight(1)
    row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.wash:SetAllPoints()
    row.wash:SetTexture(art("FadeRight"))
    row.bar = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.bar:SetWidth(3)
    row.bar:SetPoint("TOPLEFT", 0, -7); row.bar:SetPoint("BOTTOMLEFT", 0, 7)
    row.inner = CreateFrame("Frame", nil, row)
    row.hot = 0
    function row:VPBTween(key, v)
        self.wash:SetAlpha(v * 0.3)
        self.bar:SetAlpha(v)
    end
    function row:SetHot(h)
        lib:Tween(self, "hot", h and 1 or 0, 0.16)
        local T = lib.T or lib:Tokens()
        if T.s.rows == "tarjetas" then self.card:SetKeys("surface", h and "acc2" or "border") end
    end
    lib:Reg(row, function(self, T)
        local cards = T.s.rows == "tarjetas"
        self:SetHeight((self.baseH or T.rowH) + (cards and 4 or 0))
        self.card:SetShown(cards)
        self.line:SetShown(not cards)
        tint(self.line, T.th.line, 0.55)
        self.card:SetKeys("surface", "border")
        self.inner:ClearAllPoints()
        self.inner:SetPoint("TOPLEFT", cards and 14 or 12, 0)
        self.inner:SetPoint("BOTTOMRIGHT", cards and -14 or 0, 0)
        tint(self.wash, T.ac.a)
        solid(self.bar, T.ac.b)
        self:VPBTween("hot", self.hot or 0)
    end)
    return row
end

function lib:Section(parent, text)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(30)
    f.mark = lib:Icon(f, "Diamond", 7)
    f.mark:SetPoint("LEFT", 0, -4)
    f.text = lib:Text(f, "section", 11)
    f.text:SetPoint("LEFT", f.mark, "RIGHT", 8, 0)
    f.text:SetLabel(text)
    f.line = f:CreateTexture(nil, "ARTWORK")
    f.line:SetTexture(art("FadeRight"))
    f.line:SetHeight(1)
    f.line:SetPoint("LEFT", f.text, "RIGHT", 12, 0)
    f.line:SetPoint("RIGHT", 0, 0)
    lib:Reg(f, function(self, T)
        tint(self.line, T.ac.b, 0.45)
        self.mark:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 1)
    end)
    return f
end

---------------------------------------------------------------- scrolling list (wheel + thin bar)
function lib:ScrollList(parent)
    local s = CreateFrame("ScrollFrame", nil, parent)
    s.content = CreateFrame("Frame", nil, s)
    s.content:SetSize(10, 10)
    s:SetScrollChild(s.content)
    s.bar = s:CreateTexture(nil, "OVERLAY")
    s.bar:SetTexture(art("Fill4"))
    slice(s.bar, 4)
    s.bar:SetWidth(4)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 48)))
    end)
    s:SetScript("OnSizeChanged", function(self, w) self.content:SetWidth(w) end)
    s:SetScript("OnScrollRangeChanged", function(self) self:UpdateBar() end)
    s:SetScript("OnVerticalScroll", function(self) self:UpdateBar() end)
    function s:UpdateBar()
        local range = self:GetVerticalScrollRange() or 0
        if range <= 0 then self.bar:Hide() return end
        local h = self:GetHeight()
        local total = h + range
        local barH = math.max(26, h * h / total)
        local y = (self:GetVerticalScroll() / range) * (h - barH)
        self.bar:ClearAllPoints()
        self.bar:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -y)
        self.bar:SetHeight(barH)
        self.bar:Show()
    end
    lib:Reg(s, function(self, T) tint(self.bar, T.ac.a, 0.7) end)
    return s
end

---------------------------------------------------------------- window frame
-- Returns a table with the frames to fill: header, side, nav, listScroll, previewPane,
-- footer. Sizes follow the navigation / preview tokens (lib:Restyle re-lays it out).
function lib:Window(name, title, version)
    local w = {}
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(1120, 700)
    f:SetPoint("CENTER", -80, 20)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)   -- a click raises the whole window, children included, above the other windows
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    w.frame = f
    if name then tinsert(UISpecialFrames, name) end

    -- the window fades in when it opens
    f.fade = 1
    function f:VPBTween(key, v) self:SetAlpha(v) end
    f:SetScript("OnShow", function(self)
        self:Raise()   -- the window opened last goes on top, whole
        self:SetAlpha(0)
        self.fade = 0
        lib:Tween(self, "fade", 1, 0.22)
    end)

    w.shadow = lib:Shadow(f, true, 0.8)
    w.bg = lib:Surface(f, "win", "line")
    w.bg:SetAllPoints()
    w.bg:EnableMouse(false)
    w.bevel = lib:Surface(f, nil, "border", 4)
    w.bevel:SetPoint("TOPLEFT", 4, -4)
    w.bevel:SetPoint("BOTTOMRIGHT", -4, 4)
    w.bevel:EnableMouse(false)

    -- backdrop: two soft lights, film grain and a vignette, clipped to the window
    w.scene = CreateFrame("Frame", nil, f)
    w.scene:SetAllPoints()
    w.scene:SetClipsChildren(true)
    w.lightA = w.scene:CreateTexture(nil, "BACKGROUND", nil, 1)
    w.lightA:SetTexture(art("Radial"))
    w.lightA:SetBlendMode("ADD")
    w.lightA:SetSize(760, 560)
    w.lightA:SetPoint("CENTER", w.scene, "TOPLEFT", 150, -90)
    w.lightB = w.scene:CreateTexture(nil, "BACKGROUND", nil, 1)
    w.lightB:SetTexture(art("Radial"))
    w.lightB:SetBlendMode("ADD")
    w.lightB:SetSize(820, 600)
    w.lightB:SetPoint("CENTER", w.scene, "BOTTOMRIGHT", -120, 60)
    w.noise = w.scene:CreateTexture(nil, "BACKGROUND", nil, 2)
    w.noise:SetAllPoints()
    w.noise:SetTexture(art("Noise"), "REPEAT", "REPEAT")
    if w.noise.SetHorizTile then w.noise:SetHorizTile(true) w.noise:SetVertTile(true) end
    w.vignette = w.scene:CreateTexture(nil, "BACKGROUND", nil, 3)
    w.vignette:SetAllPoints()
    w.vignette:SetTexture(art("Vignette"))

    -- header
    w.header = lib:Surface(f, "head", "border", 4)
    w.header:SetPoint("TOPLEFT", 1, -1)
    w.header:SetPoint("TOPRIGHT", -1, -1)
    w.header:SetHeight(58)
    w.logoGlow = w.header:CreateTexture(nil, "ARTWORK", nil, 1)
    w.logoGlow:SetTexture(art("CircleSoft"))
    w.logoGlow:SetSize(58, 58)
    w.logoGlow:SetPoint("LEFT", 5, 0)
    w.logoGlow:Hide()   -- the logo stands alone, no light behind it
    do
        local ag = w.logoGlow:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.35)
        a:SetDuration(2.2)
        ag:Play()
    end
    -- the logo of the window: a picture (Art/Logo.png), not tinted
    w.logo = w.header:CreateTexture(nil, "OVERLAY")
    w.logo:SetTexture(art("Logo"))
    w.logo:SetSize(42, 42)
    w.logo:SetPoint("LEFT", 18, 0)
    w.title = lib:Text(w.header, "title", 20)
    w.title:SetPoint("LEFT", w.logo, "RIGHT", 14, 0)
    w.title:SetLabel(title or "")
    w.close = lib:Button(w.header, "", "danger", function() f:Hide() end)
    w.close:SetSize(30, 30)
    w.close:SetIcon("Close", 11)
    w.close:SetPoint("RIGHT", -16, 0)
    w.langLabel = lib:Text(w.header, "muted", 12)
    w.langLabel:SetPoint("RIGHT", w.close, "LEFT", -150, 0)
    w.langLabel:SetLabel("Idioma")
    -- a glowing line under the header, with a light that travels along it
    w.headLine = w.header:CreateTexture(nil, "OVERLAY", nil, 2)
    w.headLine:SetTexture(art("LineFade"))
    w.headLine:SetHeight(2)
    w.headLine:SetPoint("BOTTOMLEFT", 0, -1)
    w.headLine:SetPoint("BOTTOMRIGHT", 0, -1)
    -- the light travels inside a strip as wide as the header, clipped: it never leaves the window
    w.headClip = CreateFrame("Frame", nil, w.header)
    w.headClip:SetPoint("BOTTOMLEFT", w.header, "BOTTOMLEFT", 0, -2)
    w.headClip:SetPoint("BOTTOMRIGHT", w.header, "BOTTOMRIGHT", 0, -2)
    w.headClip:SetHeight(6)
    w.headClip:SetClipsChildren(true)
    w.shine = w.headClip:CreateTexture(nil, "OVERLAY", nil, 3)
    w.shine:SetTexture(art("LineFade"))
    w.shine:SetSize(220, 2)
    w.shine:SetPoint("BOTTOMLEFT", w.headClip, "BOTTOMLEFT", -220, 1)
    do
        local ag = w.shine:CreateAnimationGroup()
        ag:SetLooping("REPEAT")
        local move = ag:CreateAnimation("Translation")
        move:SetOffset(1560, 0)
        -- the trip is as long as the strip, whatever the width of the window
        w.headClip:SetScript("OnSizeChanged", function(_, width)
            if width and width > 0 then move:SetOffset(width + 220, 0) end
        end)
        move:SetDuration(4.5)
        move:SetSmoothing("IN_OUT")
        local fade = ag:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.2)
        fade:SetToAlpha(1)
        fade:SetDuration(2.2)
        fade:SetSmoothing("IN_OUT")
        ag:Play()
    end

    -- footer
    w.footer = lib:Surface(f, "foot", "border", 4)
    w.footer:SetPoint("BOTTOMLEFT", 1, 1)
    w.footer:SetPoint("BOTTOMRIGHT", -1, 1)
    w.footer:SetHeight(62)
    -- version tag: bottom left, opposite the "restore defaults" button
    -- same height and same anchor line as the button: both sit on the footer's centre line
    w.version = lib:Surface(w.footer, "inset", "border", 4, true)
    w.version:SetHeight(34)
    w.versionText = lib:Text(w.version, "muted", 12)
    w.versionText:SetPoint("CENTER", 0, 0)
    w.versionText:SetLabel(version or "")
    w.version:SetPoint("LEFT", w.footer, "LEFT", 22, 0)
    w.version:SetWidth(math.max(44, w.versionText:GetStringWidth() + 20))
    w.version:SetShown((version or "") ~= "")

    -- side (navigation)
    w.side = lib:Surface(f, "side", "border", 4)
    w.side:SetPoint("TOPLEFT", w.header, "BOTTOMLEFT", 0, 0)
    w.side:SetPoint("BOTTOMLEFT", w.footer, "TOPLEFT", 0, 0)
    w.nav = CreateFrame("Frame", nil, w.side)

    -- preview pane
    w.previewPane = lib:Surface(f, "side", "border", 4)
    w.previewPane:SetPoint("TOPRIGHT", w.header, "BOTTOMRIGHT", 0, 0)
    w.previewPane:SetPoint("BOTTOMRIGHT", w.footer, "TOPRIGHT", 0, 0)
    w.previewPane:SetWidth(304)

    -- list area
    w.listHead = CreateFrame("Frame", nil, f)
    w.listHead:SetHeight(62)
    w.h1 = lib:Text(w.listHead, "title", 24)
    w.h1:SetPoint("BOTTOMLEFT", 28, 14)
    w.sub = lib:Text(w.listHead, "muted", 12)
    w.sub:SetPoint("BOTTOMLEFT", w.h1, "BOTTOMRIGHT", 14, 3)
    w.headRule = w.listHead:CreateTexture(nil, "ARTWORK")
    w.headRule:SetTexture(art("FadeRight"))
    w.headRule:SetHeight(1)
    w.headRule:SetPoint("BOTTOMLEFT", 0, 0); w.headRule:SetPoint("BOTTOMRIGHT", 0, 0)
    w.listScroll = lib:ScrollList(f)

    function w:Layout(T)
        T = T or lib.T or lib:Tokens()
        local rail = T.s.nav == "rail"
        local showPreview = T.s.preview ~= "oculta" and not self.noPreview
        local d = T.depth
        -- windows with a single list have no sidebar and no title strip (noSide / hideHead)
        self.side:SetWidth(self.noSide and 1 or (rail and 88 or 240))
        self.side:SetShown(not self.noSide)
        self.listHead:SetHeight(self.hideHead and 6 or 62)
        self.h1:SetShown(not self.hideHead)
        self.sub:SetShown(not self.hideHead)
        self.headRule:SetShown(not self.hideHead)
        self.previewPane:SetShown(showPreview)
        self.listHead:ClearAllPoints()
        self.listHead:SetPoint("TOPLEFT", self.side, "TOPRIGHT", 0, 0)
        self.listHead:SetPoint("TOPRIGHT", showPreview and self.previewPane or self.header, showPreview and "TOPLEFT" or "BOTTOMRIGHT", 0, 0)
        self.listScroll:ClearAllPoints()
        self.listScroll:SetPoint("TOPLEFT", self.listHead, "BOTTOMLEFT", T.pad, -6)
        self.listScroll:SetPoint("BOTTOMRIGHT", showPreview and self.previewPane or self.footer, showPreview and "BOTTOMLEFT" or "TOPRIGHT", -T.pad, 0)
        self.h1:ClearAllPoints()
        self.h1:SetPoint("BOTTOMLEFT", T.pad, 14)
        tint(self.headRule, T.ac.a, 0.55)
        self.logo:SetVertexColor(1, 1, 1, 1)
        self.logoGlow:SetVertexColor(T.ac.a[1], T.ac.a[2], T.ac.a[3], 0.35 * math.max(0.3, d))
        self.headLine:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 0.55)
        self.shine:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 0.9)
        self.bevel:SetShown(T.th.bevel and true or false)
        -- the backdrop scales with the theme's depth
        self.lightA:SetVertexColor(T.ac.a[1], T.ac.a[2], T.ac.a[3], 0.26 * d)
        self.lightB:SetVertexColor(0.16, 0.2, 0.34, 0.28 * d)
        self.noise:SetVertexColor(1, 1, 1, 0.05 * d)
        self.vignette:SetVertexColor(0, 0, 0, 0.6 * d)
        self.shadow:SetVertexColor(0, 0, 0, 0.55 + 0.3 * d)
        self.nav:ClearAllPoints()
        self.nav:SetPoint("TOPLEFT", self.side, "TOPLEFT", rail and 6 or 12, -(rail and 16 or 66))
        self.nav:SetPoint("RIGHT", self.side, "RIGHT", rail and -6 or -12, 0)
        self.nav:SetHeight(320)
        if self.onLayout then self.onLayout(T) end
    end
    lib:Reg(w, function(self, T) self:Layout(T) end)
    return w
end
