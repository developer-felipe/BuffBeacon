-- Buff Beacon: settings window with the shared VPBUI look. Open it with /bb.
-- It reads and writes the same saved options as the Blizzard options panel; only the look differs.
-- The rows and slots editor keeps its own window (button "Open rows and buffs settings").
local addonName, ns = ...
local L = ns.L
local lib = _G.VPBUI
if not lib or not lib.SettingsWindow then return end
lib:SetArtPath("Interface\\AddOns\\" .. addonName .. "\\Art\\")

local P = "Interface\\Icons\\"
local ICONS = { P .. "Spell_Holy_WordFortitude", P .. "Spell_Nature_Regeneration", P .. "Spell_Holy_MagicalSentry", P .. "Spell_Holy_PowerWordShield" }

local win

local function Version()
    local getter = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(getter, addonName, "Version")
    return ok and v and ("v" .. v) or ""
end

local function Build()
    local function plain(v) return string.format("%g", v) end
    local function secs(v) return string.format("%g s", v) end

    ------------------------------------------------------------ profiles page: one custom row with name + buttons + status
    local function ProfileActions(inner)
        local Perfiles = ns.Perfiles
        local status = lib:Text(inner, "muted", 12)
        status:SetPoint("BOTTOMLEFT", inner, "BOTTOMLEFT", 0, 8)
        status:SetPoint("RIGHT", inner, "RIGHT", 0, 0)
        status:SetJustifyH("CENTER")
        local function Run(operation, argument)
            local ok, message = operation(argument)
            status:SetLabel(message or "")
            status:SetTextColor(ok and 0.4 or 1, ok and 1 or 0.3, ok and 0.4 or 0.3, 1)
            win:Refresh()
            return ok
        end

        local nameLabel = lib:Text(inner, "text")
        nameLabel:SetPoint("TOPLEFT", 0, -10)
        nameLabel:SetLabel(L.PROFILE_NAME)
        local box = lib:Surface(inner, "inset", "border")
        box:SetHeight(32)
        box:SetPoint("TOPLEFT", inner, "TOPLEFT", 170, -2)
        local edit = CreateFrame("EditBox", nil, box)
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(32)
        edit:SetPoint("TOPLEFT", 10, -4)
        edit:SetPoint("BOTTOMRIGHT", -10, 4)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        lib:Reg(edit, function(self, T)
            lib.SetFont(self, T.th.fontBody, T.fs, "")
            self:SetTextColor(T.th.text[1], T.th.text[2], T.th.text[3], 1)
        end)
        -- placeholder while the box is empty
        local hint = lib:Text(box, "faint")
        hint:SetPoint("LEFT", box, "LEFT", 10, 0)
        hint:SetLabel(L.PROFILE_NAME_HINT)
        edit:SetScript("OnTextChanged", function(self) hint:SetShown((self:GetText() or "") == "") end)

        local create = lib:Button(inner, L.PROFILE_CREATE, "primary", function()
            if Run(Perfiles.Crear, edit:GetText()) then
                edit:SetText("")
                edit:ClearFocus()
            end
        end)
        create:SetHeight(32)
        create.minW = 110
        create:SetLabel(L.PROFILE_CREATE)
        create:SetPoint("TOPRIGHT", inner, "TOPRIGHT", 0, -2)
        box:SetPoint("TOPRIGHT", create, "TOPLEFT", -10, 0)
        edit:SetScript("OnEnterPressed", function() create:GetScript("OnClick")() end)

        local load = lib:Button(inner, L.PROFILE_LOAD, "normal", function() Run(Perfiles.Cargar, ns.db.perfilSeleccionado) end)
        load:SetHeight(32)
        load.minW = 170
        load:SetLabel(L.PROFILE_LOAD)
        load:SetWidth(170)
        load:SetPoint("TOPRIGHT", inner, "TOP", -5, -46)
        local save = lib:Button(inner, L.PROFILE_SAVE, "normal", function() Run(Perfiles.Guardar, ns.db.perfilSeleccionado) end)
        save:SetHeight(32)
        save.minW = 170
        save:SetLabel(L.PROFILE_SAVE)
        save:SetWidth(170)
        save:SetPoint("TOPLEFT", inner, "TOP", 5, -46)
        return edit
    end

    local pages = {
        { key = "notice", title = L.SEC_NOTICE,
          sections = {
            { options = {
              { type = "toggle", key = "noticeOn", label = L.NOTICE_ON, tip = L.NOTICE_ON_TIP },
              { type = "toggle", key = "noticeHideRested", label = L.NOTICE_REST, tip = L.NOTICE_REST_TIP },
              { type = "toggle", key = "noticeTooltip", label = L.NOTICE_TOOLTIP, tip = L.NOTICE_TOOLTIP_TIP },
              { type = "button", text = L.NOTICE_OPEN, kind = "primary", minW = 260, center = true, height = 76,
                onClick = function() ns.OpenUI("rows") end },
            } },
            { title = L.SEC_TEST, gap = 14, options = {
              { type = "toggle", label = L.TEST_MODE, tip = L.TEST_MODE_TIP,
                get = function() return ns.testMode end, set = function(v) ns.SetTest(v) end },
            } },
          } },
        { key = "look", title = L.SEC_APPEARANCE,
          sections = { { options = {
            { type = "text", text = L.ROWS_DEFAULTS_NOTE, height = 44 },
            { type = "slider", key = "noticeSize", label = L.BUFF_SIZE, min = 16, max = 96, step = 1, fmt = plain },
            { type = "slider", key = "noticeGap", label = L.NOTICE_GAP, min = 4, max = 40, step = 1, fmt = plain },
            { type = "slider", key = "noticeAlpha", label = L.NOTICE_ALPHA, min = 10, max = 100, step = 5,
              fmt = "%d%%", tip = L.NOTICE_ALPHA_TIP },
          } } } },
        { key = "countdown", title = L.SEC_COUNTDOWN,
          sections = {
            { options = {
              { type = "toggle", key = "countdownOn", label = L.COUNTDOWN_ON, tip = L.COUNTDOWN_ON_TIP },
              { type = "slider", key = "expireSeconds", label = L.EXPIRE_SECONDS, min = 5, max = 300, step = 5, fmt = secs, tip = L.EXPIRE_SECONDS_TIP },
            } },
            { title = L.SEC_SOUND, gap = 14, options = {
              { type = "text", text = L.SOUND_DEFAULTS_NOTE, height = 44 },
              { type = "toggle", key = "expireSound", label = L.EXPIRE_SOUND, tip = L.EXPIRE_SOUND_TIP },
              { type = "dropdown", key = "expireSoundChoice", label = L.SOUND_CHOICE, width = 230, tip = L.SOUND_TEST,
                options = function()
                    local list = {}
                    for i = 1, ns.ALERT_COUNT do list[i] = { value = i, label = L["SND_" .. i] } end
                    return list
                end,
                lead = function(parent)
                    return ns.CrearBotonPruebaSonido(parent, function()
                        return ns.db.expireSoundChoice, ns.db.expireRepeat
                    end)
                end },
              { type = "slider", key = "soundVolume", label = L.SOUND_VOLUME, min = 0, max = 100, step = 5, fmt = "%d%%", tip = L.SOUND_VOLUME_TIP },
              { type = "slider", key = "expireRepeat", label = L.EXPIRE_REPEAT, width = 360, min = 0, max = 30, step = 1,
                fmt = function(v) return v == 0 and L.ONCE or secs(v) end, tip = L.EXPIRE_REPEAT_TIP },
            } },
          } },
        { key = "profiles", title = L.SEC_PROFILES,
          sections = { { options = {
            { type = "text", text = L.PROFILE_HINT, height = 44 },
            { type = "dropdown", label = L.PROFILE_SELECT, width = 300,
              get = function() return ns.db.perfilSeleccionado end,
              set = function(v) ns.db.perfilSeleccionado = v end,
              options = function()
                  local list = {}
                  -- profiles are named after the character; only presets are told apart
                  for _, perfil in ipairs(ns.Perfiles.Listar()) do
                      local label = perfil.nombre
                      if not perfil.personal and not perfil.compartido then
                          label = L.PROFILE_PREDEFINED .. ": " .. label
                      end
                      list[#list + 1] = { value = perfil.clave, label = label }
                  end
                  return list
              end },
            { type = "custom", height = 124, build = function(inner) ProfileActions(inner) end },
          } } } },
        -- sub-views: they are not in the sidebar; they open on top of the page you were on, with a back button
        { key = "rows", title = L.CFG_TITLE, hidden = true, hidePreview = true,
          build = function(parent, window) return ns.Notice.RowsPage.build(parent, window) end,
          layout = function(frame, width, window) return ns.Notice.RowsPage.layout(frame, width, window) end },
        { key = "picker", title = function() return ns.Notice.PickerPage.title() end, hidden = true, hidePreview = true,
          build = function(parent, window) return ns.Notice.PickerPage.build(parent, window) end,
          layout = function(frame, width, window) return ns.Notice.PickerPage.layout(frame, width, window) end },
    }

    ------------------------------------------------------------ preview: a row of icons that follows the options
    local card, icons, soundBadge
    local preview = {}
    function preview.build(pane)
        card = lib:Surface(pane, "surface", "border")
        lib:Shadow(card, false, 0.6)
        card:SetPoint("TOPLEFT", 18, -42)
        card:SetSize(268, 120)
        icons = {}
        for i = 1, 4 do
            local ic = CreateFrame("Frame", nil, card)
            ic.edge = ic:CreateTexture(nil, "BACKGROUND")
            ic.edge:SetPoint("TOPLEFT", -1, 1)
            ic.edge:SetPoint("BOTTOMRIGHT", 1, -1)
            ic.edge:SetColorTexture(0, 0, 0, 1)
            ic.tex = ic:CreateTexture(nil, "ARTWORK")
            ic.tex:SetAllPoints()
            ic.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            ic.tex:SetTexture(ICONS[i])
            ic.num = lib:Text(ic, "title", 14)
            ic.num:SetPoint("CENTER", 0, 0)
            ic.ag = ic:CreateAnimationGroup()
            ic.ag:SetLooping("BOUNCE")
            ic.alpha = ic.ag:CreateAnimation("Alpha")
            ic.alpha:SetFromAlpha(1)
            ic.alpha:SetToAlpha(0.4)
            ic.alpha:SetDuration(0.7)
            icons[i] = ic
        end
        soundBadge = lib:Text(card, "faint", 11)
        soundBadge:SetPoint("BOTTOMRIGHT", -12, 10)
        return { anchor = card }
    end

    function preview.refresh(_, d)
        if not card then return end
        local size = math.max(16, math.min(96, d.noticeSize or 30))
        local gap = d.noticeGap or 8
        local n = 4
        local total = n * size + (n - 1) * gap
        local scale = total > 240 and 240 / total or 1
        size, gap = size * scale, gap * scale
        local x0 = 14
        for i, ic in ipairs(icons) do
            ic:SetSize(size, size)
            ic:ClearAllPoints()
            ic:SetPoint("LEFT", card, "LEFT", x0 + (i - 1) * (size + gap), 6)
            local missing, expiring = (i == 1 or i == 3), (i == 2)
            ic.tex:SetDesaturated(missing)
            local shade = missing and 0.6 or 1
            ic.tex:SetVertexColor(shade, shade, shade, 1)
            ic.num:SetLabel((expiring and d.countdownOn) and tostring(d.expireSeconds or 30) or "")
            ic.alpha:SetToAlpha(0.4)
            local barra = math.max(0.1, math.min(1, (d.noticeAlpha or 100) / 100))
            ic.tex:SetAlpha(barra)
            ic.edge:SetAlpha(barra)
            ic.num:SetAlpha(barra)
            if missing or (expiring and d.countdownOn) then
                if not ic.ag:IsPlaying() then ic.ag:Play() end
            else
                ic.ag:Stop()
                ic:SetAlpha(1)
            end
        end
        soundBadge:SetLabel(d.expireSound and ((L["SND_" .. (d.expireSoundChoice or 1)]) .. " · " .. (d.soundVolume or 0) .. "%") or "")
    end

    ------------------------------------------------------------ language: automatic or fixed (applied by reloading)
    local langOptions = { { value = "auto", label = L.LANG_AUTO } }
    for _, c in ipairs(ns.LANGS) do langOptions[#langOptions + 1] = { value = c.code, label = c.name } end

    win = lib:SettingsWindow({
        name = "BuffBeaconWindow", title = L.TITLE, version = Version(),
        db = function() return ns.db end, styleStore = BuffBeaconDB,
        defaults = { theme = "blizzard", accent = "blizzard" },
        search = true, backLabel = L.BACK, searchPlaceholder = L.SEARCH, searchTitle = L.RESULTS, previewTitle = L.PREVIEW,
        language = { label = L.LANGUAGE, options = langOptions,
            get = function() return ns.db.lang or "auto" end,
            set = function(v)
                local code = v ~= "auto" and v or nil
                if ns.db.lang == code then return end
                ns.db.lang = code
                print("|cff33ff99Buff Beacon|r: " .. L.LANG_RELOAD)
                ReloadUI()
            end },
        pages = pages,
        preview = preview,
        onChange = function() ns.RefreshAll() end,
        reset = { label = L.RESET, onClick = function() ns.ResetDB() end },
    })
    local seleccionarPagina = win.SelectPage
    win.SelectPage = function(ventana, ...)
        ns.StopPreview()
        return seleccionarPagina(ventana, ...)
    end
    ns.UIPush = function(key) win:Push(key) end
    ns.UIBack = function() win:Back() end
    ns.RefreshUI = function() if win:IsShown() then win:Refresh() end end
    ns.CloseSubviews = function() win:BackToRoot() end
    win.frame:HookScript("OnHide", function()
        ns.StopPreview()
        if ns.Notice then
            -- closing the window locks the rows, except when it closes to let the user place them
            if not ns.editorWoWActivo and not ns.modoMovimiento then ns.Notice.SetUnlocked(false) end
            if ns.Notice.CancelarArrastre then ns.Notice.CancelarArrastre() end
        end
    end)
    -- the Blizzard panel and the profiles also change the options: keep this window in step
    local previous = ns.RefreshControls
    ns.RefreshControls = function()
        if previous then previous() end
        win:Refresh()
    end
end

---------------------------------------------------------------- moving the rows
-- The window closes so the whole screen is free, and a small bar with Save and Cancel stays on top.
local bar, snapshot

local function LeaveMoveMode(save)
    if not ns.modoMovimiento then return end
    ns.modoMovimiento = false
    if not save and snapshot then
        for _, fila in ipairs(ns.Notice.Filas()) do
            local anterior = snapshot.filas[fila.id]
            if anterior then fila.x, fila.y = anterior[1], anterior[2] end
        end
        ns.db.noticeX, ns.db.noticeY = snapshot.x, snapshot.y
    end
    snapshot = nil
    ns.Notice.SetUnlocked(false)
    if bar then bar:Hide() end
    if win then win:Show() end
end

local function ShowBar()
    if not bar then
        bar = lib:Surface(UIParent, "win", "line")
        lib:Shadow(bar, true, 0.7)
        bar:SetFrameStrata("TOOLTIP")
        bar:SetFrameLevel(900)
        bar:SetToplevel(true)
        bar:SetSize(540, 66)
        bar:SetPoint("TOP", UIParent, "TOP", 0, -90)
        bar:SetClampedToScreen(true)
        bar:SetMovable(true)
        bar:EnableMouse(true)
        bar:RegisterForDrag("LeftButton")
        bar:SetScript("OnDragStart", bar.StartMoving)
        bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
        local hint = lib:Text(bar, "muted", 13)
        hint:SetPoint("LEFT", 22, 0)
        hint:SetLabel(L.ROWS_MOVE_HINT)
        local save = lib:Button(bar, L.ROWS_SAVE, "primary", function() LeaveMoveMode(true) end)
        save:SetHeight(34)
        save.minW = 120
        save:SetLabel(L.ROWS_SAVE)
        save:SetPoint("RIGHT", bar, "RIGHT", -16, 0)
        local cancel = lib:Button(bar, L.ROWS_CANCEL, "normal", function() LeaveMoveMode(false) end)
        cancel:SetHeight(34)
        cancel.minW = 120
        cancel:SetLabel(L.ROWS_CANCEL)
        cancel:SetPoint("RIGHT", save, "LEFT", -10, 0)
        hint:SetPoint("RIGHT", cancel, "LEFT", -14, 0)
        hint:SetJustifyH("LEFT")
        -- Escape cancels
        _G.BuffBeaconMoveBar = bar
        tinsert(UISpecialFrames, "BuffBeaconMoveBar")
        bar:SetScript("OnHide", function() if ns.modoMovimiento then LeaveMoveMode(false) end end)
    end
    bar:Show()
end

-- before: optional function run once the positions are remembered (for example, adding a row)
function ns.EnterMoveMode(before)
    if not ns.db or ns.modoMovimiento then return end
    local filas = {}
    for _, fila in ipairs(ns.Notice.Filas()) do filas[fila.id] = { fila.x, fila.y } end
    snapshot = { filas = filas, x = ns.db.noticeX, y = ns.db.noticeY }
    ns.modoMovimiento = true
    if before then before() end
    if win then win:Hide() end
    ShowBar()
    ns.Notice.SetUnlocked(true)
end

-- ns.OpenUI() toggles the window; ns.OpenUI("rows") opens it on a page (a sub-view keeps a back button)
function ns.OpenUI(pageKey)
    if not ns.db then return end
    if not win then
        local ok = xpcall(Build, geterrorhandler())
        if not ok then return end
    end
    if pageKey then
        win:Show()
        if win.pageKey ~= pageKey then win:Push(pageKey) end
    else
        win:Toggle()
    end
end
