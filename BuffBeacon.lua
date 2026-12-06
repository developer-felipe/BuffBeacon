local _, ns = ...
local L = ns.L
local ML = ns.MoveLog   -- the movement log (MoveLog.lua), off unless /bb movelog is on

-- Midnight-era client: aura fields can be "secret" in combat. We never compare or
-- do math on them; they are only handed to SetTexture / SetText / cooldown APIs.
local issecret = issecretvalue or function() return false end

local DEFAULTS = {
    noticeOn    = true,   -- show my class buffs that are missing / running out
    noticeAdvanced = true, -- always on: the tracked buffs, rows and slots are chosen in the settings window
    mostrarEnEditor = true,
    noticeHideRested = true, -- not in cities and inns
    noticeSize  = 30,
    noticeAlpha = 100,    -- opacity of the whole row (its bar of icons, items and spells); 100 = solid
    noticeTooltip = false, -- show the spell tooltip when hovering a missing-buff icon
    noticeGap   = 8,      -- space between the icons
    noticeX     = 0,
    noticeY     = 160,
    countdownOn = true,   -- show the countdown numbers when a buff of mine is about to run out
    expireSound = false,  -- sound when a buff of mine is about to run out
    expireRepeat = 0,     -- repeat that sound every N seconds during the countdown (0 = once)
    expireSeconds = 30,   -- how many seconds before it ends
    expireSoundChoice = 4,   -- "Peón: ¿Sí?"
    soundVolume = 10,     -- volume of the alert sounds, 0-100
}

local db
local panel, categoryID, controls = nil, nil, {}

-- View log, always on: what the addon decides to show and why (Edit Mode, the drawing mode, the icons shown, combat,
-- actions the game blocked). Kept in db.diagnosticoVista (the last 300 lines) so it can be read after a /reload,
-- without anyone having to describe what was on screen. A line equal to the previous one of the same kind is skipped.
local VERSION_VISTA, MAX_VISTA = 1, 300
local ultimoVista = {}
function ns.Vista(tipo, detalle)
    if not db then return end
    detalle = detalle or ""
    if ultimoVista[tipo] == detalle then return end
    ultimoVista[tipo] = detalle
    local registro = db.diagnosticoVista
    if type(registro) ~= "table" or registro.version ~= VERSION_VISTA then
        registro = { version = VERSION_VISTA, lineas = {} }
        db.diagnosticoVista = registro
    end
    local lineas = registro.lineas
    lineas[#lineas + 1] = ("%s %.3f %s%s: %s"):format(date("%H:%M:%S"), GetTime(), tipo,
        InCombatLockdown() and " [combat]" or "", detalle)
    while #lineas > MAX_VISTA do table.remove(lineas, 1) end
end

-- The option widgets call this when a value changes
function ns.RefreshAll()
    if ns.Notice then ns.Notice.Refresh() end
end

-- Test mode: fake missing-buff icons to try the look and the position. Never saved.
function ns.SetTest(on)
    ns.testMode = on and true or false
    if ns.Notice then ns.Notice.Refresh() end
end

---------------------------------------------------------------- helpers
local function SuavizarProgreso(progreso)
    return progreso * progreso * (3 - 2 * progreso)
end

-- Recursos y selección adaptados de Plumber: Modules/Shared/SharedEditMode.lua.
local TEXTURA_EDICION = "Interface/AddOns/BuffBeacon/Art/Frame/EditModeHighlighted"
local TEXTURA_SELECCION = "Interface/AddOns/BuffBeacon/Art/Frame/EditModeSelected"
local function CrearFondoEdicion(marco)
    local fondo = marco:CreateTexture(nil, "BACKGROUND")
    fondo:SetTexture(TEXTURA_EDICION)
    if fondo.SetTextureSliceMargins then
        fondo:SetTextureSliceMargins(16, 16, 16, 16)
        fondo:SetTextureSliceMode(0)
    end
    fondo:SetAllPoints(marco)
    return fondo
end

-- Eating / drinking buffs: matched by spell id and by (lowercase) name in the
-- languages the addon ships with, since the ids vary a lot between ranks/items.
local FOOD_SPELLS = {
    [433] = true, [434] = true, [435] = true, [1127] = true, [1129] = true, [1131] = true, -- Food
    [430] = true, [431] = true, [432] = true, [1133] = true, [1135] = true, [1137] = true, -- Drink
    [10250] = true, [22734] = true, [25690] = true, [25691] = true, [25692] = true,
}
local FOOD_NAMES = {}
for _, n in ipairs({
    "food", "drink", "eating", "drinking", "food & drink", "refreshment", "conjured food", "conjured drink",
    "comida", "bebida", "comer", "beber", "comiendo", "bebiendo", "comida y bebida", "refrigerio",
}) do FOOD_NAMES[n] = true end
local FOOD_ICON = 133950 -- InterfaceIconsINV_Misc_Fork&Knife

local function IsFood(d)
    local sid = d.spellId
    if sid ~= nil and not issecret(sid) and FOOD_SPELLS[sid] then return true end
    local name = d.name
    if type(name) == "string" and not issecret(name) and FOOD_NAMES[name:lower()] then return true end
    local icon = d.icon
    if icon ~= nil and not issecret(icon) and icon == FOOD_ICON then return true end
    return false
end

-- Alert sound. The game has no per-sound volume, so the alert plays on the Dialog
-- channel (NPC voices) and that channel's volume is set to the chosen level just
-- for the moment the sound plays, then restored. The original value is also kept
-- in the saved variables so a crash or logout in that window cannot leave it changed.
-- Alert sounds to choose from: SOUNDKIT name (when the client has it) and a numeric id.
-- The names shown in the options are L.SND_<number>.
local ALERT_SOUNDS = {
    -- Voice files, played by FileDataID. Zug zug is always the first option.
    { "ZUGZUG", 557827, "file" },       -- "Zug zug" (the one Questie offers; OrcMaleShadyNPCGreeting05)
    { "PEON_DONE", 558132, "file" },    -- "Job's done!"
    { "PEON_READY", 558137, "file" },   -- "Ready!"
    { "PEON_YES", 558147, "file" },     -- "Yes?"
}
ns.ALERT_COUNT = #ALERT_SOUNDS
-- Returns the id and whether it is a FileDataID (PlaySoundFile) or a SoundKit (PlaySound)
local function AlertSoundID(choice)
    local entry = ALERT_SOUNDS[choice or db.soundChoice or 1] or ALERT_SOUNDS[1]
    if entry[3] == "file" then return entry[2], true end
    return (SOUNDKIT and SOUNDKIT[entry[1]]) or entry[2], false
end

local function PlayAlertSound(channel, choice)
    local id, isFile = AlertSoundID(choice)
    local _, handle
    if isFile then _, handle = PlaySoundFile(id, channel) else _, handle = PlaySound(id, channel) end
    return handle
end
local volumeToken = 0
local alertHandle
local lastAlert = 0

local function RestoreVolume()
    if db and db.dialogVolumeBackup ~= nil then
        pcall(SetCVar, "Sound_DialogVolume", db.dialogVolumeBackup)
        db.dialogVolumeBackup = nil
    end
end

local function PlayAlert(force, choice)
    if not db then return end
    local now = GetTime()
    if not force and now - lastAlert < 1 then return end
    lastAlert = now
    if ns.tipDebug or ns.testMode then
        print("|cff33ff99BB sound|r", ("%.2f"):format(now), "alert", "choice=" .. tostring(choice or db.soundChoice),
            "volume=" .. tostring(db.soundVolume), "force=" .. tostring(force and true or false))
    end
    local dialogOn = GetCVar("Sound_EnableDialog") ~= "0"
    if dialogOn then
        local level = math.max(0, math.min(100, db.soundVolume or 80)) / 100
        if db.dialogVolumeBackup == nil then db.dialogVolumeBackup = tonumber(GetCVar("Sound_DialogVolume")) or 1 end
        pcall(SetCVar, "Sound_DialogVolume", level)
        alertHandle = PlayAlertSound("Dialog", choice)
        volumeToken = volumeToken + 1
        local token = volumeToken
        C_Timer.After(2, function() if token == volumeToken then RestoreVolume() end end)
    else
        alertHandle = PlayAlertSound("SFX", choice)   -- Dialog is off: plays at the normal effects volume
    end
end
ns.PlayAlert = PlayAlert

local temporizadorPrueba, fuentePrueba
local oyentesPrueba = {}

local function StopPreview()
    if temporizadorPrueba then
        temporizadorPrueba:Cancel()
        temporizadorPrueba = nil
    end
    fuentePrueba = nil
    if alertHandle then
        StopSound(alertHandle)
        alertHandle = nil
    end
    volumeToken = volumeToken + 1
    RestoreVolume()
    for _, actualizar in pairs(oyentesPrueba) do actualizar(false) end
end
ns.StopPreview = StopPreview

local function AlternarPruebaSonido(fuente)
    local detener = fuentePrueba == fuente
    StopPreview()
    if detener then return end
    fuentePrueba = fuente
    local seleccion, intervalo = fuente()
    PlayAlert(true, seleccion)
    if intervalo and intervalo > 0 then
        temporizadorPrueba = C_Timer.NewTicker(math.max(1, intervalo), function()
            local sonido = fuente()
            PlayAlert(true, sonido)
        end)
    else
        temporizadorPrueba = C_Timer.NewTimer(2, StopPreview)
    end
    for origen, actualizar in pairs(oyentesPrueba) do actualizar(origen == fuente) end
end

function ns.CrearBotonPruebaSonido(padre, fuente)
    local boton = _G.VPBUI:Button(padre, "", "primary", function() AlternarPruebaSonido(fuente) end)
    boton:SetSize(32, 32)
    boton:SetIcon("Play", 15)
    oyentesPrueba[fuente] = function(reproduciendo) boton:SetIcon(reproduciendo and "Pause" or "Play", 15) end
    boton:HookScript("OnHide", function() if fuentePrueba == fuente then StopPreview() end end)
    return boton
end

---------------------------------------------------------------- option widgets
-- Short option names; the longer explanation is a tooltip on hover.
local function AddTip(frame, label, tip)
    if not tip then return end
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(label, 1, 1, 1)
        GameTooltip:AddLine(tip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", GameTooltip_Hide)
end

local function NewCheck(parent, label, get, set, tip)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb.text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    cb.text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    cb.text:SetText(label)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    cb.refresh = function() cb:SetChecked(get()) end
    AddTip(cb, label, tip)
    controls[#controls + 1] = cb
    return cb
end

-- Number options use Blizzard's own slider with arrow steppers (the one in the game's
-- settings): arrows on both sides, the value on the right.
local function NewSlider(parent, label, key, min, max, step, fmt, tip, fuente, alCambiar)
    local function Datos() return fuente and fuente() or db end
    local function Valor()
        local valor = Datos()[key]
        if valor == nil then valor = db[key] end
        return valor == nil and min or valor
    end
    local f = CreateFrame("Frame", nil, parent)
    local ancho = fuente and parent:GetWidth() or 440
    f:SetSize(ancho, 30)
    f.label = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.label:SetPoint("LEFT", 4, 0)
    f.label:SetWidth(fuente and 176 or 130)
    f.label:SetJustifyH("LEFT")
    f.label:SetText(label)

    -- a saved value outside the usual range widens it instead of being clipped
    local v0 = Valor()
    local lo, hi = math.min(min, v0), math.max(max, v0)
    local options = Settings.CreateSliderOptions(lo, hi, step)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v)
        return fmt(v)
    end)
    local sl = CreateFrame("Frame", nil, f, "MinimalSliderWithSteppersTemplate")
    sl:SetSize(fuente and ancho - 200 or 280, 20)
    sl:SetPoint("LEFT", f, "LEFT", fuente and 190 or 140, 0)
    f.slider = sl
    sl:Init(v0, options.minValue, options.maxValue, options.steps, options.formatters)

    local loading = false
    sl:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
        if loading then return end
        v = math.floor(v / step + 0.5) * step
        v = math.floor(v * 100 + 0.5) / 100   -- clean decimals (2.5, not 2.4999999)
        Datos()[key] = v
        if alCambiar then alCambiar(v) end
        ns.RefreshAll()
    end, sl)

    f.refresh = function()
        if fuente then
            f:SetWidth(parent:GetWidth())
            sl:SetWidth(parent:GetWidth() - 200)
        end
        loading = true
        sl:SetValue(Valor())
        loading = false
    end
    f:EnableMouse(true)
    if tip then AddTip(f, label, tip) end
    controls[#controls + 1] = f
    return f
end
local function pct(v) return string.format("%g%%", v) end
local function plain(v) return string.format("%g", v) end
local function secs(v) return string.format("%g s", v) end

local ROW_PAD, BAND_W, HEADER_H = 2, 540, 34

-- Expand/collapse chevron: Blizzard atlas when available, classic +/- buttons otherwise
local function SetArrow(tex, open)
    tex:Show()
    local atlas = open and "Options_ListExpand_Right_Expanded" or "Options_ListExpand_Right"
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        tex:SetAtlas(atlas, true)
        tex:SetSize(16, 16)
    else
        tex:SetTexture(open and "Interface/Buttons/UI-MinusButton-Up" or "Interface/Buttons/UI-PlusButton-Up")
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetSize(14, 14)
    end
end

---------------------------------------------------------------- missing buffs
-- Shows the buffs your class keeps up (Arcane Intellect, Fortitude, Mark of the Wild,
-- blessings, armors...) as icons when they are not active, and as a countdown when they
-- are about to run out, with an optional sound. The icons can be dragged when unlocked.
-- Idea taken from the Buff Notice addon; this is an independent implementation.
--
-- The game hides buff details from addons in combat, so buffs are read whenever the game
-- allows it and the last known expiry time is kept in between.
do
local Notice = {}
ns.Notice = Notice
local MARGEN_EDICION_FILA = 14
local ALTO_ASA_FILA = 12
local SEPARACION_ASA_FILA = 3

-- Buffs each class keeps up. ids: spell ids (knowing any of them means you can cast it,
-- and any of their buffs counts as "up"); ranks: other ranks' ids, in case the game only
-- lists your highest rank as known (without them the other ranks are still found by name).
-- auras: buffs that a spell of ids leaves under another name (Demonic Sacrifice).
-- opcional: a buff you keep up only sometimes. It is listed under the class buffs but warns only once
-- you put it in a row (db.noticeHidden[key] == false). situacion: it only shows, and sounds, where it
-- matters: "agua" underwater, "nadando" while swimming (see EnSituacion).
-- Spell ids checked on Wowhead Classic.
local CLASS_BUFFS = {
    WARRIOR = {
        { key = "shout", soloPersonal = true, ids = { 6673 }, ranks = { 5242, 6192, 11549, 11550, 11551, 25289 } },
    },
    MAGE = {
        { key = "intellect", ids = { 1459, 23028 }, ranks = { 1460, 1461, 10156, 10157 } },
        { key = "armor", soloPersonal = true, ids = { 168, 7302, 6117 }, ranks = { 7300, 7301, 7320, 10219, 10220, 22782, 22783 } },
        -- Amplify Magic and Dampen Magic: only one of them can be on a target (Dampen, the usual one, is cast)
        { key = "magic", opcional = true, ids = { 1008, 604 } },
    },
    PRIEST = {
        { key = "fortitude", ids = { 1243, 21562 }, ranks = { 1244, 1245, 2791, 10937, 10938, 21564 } },
        { key = "innerfire", soloPersonal = true, ids = { 588 }, ranks = { 7128, 602, 1006, 10951, 10952 } },
        { key = "spirit", ids = { 14752, 27681 }, ranks = { 14818, 14819, 27841 } },
        { key = "shadowform", soloPersonal = true, ids = { 15473 } },
        { key = "shadowguard", soloPersonal = true, ids = { 18137 } },   -- troll
        { key = "weakness", soloPersonal = true, ids = { 2652 } },       -- undead
        { key = "shadowprot", opcional = true, ids = { 976, 27683 } },
        { key = "fearward", opcional = true, ids = { 6346 } },
    },
    DRUID = {
        { key = "wild", ids = { 1126, 21849 }, ranks = { 5232, 6756, 5234, 8907, 9884, 9885, 21850 } },
        { key = "omen", soloPersonal = true, ids = { 16864 } },
        { key = "thorns", ids = { 467 } },
        { key = "grasp", opcional = true, soloPersonal = true, ids = { 16689 } },
    },
    PALADIN = {
        { key = "blessing", ids = { 19740, 19742, 20217, 1038, 19977, 20911, 25782, 25894, 25898, 25895, 25890, 25899 } },
        -- Retribution, Concentration, Shadow, Frost and Fire Resistance, Sanctity, Devotion: one at a time.
        -- Devotion goes last: the last known id is the one the icon shows and casts, and every paladin has it
        { key = "aura", soloPersonal = true, ids = { 7294, 19746, 19876, 19888, 19891, 20218, 465 } },
        { key = "fury", opcional = true, soloPersonal = true, ids = { 25780 } },
    },
    WARLOCK = {
        { key = "armor", soloPersonal = true, ids = { 687, 706, 28176 }, ranks = { 696, 1086, 11733, 11734, 11735, 28189 } },
        { key = "soullink", soloPersonal = true, ids = { 19028 } },
        { key = "breath", situacion = "agua", ids = { 5697 } },
        { key = "detect", opcional = true, ids = { 132, 2970, 11743 } },
        -- Touch of Shadow, Burning Wish, Fel Stamina, Fel Energy
        { key = "sacrifice", opcional = true, soloPersonal = true, ids = { 18788 }, auras = { 18789, 18790, 18791, 18792 } },
    },
    SHAMAN = {
        { key = "shield", soloPersonal = true, ids = { 324 }, ranks = { 325, 905, 945, 8134, 10431, 10432 } },
        { key = "waterbreath", situacion = "agua", ids = { 131 } },
        { key = "waterwalk", situacion = "nadando", ids = { 546 } },
    },
    HUNTER = {
        { key = "aspect", soloPersonal = true, ids = { 13165, 13163, 5118, 13159, 20043, 13161 } },
        { key = "trueshot", soloPersonal = true, ids = { 19506 } },
    },
}

---------------------------------------------------------------- spell helpers
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and type(name) == "string" and not issecret(name) and name ~= "" then return name end
    end
end

local function SpellTexture(id)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, tex = pcall(C_Spell.GetSpellTexture, id)
        if ok and tex and not issecret(tex) then return tex end
    end
end

local function Knows(id)
    local checks = {
        function() return IsPlayerSpell and IsPlayerSpell(id) end,
        function()
            if not (C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook) then return false end
            local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
            return C_SpellBook.IsSpellKnownOrInSpellBook(id, bank, true)
        end,
        function() return C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id) end,
        function() return IsSpellKnown and IsSpellKnown(id) end,
    }
    for _, check in ipairs(checks) do
        local ok, known = pcall(check)
        if ok and known and not issecret(known) then return true end
    end
    return false
end

-- In the spellbook under its name? (catches any rank, whatever its id)
local function KnowsName(name)
    if not (name and C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell) then return false end
    local ok, slot = pcall(C_SpellBook.FindSpellBookSlotForSpell, name, false, false, false, false)
    return ok and slot ~= nil and not issecret(slot)
end

local function KnownId(entry)
    for _, id in ipairs(entry.ids) do if Knows(id) then return id end end
    for _, id in ipairs(entry.ranks or {}) do if Knows(id) then return entry.ids[1] end end
    for _, id in ipairs(entry.ids) do if KnowsName(SpellName(id)) then return id end end
end

---------------------------------------------------------------- tracked buffs
local entries = {}   -- the buffs of this class that the character can cast
local state = {}     -- [key] = { exp = expiry time | math.huge | 0 (missing) | nil (not known yet), warnedFor }

local classList = {}  -- every class buff the character knows (shown or not), for the settings window
local ReadBuff

-- db.noticeHidden[key]: true = hidden, false = shown, nil = as it comes (an optional buff comes hidden)
function Notice.BuffOculto(e)
    local valor = db.noticeHidden and db.noticeHidden[e.key]
    if e.opcional then return valor ~= false end
    return valor == true
end

function Notice.OcultarBuff(e, oculto)
    if not db.noticeHidden then return end
    if oculto then
        db.noticeHidden[e.key] = (not e.opcional) or nil
    else
        if e.opcional then db.noticeHidden[e.key] = false else db.noticeHidden[e.key] = nil end
    end
end

-- Where a situational buff matters. Read by the refresh every half second, as the game has no event for it.
local function EnSituacion(situacion)
    if situacion == "agua" then
        if IsSubmerged then return IsSubmerged() and true or false end
        return IsSwimming and IsSwimming() and true or false
    elseif situacion == "nadando" then
        return IsSwimming and IsSwimming() and true or false
    end
    return true
end

-- Can the game hide aura details right now? Not only InCombatLockdown(): the client starts hiding them
-- as soon as combat starts (and in some instances all the time), and an empty answer then does NOT mean
-- "the buff is gone". Every reading decision uses this, so combat and no combat behave the same.
local function Restringido()
    if InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, oculto = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and oculto then return true end
    end
    -- a couple of seconds around entering and leaving combat: the answers are not reliable yet
    if GetTime() - (ns.cambioCombate or -100) < 2 then return true end
    return false
end

local VERSION_DIAGNOSTICO = 2
local ultimoResumenAura
local function DatoDiagnostico(valor)
    if issecret(valor) then return "restringido" end
    local tipo = type(valor)
    if tipo == "number" or tipo == "boolean" or tipo == "string" then return tostring(valor):sub(1, 96) end
    return tipo
end

local function RegistrarSeguimiento(evento, identificador, guia, detalle)
    if not db then return end
    if evento == "UNIT_AURA" then
        local resumen = tostring(InCombatLockdown()) .. ":" .. (detalle or "")
        if resumen == ultimoResumenAura then return end
        ultimoResumenAura = resumen
    end
    if not db.diagnosticoSeguimiento or db.diagnosticoSeguimiento.version ~= VERSION_DIAGNOSTICO then
        db.diagnosticoSeguimiento = { version = VERSION_DIAGNOSTICO, registros = {} }
    end
    local registros = db.diagnosticoSeguimiento.registros
    registros[#registros + 1] = { tiempo = GetTime(), combate = InCombatLockdown(), evento = evento,
        hechizo = DatoDiagnostico(identificador), guia = DatoDiagnostico(guia), detalle = detalle }
    if #registros > 150 then table.remove(registros, 1) end
end

-- An entry the user added in the advanced settings: a spell (racials too) or an item
local function CustomEntry(c)
    local key = c.kind .. ":" .. tostring(c.id)
    if c.kind == "item" then
        local ok, spellName, hechizoUso = pcall(C_Item.GetItemSpell, c.id)
        if not ok then spellName, hechizoUso = nil, nil end
        local icon = (C_Item.GetItemIconByID and C_Item.GetItemIconByID(c.id)) or "Interface/Icons/INV_Misc_QuestionMark"
        local nombreObjeto = C_Item.GetItemNameByID and C_Item.GetItemNameByID(c.id)
        return { key = key, custom = true, item = c.id, names = spellName and { spellName } or {}, icon = icon,
            label = nombreObjeto or spellName or ((L.PK_ITEM or "Item") .. " " .. c.id),
            tipItem = c.id, hechizoUso = hechizoUso, efectoSentado = IsFood({ spellId = hechizoUso, name = spellName }) }
    end
    local name = SpellName(c.id)
    if not name then return nil end
    local entrada = { key = key, custom = c.category ~= "class", names = { name }, icon = SpellTexture(c.id) or "Interface/Icons/INV_Misc_QuestionMark",
        label = name, top = c.id, castName = name }
    if not entrada.custom then
        local _, clase = UnitClass("player")
        for _, familia in ipairs(CLASS_BUFFS[clase] or {}) do
            for _, lista in ipairs({ familia.ids, familia.ranks or {} }) do
                for _, identificador in ipairs(lista) do
                    if identificador == c.id then
                        entrada.ids, entrada.ranks, entrada.soloPersonal = familia.ids, familia.ranks, familia.soloPersonal
                        entrada.auras, entrada.situacion = familia.auras, familia.situacion
                        return entrada
                    end
                end
            end
        end
    end
    return entrada
end

function Notice.Rebuild()
    wipe(entries)
    wipe(classList)
    local advanced = db and db.noticeAdvanced
    local _, class = UnitClass("player")
    for _, e in ipairs(CLASS_BUFFS[class] or {}) do
        local known = KnownId(e)
        if known then
            e.names = {}
            local nombresRegistrados = {}
            for _, lista in ipairs({ e.ids, e.ranks or {}, e.auras or {} }) do
                for _, identificador in ipairs(lista) do
                    local nombre = SpellName(identificador)
                    if nombre and not nombresRegistrados[nombre] then
                        e.names[#e.names + 1] = nombre
                        nombresRegistrados[nombre] = true
                    end
                end
            end
            -- the strongest one the character knows: the last known id of the list, then of the
            -- ranks (both lists go from weak to strong). Casting by NAME always uses the top rank.
            local top = known
            for _, id in ipairs(e.ids) do if Knows(id) then top = id end end
            for _, id in ipairs(e.ranks or {}) do if Knows(id) then top = id end end
            e.top = top
            e.castName = SpellName(top) or SpellName(known) or e.names[1]
            e.icon = SpellTexture(top) or SpellTexture(known) or SpellTexture(e.ids[1]) or "Interface/Icons/INV_Misc_QuestionMark"
            e.label = SpellName(top) or SpellName(known) or e.names[1] or ""
            if #e.names > 0 then
                classList[#classList + 1] = e
                -- (advanced settings only) a class buff can be hidden; an optional one is hidden until put in a row
                if not (e.opcional and not advanced) and not (advanced and Notice.BuffOculto(e)) then
                    entries[#entries + 1] = e
                    state[e.key] = state[e.key] or {}
                end
            end
        end
    end
    if advanced then
        for _, c in ipairs(db.noticeCustom or {}) do
            if not c.hidden then
                local e = CustomEntry(c)
                if e then
                    entries[#entries + 1] = e
                    state[e.key] = state[e.key] or {}
                end
            end
        end
    end
end

function Notice.ClassList() return classList end

function Notice.CatalogoIconos()
    local catalogo = {}
    for _, entrada in ipairs(entries) do
        catalogo[entrada.key] = { clave = entrada.key, icon = entrada.icon, name = entrada.label,
            spell = entrada.top, item = entrada.tipItem }
    end
    return catalogo
end

function Notice.Filas()
    if not db.noticeFilas or #db.noticeFilas == 0 then
        db.noticeFilas = { { id = 1, x = db.noticeX or 0, y = db.noticeY or 160, orientacion = "horizontal" } }
    end
    db.noticeFilas[1].x = db.noticeX or db.noticeFilas[1].x
    db.noticeFilas[1].y = db.noticeY or db.noticeFilas[1].y
    db.noticeAsignaciones = db.noticeAsignaciones or {}
    for _, fila in ipairs(db.noticeFilas) do
        fila.capacidad = math.max(1, math.floor(tonumber(fila.capacidad) or 3))
        fila.orden = fila.orden or {}
        if fila.noticeGap ~= nil then fila.noticeGap = math.max(4, tonumber(fila.noticeGap) or 8) end
    end
    return db.noticeFilas
end

function Notice.FilaActual()
    local filas = Notice.Filas()
    for _, fila in ipairs(filas) do if fila.id == db.noticeFilaActual then return fila end end
    db.noticeFilaActual = filas[1].id
    return filas[1]
end

function Notice.FilaDelIcono(clave)
    local filas = Notice.Filas()
    local identificador = clave and db.noticeAsignaciones[clave]
    for _, fila in ipairs(filas) do if fila.id == identificador then return fila end end
    return filas[1]
end

function Notice.Opcion(clave, nombre)
    if db.noticeAdvanced then
        local valor = Notice.FilaDelIcono(clave)[nombre]
        if valor ~= nil then return valor end
    end
    return db[nombre]
end

function Notice.EstiloFila(fila)
    local tamano = db.noticeAdvanced and fila.noticeSize or nil
    local espacio = db.noticeAdvanced and fila.noticeGap or nil
    return math.max(16, math.min(96, tamano or db.noticeSize or 44)),
        math.max(4, math.min(40, espacio or db.noticeGap or 8))
end

-- opacity of the whole row (its bar): the row's own value, or the general one
function Notice.OpacidadFila(fila)
    local valor = db.noticeAdvanced and fila.noticeAlpha or nil
    return math.max(0.1, math.min(1, (valor or db.noticeAlpha or 100) / 100))
end

function Notice.AsignarFila(clave, identificador)
    Notice.MoverIcono(clave, identificador)
end

function Notice.OrdenFila(fila)
    local disponibles, vistos = {}, {}
    for _, entrada in ipairs(entries) do
        local asignada = db.noticeAsignaciones[entrada.key] or db.noticeFilas[1].id
        if asignada == fila.id then disponibles[entrada.key] = true end
    end
    for indice = 1, fila.capacidad do
        local clave = fila.orden[indice]
        if clave and disponibles[clave] and not vistos[clave] then vistos[clave] = true
        else fila.orden[indice] = false end
    end
    for _, entrada in ipairs(entries) do
        if disponibles[entrada.key] and not vistos[entrada.key] then
            local posicion = 1
            while fila.orden[posicion] do posicion = posicion + 1 end
            fila.capacidad = math.max(fila.capacidad, posicion)
            fila.orden[posicion] = entrada.key
            vistos[entrada.key] = true
        end
    end
    for indice = 1, fila.capacidad do if fila.orden[indice] == nil then fila.orden[indice] = false end end
    return fila.orden
end

function Notice.MoverIcono(clave, identificador, posicion, reemplazar)
    if not clave then return end
    local destino, origen, indiceOrigen
    for _, fila in ipairs(Notice.Filas()) do
        if fila.id == identificador then destino = fila end
        for indice, guardada in ipairs(Notice.OrdenFila(fila)) do
            if guardada == clave then origen, indiceOrigen = fila, indice end
        end
    end
    if not destino then return end
    if not posicion and origen == destino then return end
    if not posicion then
        posicion = 1
        while destino.orden[posicion] do posicion = posicion + 1 end
    end
    posicion = math.max(1, math.floor(posicion))
    if origen == destino and indiceOrigen == posicion then return end
    local desplazada = destino.orden[posicion]
    if reemplazar then
        if origen then origen.orden[indiceOrigen] = false end
        if desplazada then Notice.QuitarIcono(desplazada, false) end
    else
        if origen then origen.orden[indiceOrigen] = desplazada or false end
        if desplazada and origen then
            db.noticeAsignaciones[desplazada] = origen.id
        elseif desplazada then
            local libre = 1
            while destino.orden[libre] do libre = libre + 1 end
            destino.orden[libre] = desplazada
            destino.capacidad = math.max(destino.capacidad, libre)
        end
    end
    destino.capacidad = math.max(destino.capacidad, posicion)
    for indice = 1, destino.capacidad do if destino.orden[indice] == nil then destino.orden[indice] = false end end
    destino.orden[posicion] = clave
    db.noticeAsignaciones[clave] = destino.id
end

function Notice.CambiarCapacidad(identificador, diferencia)
    for _, fila in ipairs(Notice.Filas()) do
        if fila.id == identificador then
            local minimo = 1
            for indice, clave in ipairs(Notice.OrdenFila(fila)) do if clave then minimo = indice end end
            local capacidad = math.max(minimo, fila.capacidad + diferencia)
            for indice = capacidad + 1, fila.capacidad do fila.orden[indice] = nil end
            fila.capacidad = capacidad
            Notice.OrdenFila(fila)
            return
        end
    end
end

function Notice.AgregarFila()
    local filas = Notice.Filas()
    local identificador = 1
    for _, fila in ipairs(filas) do identificador = math.max(identificador, fila.id + 1) end
    local primera = filas[1]
    local tamano = db.noticeSize or 44
    local limiteInferior = primera.y
    for _, fila in ipairs(filas) do
        Notice.OrdenFila(fila)
        local tamanoFila, espacioFila = Notice.EstiloFila(fila)
        local alto = fila.orientacion == "vertical" and fila.capacidad * (tamanoFila + espacioFila) - espacioFila or tamanoFila
        limiteInferior = math.min(limiteInferior, fila.y - alto / 2)
    end
    local separacionEdicion = MARGEN_EDICION_FILA * 2 + SEPARACION_ASA_FILA + ALTO_ASA_FILA + 8
    filas[#filas + 1] = { id = identificador, x = primera.x, y = limiteInferior - separacionEdicion - tamano / 2, orientacion = "horizontal", capacidad = 1 }
    db.noticeFilaActual = identificador
    return identificador
end

function Notice.EliminarFila(identificador)
    local filas = Notice.Filas()
    if identificador == filas[1].id then return end
    for indice, fila in ipairs(filas) do
        if fila.id == identificador then
            table.remove(filas, indice)
            for clave, asignacion in pairs(db.noticeAsignaciones) do
                if asignacion == identificador then db.noticeAsignaciones[clave] = filas[1].id end
            end
            db.noticeFilaActual = filas[1].id
            return
        end
    end
end

-- /bb diag: what the missing-buff tracking sees for this character
function Notice.Diagnose()
    local prefix = "|cff33ff99Buff Beacon|r: "
    local _, class = UnitClass("player")
    print(prefix .. ("notice: class=%s level=%s on=%s advanced=%s resting=%s entries=%d"):format(
        tostring(class), tostring(UnitLevel("player")), tostring(db.noticeOn), tostring(db.noticeAdvanced),
        tostring(IsResting and IsResting()), #entries))
    local list = CLASS_BUFFS[class] or {}
    for _, e in ipairs(list) do
        local known = {}
        for _, id in ipairs(e.ids) do if Knows(id) then known[#known + 1] = id end end
        for _, id in ipairs(e.ranks or {}) do if Knows(id) then known[#known + 1] = id end end
        local names = {}
        for _, id in ipairs(e.ids) do names[#names + 1] = tostring(SpellName(id)) end
        local read = "n/a"
        if e.names then
            local r = ReadBuff(e.names)
            read = (r == nil and "unknown (combat/hidden)") or (r == false and "MISSING") or (r == math.huge and "up, no timer") or ("up, ends in " .. math.floor(r - GetTime()) .. "s")
        end
        print(prefix .. ("  %s: knownIds=[%s] ids=[%s] names=[%s] tracked=%s buff=%s"):format(e.key,
            table.concat(known, ","), table.concat(e.ids, ","), table.concat(names, ","), tostring(KnownId(e) ~= nil), read))
    end
    for _, entrada in ipairs(entries) do
        if entrada.custom then
            local estado = state[entrada.key]
            print(prefix .. ("%s: estado=%s efecto=%s cooldown=%s aura=%s"):format(
                entrada.key, estado.tipoVisible or "oculto", estado.lecturaEfecto or "pendiente",
                estado.lecturaReutilizacion or "pendiente", tostring(estado.auraEfecto or "ninguna")))
        end
    end
end
Notice.SpellName = SpellName
Notice.SpellTexture = SpellTexture
Notice.ConoceHechizo = Knows

-- Is one of these buffs on the player?
--   expiry time (math.huge when it has no timer)  -> yes
--   false                                         -> definitely not
--   nil                                           -> the game will not say right now (combat)
local function LeerDatosAura(aura)
    local expiracion = aura.expirationTime
    if issecret(expiracion) then return nil, aura end
    if not expiracion or expiracion == 0 then return math.huge, aura end
    return expiracion, aura
end

-- Does this aura instance still exist on the player? true / false / nil (cannot tell).
-- DoesAuraHaveExpirationTime requires a valid aura instance and returns nothing when the instance is gone
-- (RequiresValidUnitAuraInstance, FailureMode ReturnNothing, in Forever's UnitAuraDocumentation). It answers out
-- of combat and in the seconds after it, while the rest of the data is still hidden, so a buff lost in combat
-- shows as missing as soon as combat ends. In combat it cannot: measured 2026-12-05, every aura query (this one,
-- GetAuraDataByAuraInstanceID, IsAuraFilteredOutByInstanceID, GetAuraDuration, GetAuraSlots) fails with
-- "Auras cannot be accessed when secret while tainted", and UNIT_AURA only says that something was removed
-- (removedAuraInstanceIDs comes as a secret), not what. Such an error is answered as nil: cannot tell.
local function InstanciaExiste(identificador)
    if not identificador or issecret(identificador) then return nil end
    local consulta = C_UnitAuras and C_UnitAuras.DoesAuraHaveExpirationTime
    if not consulta then return nil end
    local correcto, valor = pcall(consulta, "player", identificador)
    if not correcto then return nil end
    if issecret(valor) or valor ~= nil then return true end
    return false
end
Notice.InstanciaExiste = InstanciaExiste


ReadBuff = function(names, hechizo, auraAnterior)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
    local unknown = false
    if hechizo and C_UnitAuras.GetPlayerAuraBySpellID then
        local correcto, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, hechizo)
        if correcto and not issecret(aura) and aura then return LeerDatosAura(aura) end
        if not correcto or issecret(aura) then unknown = true end
    end
    for _, name in ipairs(names) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if not ok or issecret(aura) then
            unknown = true
        elseif aura then
            return LeerDatosAura(aura)
        end
    end
    if auraAnterior and C_UnitAuras.GetAuraDataByAuraInstanceID then
        local correcto, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", auraAnterior)
        if correcto and not issecret(aura) then
            if aura then return LeerDatosAura(aura) end
            if not Restringido() then return false end
        end
        -- hidden data: the instance we last saw is gone, so the buff came off (a recast of our own clears
        -- auraAnterior first, see UNIT_SPELLCAST_SUCCEEDED, so it is not mistaken for this)
        if InstanciaExiste(auraAnterior) == false then return false end
    end
    -- Con datos restringidos, una consulta vacía no prueba nada.
    if unknown or Restringido() then return nil end
    return false
end

local function LeerEfectoRegistrado(entrada, estado)
    local expiracion, aura = ReadBuff(entrada.names, entrada.top or entrada.hechizoUso, estado.auraEfecto)
    if estado.auraRetirada then
        local identificador = aura and aura.auraInstanceID
        if issecret(identificador) or not identificador or identificador == estado.auraRetirada then
            -- En combate el juego oculta los datos: que una instancia desaparezca no prueba que el buff
            -- se haya ido (puede haberse renovado). Se conserva lo último conocido y el vencimiento
            -- guardado decide, o la lectura fuera de combate.
            if Restringido() then return expiracion, aura end
            -- Confirmar la instancia evita que una notificación atrasada anule un aura todavía activa.
            local correcto, actual
            if C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
                correcto, actual = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", estado.auraRetirada)
            end
            if not correcto or issecret(actual) or type(actual) ~= "table"
                or issecret(actual.auraInstanceID) or actual.auraInstanceID ~= estado.auraRetirada then
                return false
            end
            estado.auraEvento = actual
            estado.auraRetirada = nil
            return LeerDatosAura(actual)
        end
        estado.auraRetirada = nil
    end
    if expiracion == false then estado.auraEvento = nil end
    if expiracion == nil and not aura and estado.auraEvento then
        return LeerDatosAura(estado.auraEvento)
    end
    return expiracion, aura
end

local function CoincideAura(entrada, aura)
    if issecret(aura) or type(aura) ~= "table" then return false end
    local identificador = aura.spellId
    if not issecret(identificador) and identificador then
        if identificador == entrada.top or identificador == entrada.hechizoUso then
            return true
        end
        for _, id in ipairs(entrada.ids or {}) do if identificador == id then return true end end
        for _, id in ipairs(entrada.ranks or {}) do if identificador == id then return true end end
        for _, id in ipairs(entrada.auras or {}) do if identificador == id then return true end end
    end
    local nombre = aura.name
    if not issecret(nombre) and type(nombre) == "string" then
        for _, candidato in ipairs(entrada.names) do if candidato == nombre then return true end end
    end
    return false
end

local SIN_AURAS = {}
local function ListaAurasPublica(lista)
    if issecret(lista) or type(lista) ~= "table" then return SIN_AURAS end
    return lista
end

function Notice.ProcesarAuras(actualizacion)
    if issecret(actualizacion) or type(actualizacion) ~= "table" then return end
    for _, entrada in ipairs(entries) do
        local estado = state[entrada.key]
        if not issecret(actualizacion.isFullUpdate) and actualizacion.isFullUpdate == true then estado.auraEvento = nil end
        for _, identificador in ipairs(ListaAurasPublica(actualizacion.removedAuraInstanceIDs)) do
            if not issecret(identificador) and identificador == estado.auraEfecto then
                estado.auraRetirada = identificador
                estado.auraEvento = nil
            end
        end
        for _, aura in ipairs(ListaAurasPublica(actualizacion.addedAuras)) do
            if CoincideAura(entrada, aura) and not issecret(aura.auraInstanceID) then
                estado.auraEvento = aura
                estado.auraEfecto = aura.auraInstanceID
                estado.auraRetirada = nil
                if not entrada.custom then
                    local expiracion = LeerDatosAura(aura)
                    estado.exp = expiracion or math.huge
                end
            end
        end
        for _, identificador in ipairs(ListaAurasPublica(actualizacion.updatedAuraInstanceIDs)) do
            if not issecret(identificador) and identificador == estado.auraEfecto
                and C_UnitAuras.GetAuraDataByAuraInstanceID then
                local correcto, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", identificador)
                if correcto and not issecret(aura) and aura then estado.auraEvento = aura end
            end
        end
    end
end

local function TiempoReutilizacion(entrada, ahora)
    local ok, inicio, duracion, habilitado
    if entrada.item then
        if not (C_Item and C_Item.GetItemCooldown) then return nil end
        ok, inicio, duracion, habilitado = pcall(C_Item.GetItemCooldown, entrada.item)
    else
        if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
        local datos
        ok, datos = pcall(C_Spell.GetSpellCooldown, entrada.castName or entrada.top)
        if not ok or issecret(datos) or not datos then return nil end
        inicio, duracion, habilitado = datos.startTime, datos.duration, datos.isEnabled
    end
    if not ok or issecret(inicio) or issecret(duracion) or issecret(habilitado) then return nil end
    if type(inicio) ~= "number" or type(duracion) ~= "number" then return nil end
    -- Un estado deshabilitado no es un tiempo de reutilización válido.
    if habilitado == false or habilitado == 0 then return nil, true end
    -- isOnGCD puede faltar fuera de SPELL_UPDATE_COOLDOWN. Comparar los tiempos
    -- evita armar avisos por el bloqueo global y conserva la reutilización propia.
    if duracion > 0 and C_Spell and C_Spell.GetSpellCooldown then
        local correcto, bloqueoGlobal = pcall(C_Spell.GetSpellCooldown, 61304)
        if correcto and not issecret(bloqueoGlobal) and type(bloqueoGlobal) == "table"
            and not issecret(bloqueoGlobal.startTime) and not issecret(bloqueoGlobal.duration)
            and type(bloqueoGlobal.duration) == "number" and bloqueoGlobal.duration > 0
            and inicio == bloqueoGlobal.startTime and duracion == bloqueoGlobal.duration then
            return nil
        end
    end
    return math.max(0, inicio + duracion - ahora)
end

---------------------------------------------------------------- display
local frame = CreateFrame("Frame", "BuffBeaconNotice", UIParent)
frame:SetFrameStrata("LOW")
frame:SetSize(44, 44)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()

local dragging = false
local filasVisuales = {}
function Notice.ModoDistribucion()
    if ns.editorWoWActivo and not ns.editorWoWMostrar then return false end
    return ns.noticeUnlocked or ns.cursorActivo or ns.arrastreIconoActivo or false
end
local function ActualizarCapaFila(visual)
    visual.marco:SetFrameStrata(Notice.ModoDistribucion() and "TOOLTIP" or "LOW")
    visual.marco:SetFrameLevel(Notice.ModoDistribucion() and 100 or visual.nivelNormal)
    visual.asa:SetFrameLevel(visual.marco:GetFrameLevel() + 20)
end
local function ObtenerFilaVisual(datos)
    local visual = filasVisuales[datos.id]
    if not visual then
        local marco = datos.id == 1 and frame or CreateFrame("Frame", nil, UIParent)
        marco:SetFrameStrata("LOW")
        marco:SetClampedToScreen(true)
        marco:SetMovable(true)
        marco:RegisterForDrag("LeftButton")
        local margenSuperior = MARGEN_EDICION_FILA + SEPARACION_ASA_FILA + ALTO_ASA_FILA
        marco:SetHitRectInsets(-MARGEN_EDICION_FILA, -MARGEN_EDICION_FILA, -margenSuperior, -MARGEN_EDICION_FILA)
        local asa = CreateFrame("Button", nil, marco)
        asa:SetPoint("TOPLEFT", marco, "TOPLEFT", -MARGEN_EDICION_FILA, margenSuperior)
        asa:SetPoint("BOTTOMRIGHT", marco, "BOTTOMRIGHT", MARGEN_EDICION_FILA, -MARGEN_EDICION_FILA)
        asa:SetToplevel(true)
        asa:SetIgnoreParentAlpha(true)
        asa:EnableMouse(true)
        asa:RegisterForDrag("LeftButton")
        local fondo = CrearFondoEdicion(asa)
        local function Seleccionar()
            for _, otra in pairs(filasVisuales) do otra.fondo:SetTexture(TEXTURA_EDICION) end
            fondo:SetTexture(TEXTURA_SELECCION)
            GameTooltip:Hide()
            if EditModeManagerFrame and EditModeManagerFrame.ClearSelectedSystem then EditModeManagerFrame:ClearSelectedSystem() end
        end
        asa:SetScript("OnMouseDown", function(_, boton) if boton == "LeftButton" then Seleccionar() end end)
        asa:SetScript("OnDragStart", function(self)
            self.moviendoFila = true
            Seleccionar()
            marco:GetScript("OnDragStart")(marco)
        end)
        asa:SetScript("OnDragStop", function(self)
            self.moviendoFila = nil
            marco:GetScript("OnDragStop")(marco)
        end)
        asa:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
        asa:SetScript("OnHide", function(self)
            self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
            fondo:SetTexture(TEXTURA_EDICION)
            if self.moviendoFila then self:GetScript("OnDragStop")(self) end
        end)
        asa:SetScript("OnEvent", function(self) if not self:IsMouseOver() then fondo:SetTexture(TEXTURA_EDICION) end end)
        local etiqueta = asa:CreateFontString(nil, "OVERLAY", "GameFontHighlightMedium")
        etiqueta:SetPoint("CENTER", marco, "TOP", 0, margenSuperior / 2)   -- in the middle of the strip above the row
        marco:SetScript("OnDragStart", function(self)
            if ns.noticeUnlocked then dragging = true self:StartMoving() end
        end)
        marco:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            dragging = false
            local x, y = self:GetCenter()
            local centroX, centroY = UIParent:GetCenter()
            if x and y and centroX and centroY then
                self.datosFila.x = math.floor(x - centroX + 0.5)
                self.datosFila.y = math.floor(y - centroY + 0.5)
                if self.datosFila.id == 1 then
                    db.noticeX, db.noticeY = self.datosFila.x, self.datosFila.y
                end
                if ns.RefreshControls then ns.RefreshControls() end
            end
        end)
        visual = { marco = marco, fondo = fondo, etiqueta = etiqueta, asa = asa, nivelNormal = marco:GetFrameLevel() }
        filasVisuales[datos.id] = visual
    end
    visual.marco.datosFila = datos
    ActualizarCapaFila(visual)
    visual.etiqueta:SetText((L.ROW or "Fila") .. " " .. datos.id)
    return visual
end

local icons = {}
local ultimaFirmaDraw   -- what the last Draw showed, for the movement log
function Notice.IconList() return icons end
local iconosPorClave = {}
local SincronizarClic
-- An icon the player cannot see (hidden, faded out, or under a hidden parent) must not react to clicks
local function IconoVisible(icono)
    local alfa = icono.GetEffectiveAlpha and icono:GetEffectiveAlpha() or icono:GetAlpha()
    return icono:IsVisible() and alfa > 0.01 and not Notice.ModoDistribucion() and not icono.cancelarClic
end
-- The secure button cannot be hidden or disabled in combat, so a plain frame over it swallows the clicks and
-- tooltips while the icon is invisible. Plain frames can change at any time, including in combat.
local function ActualizarBloqueo(icono)
    local bloqueo = icono.bloqueo
    if not bloqueo then return end
    local visible = IconoVisible(icono)
    if visible ~= bloqueo:IsShown() then return end   -- already in the right state
    if visible then bloqueo:Hide() else bloqueo:Show() end
end
local transicionesActivas = 0
local centrarPendiente = false
local function DesvanecerIcono(clave)
    for _, icono in ipairs(icons) do
        if icono.clave == clave and icono:IsShown() and icono:GetAlpha() > 0 then
            local x, y = icono:GetCenter()
            local centroX, centroY = UIParent:GetCenter()
            if not (x and y and centroX and centroY) then return end
            local sombra = icono.sombra
            if sombra and sombra.enTransicion then return end
            if not sombra then
                sombra = CreateFrame("Frame", nil, UIParent)
                sombra.fondo = sombra:CreateTexture(nil, "BACKGROUND")
                sombra.fondo:SetAllPoints()
                sombra.fondo:SetColorTexture(0, 0, 0, 0.6)
                sombra.textura = sombra:CreateTexture(nil, "ARTWORK")
                sombra.textura:SetAllPoints()
                sombra.marco = sombra:CreateTexture(nil, "OVERLAY", nil, 1)
                sombra.marco:SetPoint("CENTER", 0, -1)
                sombra.resplandor = sombra:CreateTexture(nil, "OVERLAY", nil, 2)
                sombra.resplandor:SetPoint("CENTER")
                sombra.resplandor:SetBlendMode("ADD")
                sombra.animacion = sombra:CreateAnimationGroup()
                local desvanecer = sombra.animacion:CreateAnimation("Alpha")
                desvanecer:SetFromAlpha(1)
                desvanecer:SetToAlpha(0)
                desvanecer:SetDuration(0.7)
                sombra.animacion:SetScript("OnFinished", function()
                    sombra:Hide()
                    C_Timer.After(0.15, function()
                        sombra.enTransicion = false
                        transicionesActivas = math.max(0, transicionesActivas - 1)
                        centrarPendiente = true
                        Notice.Refresh()
                    end)
                end)
                icono.sombra = sombra
            end
            sombra.animacion:Stop()
            sombra:SetFrameStrata(frame:GetFrameStrata())
            sombra:SetSize(icono:GetWidth(), icono:GetHeight())
            sombra:ClearAllPoints()
            sombra:SetPoint("CENTER", UIParent, "CENTER", x - centroX, y - centroY)
            sombra.textura:SetTexture(icono.icon:GetTexture())
            sombra.textura:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            sombra.marco:SetTexture(icono.slot:GetTexture())
            sombra.marco:SetSize(icono.slot:GetWidth(), icono.slot:GetHeight())
            sombra.resplandor:SetTexture(icono.resplandor:GetTexture())
            sombra.resplandor:SetVertexColor(icono.resplandor:GetVertexColor())
            sombra.resplandor:SetSize(icono.resplandor:GetWidth(), icono.resplandor:GetHeight())
            sombra.resplandor:SetShown(icono.resplandor:IsShown())
            icono.blink = false
            icono.inicioAparicion = nil
            icono:SetAlpha(0)
            SincronizarClic(icono)
            sombra.enTransicion = true
            transicionesActivas = transicionesActivas + 1
            sombra:Show()
            sombra.animacion:Play()
            return
        end
    end
end
local function Icon(i)
    if icons[i] then return icons[i] end
    if InCombatLockdown() then return nil end
    local f = CreateFrame("Frame", nil, frame)
    f.back = f:CreateTexture(nil, "BACKGROUND")
    f.back:SetAllPoints()
    f.back:SetColorTexture(0, 0, 0, 0.6)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- the standard action button frame (66x66 art for a 36x36 button)
    f.slot = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.slot:SetTexture("Interface/Buttons/UI-Quickslot2")
    f.slot:SetPoint("CENTER", 0, -1)
    f.resplandor = f:CreateTexture(nil, "OVERLAY", nil, 2)
    f.resplandor:SetTexture("Interface/Buttons/UI-ActionButton-Border")
    f.resplandor:SetBlendMode("ADD")
    f.resplandor:SetVertexColor(1, 0.82, 0)
    f.resplandor:SetPoint("CENTER")
    f.resplandor:Hide()
    f.timer = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    f.timer:SetDrawLayer("OVERLAY", 7)
    f.timer:SetPoint("CENTER")
    f.relojEfecto = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.relojEfecto:SetAllPoints(f)
    f.relojEfecto:SetDrawSwipe(false)
    f.relojEfecto:SetDrawEdge(false)
    f.relojEfecto:SetHideCountdownNumbers(false)
    f.relojEfecto:EnableMouse(false)
    f.relojEfecto:Hide()
    -- Separar el botón protegido evita que bloquee el diseño visual en combate.
    local cast = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    cast:SetFrameStrata("LOW")
    cast:Hide()
    cast:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    cast:SetAttribute("useOnKeyDown", false)
    cast:RegisterForDrag("LeftButton")
    cast:SetScript("OnDragStart", function()
        if Notice.IniciarArrastrePantalla then Notice.IniciarArrastrePantalla(f) end
    end)
    cast:SetScript("OnDragStop", function()
        if Notice.FinalizarArrastreIcono then Notice.FinalizarArrastreIcono() end
    end)
    cast:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    -- starts blocking: the icon is invisible until the first sync says otherwise
    local bloqueo = CreateFrame("Frame", nil, cast)
    bloqueo:SetAllPoints(cast)
    bloqueo:SetFrameLevel(cast:GetFrameLevel() + 3)
    bloqueo:EnableMouse(true)
    f.bloqueo = bloqueo
    local function MostrarTooltip(self)
        if IconoVisible(f) and (f.tipId or f.tipItem) and f.tooltipHabilitado then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if f.tipItem then
                pcall(GameTooltip.SetItemByID, GameTooltip, f.tipItem)
            else
                pcall(GameTooltip.SetSpellByID, GameTooltip, f.tipId)
            end
            GameTooltip:Show()
        end
    end
    local function OcultarTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    cast:HookScript("OnEnter", MostrarTooltip)
    cast:HookScript("OnLeave", OcultarTooltip)
    f:EnableMouse(false)
    cast:HookScript("PostClick", function(_, button, down)
        if ns.tipDebug or ns.testMode then
            print("|cff33ff99BR cast|r", ("%.2f"):format(GetTime()), "click", tostring(button), "down=" .. tostring(down),
                "action=" .. tostring(f.accionAplicada), "combat=" .. tostring(InCombatLockdown()))
        end
    end)
    f.cast = cast
    icons[i] = f
    return f
end

-- Cada entrada conserva su botón y su acción durante todo el combate.
local function IconoRegistrado(clave)
    local icono = iconosPorClave[clave]
    if icono or InCombatLockdown() then return icono end
    for _, candidato in ipairs(icons) do
        if not candidato.registro then icono = candidato break end
    end
    icono = icono or Icon(#icons + 1)
    icono.registro = clave
    iconosPorClave[clave] = icono
    return icono
end

local function ApplySecure(f, entrada)
    if f.cancelarClic or InCombatLockdown() then return end
    local tipo, valor
    if entrada then
        if entrada.item then
            tipo, valor = "item", "item:" .. entrada.item
        elseif entrada.top then
            tipo, valor = "spell", entrada.castName or entrada.top
        end
    end
    local clave = tipo and (tipo .. ":" .. tostring(valor)) or nil
    if f.accionAplicada == clave and f.cast:GetAttribute("type1") == tipo then return end
    f.cast:SetAttribute("type1", nil)
    f.cast:SetAttribute("spell1", tipo == "spell" and valor or nil)
    f.cast:SetAttribute("item1", tipo == "item" and valor or nil)
    f.cast:SetAttribute("unit1", tipo and "player" or nil)
    f.cast:SetAttribute("type1", tipo)
    f.accionAplicada = clave
end

SincronizarClic = function(icono)
    local boton = icono.cast
    local visible = IconoVisible(icono)
    boton:SetAlpha(visible and 1 or 0)
    ActualizarBloqueo(icono)
    if InCombatLockdown() or icono.arrastrando then return end
    if not icono.registro or Notice.ModoDistribucion() or icono.cancelarClic then
        if icono.clicRegistrado then
            UnregisterStateDriver(boton, "visibility")
            icono.clicRegistrado = false
        end
        boton:Hide()
        return
    end
    local x, y
    local centroX, centroY = UIParent:GetCenter()
    local escalaIcono, escalaPadre = icono:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local escala = (escalaIcono and escalaPadre and escalaIcono > 0 and escalaPadre > 0) and escalaIcono / escalaPadre or 1
    if visible then
        x, y = icono:GetCenter()
        if not (x and y) then return end
        x, y = x * escala, y * escala
        icono.posicionReservada = { x = x, y = y }
    elseif icono.posicionReservada then
        x, y = icono.posicionReservada.x, icono.posicionReservada.y
    end
    if not (x and y and centroX and centroY) then return end
    local margen = (icono.margenClic or 0) * escala
    boton:SetSize(icono:GetWidth() * escala, icono:GetHeight() * escala)
    boton:SetHitRectInsets(-margen, -margen, -margen, -margen)
    if icono.bloqueo then icono.bloqueo:SetHitRectInsets(-margen, -margen, -margen, -margen) end
    boton:ClearAllPoints()
    boton:SetPoint("CENTER", UIParent, "CENTER", x - centroX, y - centroY)
    boton:SetFrameStrata(icono:GetFrameStrata())
    boton:SetFrameLevel(icono:GetFrameLevel() + 5)
    if icono.bloqueo then icono.bloqueo:SetFrameLevel(boton:GetFrameLevel() + 3) end
    boton:EnableMouse(not ns.noticeUnlocked)
    local ocultarEn = Notice.Opcion(icono.registro, "ocultarEn") or 1
    local regla = visible and "show" or "[combat] show; hide"
    if not db.noticeOn or ocultarEn == 4 then regla = "hide"
    elseif ocultarEn == 2 then regla = "[combat] hide; " .. (visible and "show" or "hide")
    elseif ocultarEn == 3 then regla = "[combat] show; hide" end
    if not icono.clicRegistrado or icono.reglaClic ~= regla then
        RegisterStateDriver(boton, "visibility", regla)
        icono.clicRegistrado = true
        icono.reglaClic = regla
    end
end

local function PrepararAcciones(shows)
    if InCombatLockdown() then return end
    local vigentes, grupos = {}, {}
    for indice, aviso in ipairs(shows) do
        vigentes[aviso.clave or (tostring(aviso.tipId) .. ":" .. indice)] = true
    end
    for _, entrada in ipairs(entries) do vigentes[entrada.key] = true end
    for clave, icono in pairs(iconosPorClave) do
        if not vigentes[clave] then
            iconosPorClave[clave], icono.registro, icono.posicionReservada = nil, nil, nil
            ApplySecure(icono, nil)
            SincronizarClic(icono)
        end
    end
    for _, entrada in ipairs(entries) do
        local icono = IconoRegistrado(entrada.key)
        ApplySecure(icono, entrada)
        local fila = Notice.FilaDelIcono(entrada.key)
        grupos[fila.id] = grupos[fila.id] or { fila = fila, iconos = {}, visibles = 0 }
        local grupo = grupos[fila.id]
        grupo.iconos[#grupo.iconos + 1] = icono
        if icono.clave == entrada.key and icono:IsVisible() then
            grupo.visibles = grupo.visibles + 1
            local x, y = icono.cast:GetCenter()
            local destinoX, destinoY = x, y
            if icono.desplazamiento then
                local _, _, _, posicionX, posicionY = icono:GetPoint(1)
                local escala = icono:GetEffectiveScale() / UIParent:GetEffectiveScale()
                destinoX = x + (icono.desplazamiento.x - posicionX) * escala
                destinoY = y + (icono.desplazamiento.y - posicionY) * escala
            end
            grupo.x = math.max(grupo.x or x, x, destinoX)
            grupo.y = math.min(grupo.y or y, y, destinoY)
        end
    end
    local centroX, centroY = UIParent:GetCenter()
    for _, grupo in pairs(grupos) do
        local fila = grupo.fila
        local tamano, separacion = Notice.EstiloFila(fila)
        local vertical = fila.orientacion == "vertical"
        local x = grupo.x or (centroX + fila.x - (vertical and 0 or (#grupo.iconos - 1) * (tamano + separacion) / 2))
        local y = grupo.y or (centroY + fila.y + (vertical and (#grupo.iconos - 1) * (tamano + separacion) / 2 or 0))
        local posicion = grupo.visibles > 0 and 1 or 0
        for _, icono in ipairs(grupo.iconos) do
            if not icono.clave or not icono:IsVisible() then
                icono:SetSize(tamano, tamano)
                icono.margenClic = math.min(4, separacion / 2)
                icono.posicionReservada = { x = x + (vertical and 0 or posicion * (tamano + separacion)),
                    y = y - (vertical and posicion * (tamano + separacion) or 0) }
                posicion = posicion + 1
                SincronizarClic(icono)
            end
        end
    end
end

local BLINK_PERIOD = 3.2
local BLINK_MIN_ALPHA = 0.4   -- dimmest point of the blink of a missing buff (fixed, the default it always had)
local function ActualizarOpacidad(icono, ahora, pulso)
    local aparicion = 1
    if icono.inicioAparicion then
        local progreso = math.max(0, math.min(1, (ahora - icono.inicioAparicion) / 0.5))
        aparicion = SuavizarProgreso(progreso)
        if progreso == 1 then icono.inicioAparicion = nil end
    end
    icono:SetAlpha(aparicion * (icono.blink and pulso or 1))
end

local distribucionAnterior = false
local function Draw(shows)
    if ML.active then ML.Count("draw") end
    PrepararAcciones(shows)
    local modoDistribucion = Notice.ModoDistribucion()
    local cambioModo = modoDistribucion ~= distribucionAnterior
    local filas = Notice.Filas()
    local posiciones = {}
    for indiceFila, datos in ipairs(filas) do
        for posicion, clave in ipairs(Notice.OrdenFila(datos)) do
            if clave then posiciones[clave] = { fila = indiceFila, posicion = posicion } end
        end
    end
    table.sort(shows, function(primero, segundo)
        local a, b = posiciones[primero.clave], posiciones[segundo.clave]
        if not a and not b then return tostring(primero.clave) < tostring(segundo.clave) end
        if not a then return false end
        if not b then return true end
        if a.fila ~= b.fila then return a.fila < b.fila end
        return a.posicion < b.posicion
    end)
    if ML.active then
        local keys = {}
        for _, aviso in ipairs(shows) do keys[#keys + 1] = tostring(aviso.clave or aviso.tipId) end
        local firma = table.concat(keys, ",")
        if firma ~= ultimaFirmaDraw then
            ultimaFirmaDraw = firma
            ML.Note("visible now: " .. #keys .. " [" .. firma .. "]")
        end
    end
    local grupos, indices, configuradas = {}, {}, {}
    for _, fila in ipairs(filas) do grupos[fila.id] = {} configuradas[fila.id] = true end
    for _, aviso in ipairs(shows) do
        local fila = Notice.FilaDelIcono(aviso.clave)
        local grupo = grupos[fila.id]
        grupo[#grupo + 1] = aviso
        indices[aviso] = { fila = fila, indice = #grupo }
    end
    local clavesVisibles, avisosPorIcono = {}, {}
    for indice, aviso in ipairs(shows) do
        if aviso.clave then clavesVisibles[aviso.clave] = true end
        local identidad = aviso.clave or (tostring(aviso.tipId) .. ":" .. indice)
        local icono = IconoRegistrado(identidad)
        if icono then avisosPorIcono[icono] = aviso end
    end
    for _, icono in ipairs(icons) do
        if icono.clave and not clavesVisibles[icono.clave] then DesvanecerIcono(icono.clave) end
    end
    -- Mantener los espacios hasta que terminen los desvanecimientos.
    if transicionesActivas > 0 and not modoDistribucion and not cambioModo then return end
    distribucionAnterior = modoDistribucion
    local cambioDistribucion = centrarPendiente
    for indice, aviso in ipairs(shows) do
        local identidad = aviso.clave or (tostring(aviso.tipId) .. ":" .. indice)
        local anterior = iconosPorClave[identidad]
        local datos = indices[aviso].fila
        if not anterior or anterior.identidad ~= identidad or anterior.filaAsignada ~= datos.id
            or anterior.orientacionFila ~= datos.orientacion then cambioDistribucion = true end
    end
    local posicionesPrevias = {}
    for _, icono in ipairs(icons) do
        if icono.identidad and icono:IsShown() and (icono:GetAlpha() > 0 or icono.inicioAparicion)
            and not (icono.sombra and icono.sombra.enTransicion) then
            local anterior = { inicioAparicion = icono.inicioAparicion }
            if cambioDistribucion or icono.desplazamiento then
                local x, y = icono:GetCenter()
                if x and y then anterior.x, anterior.y = x, y end
            end
            posicionesPrevias[icono.identidad] = anterior
        end
    end
    centrarPendiente = false
    local n = #shows
    if n == 0 and not Notice.ModoDistribucion() then
        for _, f in ipairs(icons) do
            f.clave, f.identidad = nil, nil
            f.blink = false
            f.desplazamiento = nil
            f.inicioAparicion = nil
            f:Hide()
            SincronizarClic(f)
        end
        for _, visual in pairs(filasVisuales) do visual.marco:Hide() end
        frame:Hide()
        PrepararAcciones(shows)
        return
    end
    for _, datos in ipairs(filas) do
        local size, gap = Notice.EstiloFila(datos)
        local visual = ObtenerFilaVisual(datos)
        local cantidad = Notice.ModoDistribucion() and datos.capacidad or math.max(1, #grupos[datos.id])
        local vertical = datos.orientacion == "vertical"
        visual.marco:SetSize(vertical and size or cantidad * size + (cantidad - 1) * gap,
            vertical and cantidad * size + (cantidad - 1) * gap or size)
        if not dragging then
            visual.marco:ClearAllPoints()
            visual.marco:SetPoint("CENTER", UIParent, "CENTER", datos.x, datos.y)
        end
        visual.marco:EnableMouse(ns.noticeUnlocked and true or false)
        visual.fondo:SetShown(ns.noticeUnlocked and true or false)
        visual.etiqueta:SetShown(ns.noticeUnlocked and true or false)
        visual.marco:SetShown(#grupos[datos.id] > 0 or Notice.ModoDistribucion())
        visual.marco:SetAlpha(Notice.OpacidadFila(datos))   -- (the edit handle ignores it and stays solid)
        if Notice.ActualizarSlotsEdicion then Notice.ActualizarSlotsEdicion(visual, datos, size, gap) end
    end
    for identificador, visual in pairs(filasVisuales) do
        if not configuradas[identificador] then visual.marco:Hide() end
    end
    for _, f in ipairs(icons) do
        local s = avisosPorIcono[f]
        if s then
            local distribucion = indices[s]
            local size, gap = Notice.EstiloFila(distribucion.fila)
            if Notice.ModoDistribucion() then distribucion.indice = posiciones[s.clave] and posiciones[s.clave].posicion or distribucion.indice end
            local fila = ObtenerFilaVisual(distribucion.fila).marco
            f:SetParent(fila)
            f.filaAsignada = distribucion.fila.id
            f.orientacionFila = distribucion.fila.orientacion
            f.clave = s.clave
            f.identidad = f.registro
            local anterior = posicionesPrevias[f.identidad]
            if anterior then
                f.inicioAparicion = anterior.inicioAparicion
            else
                f.inicioAparicion = GetTime()
            end
            f.desplazamiento = nil
            f:SetSize(size, size)
            f.slot:SetSize(size * 66 / 36, size * 66 / 36)
            f.resplandor:SetSize(size * 1.8, size * 1.8)
            local buffPendiente = not s.custom and s.kind == "missing"
            if buffPendiente then
                f.resplandor:SetVertexColor(1, 0.1, 0.1)
            else
                f.resplandor:SetVertexColor(1, 0.82, 0)
            end
            f.resplandor:SetShown(buffPendiente or s.kind == "active")
            f:ClearAllPoints()
            local vertical = distribucion.fila.orientacion == "vertical"
            local destinoX = vertical and 0 or (distribucion.indice - 1) * (size + gap)
            local destinoY = vertical and -(distribucion.indice - 1) * (size + gap) or 0
            ML.Tag(f, "draw")
            f:SetPoint("TOPLEFT", fila, "TOPLEFT", destinoX, destinoY)
            if InCombatLockdown() and f.posicionReservada then
                local escala = UIParent:GetEffectiveScale() / f:GetEffectiveScale()
                local centroX, centroY = UIParent:GetCenter()
                if ML.active then ML.Count("reserved-pos") end
                ML.Tag(f, "draw-reserved")
                f:ClearAllPoints()
                f:SetPoint("CENTER", UIParent, "CENTER", (f.posicionReservada.x - centroX) * escala,
                    (f.posicionReservada.y - centroY) * escala)
            elseif anterior and anterior.x and not dragging then
                local x, y = f:GetCenter()
                if x and y then
                    f.desplazamiento = { inicio = GetTime(), x = destinoX, y = destinoY,
                        deltaX = anterior.x - x, deltaY = anterior.y - y, fila = fila }
                    if ML.active then
                        ML.Count("slide-start")
                        ML.Note(("%s slide start: moves %.1f,%.1f to its place"):format(tostring(f.clave or f.identidad), anterior.x - x, anterior.y - y))
                    end
                    ML.Tag(f, "draw")
                    f:ClearAllPoints()
                    f:SetPoint("TOPLEFT", fila, "TOPLEFT", destinoX + anterior.x - x, destinoY + anterior.y - y)
                end
            end
            f.icon:SetTexture(s.icon)
            f.tipId = s.tipId
            f.tipItem = s.tipItem
            f.tooltipHabilitado = Notice.Opcion(s.clave, "noticeTooltip")
            f.margenClic = math.min(4, gap / 2)
            local contadorNativo = s.kind == "active" and s.duracionEfecto and not s.remaining
            if not contadorNativo then
                if f.duracionAplicada then f.relojEfecto:Clear() end
                f.duracionAplicada = nil
                f.relojEfecto:Hide()
            end
            -- while unlocked the icons are dragged, not clicked
            if not InCombatLockdown() then f.cast:EnableMouse(not ns.noticeUnlocked) end
            if s.custom then
                local enReutilizacion = s.kind == "expiring" or s.kind == "blocked"
                f.icon:SetDesaturated(enReutilizacion)
                if enReutilizacion then
                    f.icon:SetVertexColor(0.5, 0.5, 0.5)
                else
                    f.icon:SetVertexColor(1, 1, 1)
                end
                local segundos = s.remaining
                local mostrarSegundos = s.kind ~= "missing" and type(segundos) == "number"
                    and segundos > 0 and segundos ~= math.huge
                f.timer:SetText(mostrarSegundos and tostring(math.ceil(segundos)) or "")
                if s.kind == "active" and s.duracionEfecto and not mostrarSegundos
                    and f.relojEfecto.SetCooldownFromDurationObject then
                    if f.duracionAplicada ~= s.duracionEfecto then
                        local correcto = pcall(f.relojEfecto.SetCooldownFromDurationObject, f.relojEfecto, s.duracionEfecto)
                        f.duracionAplicada = correcto and s.duracionEfecto or nil
                    end
                    f.relojEfecto:SetShown(f.duracionAplicada ~= nil)
                end
                f.blink = false
                f:SetAlpha(1)
            elseif s.kind == "missing" then
                f.icon:SetDesaturated(true)
                f.icon:SetVertexColor(0.5, 0.5, 0.5)
                f.timer:SetText("")
                f.blink = true
            else
                f.icon:SetDesaturated(false)
                f.icon:SetVertexColor(1, 1, 1)
                f.timer:SetText(tostring(math.max(0, math.ceil(s.remaining))))
                f.blink = false
                f:SetAlpha(1)
            end
            f:Show()
            local minimo = BLINK_MIN_ALPHA
            local pulso = minimo + (1 - minimo) * (0.5 + 0.5 * math.cos(GetTime() * 2 * math.pi / BLINK_PERIOD))
            ActualizarOpacidad(f, GetTime(), pulso)
            if Notice.ModoDistribucion() and Notice.ActualizarSlotsEdicion then f:Hide() end
        else
            f.clave = nil
            f.identidad = nil
            f.desplazamiento = nil
            f.inicioAparicion = nil
            f.blink = false
            f:Hide()
        end
        SincronizarClic(f)
    end
    PrepararAcciones(shows)
end

-- All missing-buff icons blink together: one clock drives every icon, slowly
local animador = CreateFrame("Frame", nil, UIParent)
animador:SetScript("OnUpdate", function()
    -- opacity swings between BLINK_MIN_ALPHA and 1; the clock is read and the wave computed once
    local now = GetTime()
    local wave = 0.5 + 0.5 * math.cos(now * 2 * math.pi / BLINK_PERIOD)
    for _, f in ipairs(icons) do
        local low = BLINK_MIN_ALPHA
        local a = low + (1 - low) * wave
        local actualizarClic = false
        local movimiento = f.desplazamiento
        if movimiento then
            local progreso = math.min(1, (now - movimiento.inicio) / 0.25)
            local restante = (1 - progreso) ^ 3
            ML.Tag(f, "slide")
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", movimiento.fila, "TOPLEFT", movimiento.x + movimiento.deltaX * restante,
                movimiento.y + movimiento.deltaY * restante)
            if progreso == 1 then f.desplazamiento = nil end
            actualizarClic = true
        end
        if f.blink or f.inicioAparicion then
            ActualizarOpacidad(f, now, a)
            actualizarClic = true
        end
        if actualizarClic then SincronizarClic(f) else ActualizarBloqueo(f) end
    end
end)
ns.Envolver(animador, "OnUpdate", "animador")

---------------------------------------------------------------- the loop
local function QuietHere(clave)
    -- no reminders for a dead character, or in cities and inns when that is chosen
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    if Notice.Opcion(clave, "habilitada") == false then return true end
    local ocultarEn = Notice.Opcion(clave, "ocultarEn") or 1
    local enCombate = InCombatLockdown()
    if ocultarEn == 4 or (ocultarEn == 2 and enCombate) or (ocultarEn == 3 and not enCombate) then return true end
    if Notice.Opcion(clave, "noticeHideRested") and IsResting and IsResting() then return true end
    return false
end

-- The sound of the warnings belongs to the ROW: every buff that warns only reports to its row during a pass, and the row plays
-- ONE sound for all of them (see ProcesarSonidosFilas).
local avisosFila = {}   -- [row id] = { activos = { [key] = cycle }, nextSound, ultimoSonido, intervaloAviso }
local reunidos = {}     -- [row id] = { [key] = cycle, clave = the first key of the row that warns } while a pass runs

local function ActualizarAvisoBuff(clave, estado, ahora, tipo)
    if not tipo or not Notice.Opcion(clave, "expireSound") or QuietHere(clave) then return end
    local fila = Notice.FilaDelIcono(clave)
    local grupo = reunidos[fila.id]
    if not grupo then
        grupo = { clave = clave }
        reunidos[fila.id] = grupo
    end
    grupo[clave] = tipo == "missing" and "missing" or tostring(estado.exp)
end

-- one sound per row: when a buff of the row starts to warn, and again every repeat interval while any of them still does
local function ProcesarSonidosFilas(ahora)
    for id in pairs(avisosFila) do
        if not reunidos[id] then avisosFila[id] = nil end   -- nothing warns in that row any more
    end
    for id, grupo in pairs(reunidos) do
        local fila = avisosFila[id]
        if not fila then
            fila = { activos = {} }
            avisosFila[id] = fila
        end
        local activos, nuevo = {}, false
        for clave, ciclo in pairs(grupo) do
            if clave ~= "clave" then
                activos[clave] = ciclo
                if fila.activos[clave] ~= ciclo then nuevo = true end   -- a buff that starts to warn (or a new cycle of it)
            end
        end
        fila.activos = activos
        local clave = grupo.clave
        local intervalo = Notice.Opcion(clave, "expireRepeat") or 0
        if nuevo then fila.ultimoSonido, fila.intervaloAviso = nil, nil end   -- it plays now, once for all the new ones
        if fila.intervaloAviso ~= intervalo then
            fila.intervaloAviso = intervalo
            fila.nextSound = not fila.ultimoSonido and ahora
                or (intervalo > 0 and fila.ultimoSonido + intervalo or math.huge)
        end
        if ahora >= (fila.nextSound or 0) then
            ns.PlayAlert(true, Notice.Opcion(clave, "expireSoundChoice"))
            fila.ultimoSonido = ahora
            fila.nextSound = intervalo > 0 and ahora + intervalo or math.huge
        end
    end
    wipe(reunidos)
end

-- the "ready again" sound of an item or ability: never twice at the same time in the same row
local ultimoListoPorFila = {}
local function SonarListoFila(clave)
    local fila = Notice.FilaDelIcono(clave)
    local ahora = GetTime()
    if ultimoListoPorFila[fila.id] and ahora - ultimoListoPorFila[fila.id] < 1 then return end
    ultimoListoPorFila[fila.id] = ahora
    ns.PlayAlert(true, Notice.Opcion(clave, "expireSoundChoice"))
end

local function ActualizarEfecto(entrada, estado, ahora)
    local expiracion, aura = LeerEfectoRegistrado(entrada, estado)
    if entrada.item and aura and IsFood(aura) then estado.efectoSentado = true end
    if entrada.item and (entrada.efectoSentado or estado.efectoSentado) and InCombatLockdown() then
        expiracion, aura = false, nil
        estado.auraEvento = nil
        estado.esperaEfecto, estado.esperaConfirmacion = nil, nil
        if not estado.finReutilizacion then
            estado.usoConfirmado, estado.avisoPendiente = nil, false
            estado.disponible = true
        end
    end
    estado.lecturaEfecto = aura and "activo" or (expiracion == false and "ausente" or "restringido")
    if aura then
        local identificador = aura.auraInstanceID
        if not issecret(identificador) and type(identificador) == "number" then
            estado.auraEfecto = identificador
        end
        if C_UnitAuras.GetAuraDuration and estado.auraEfecto then
            local correcto, duracion = pcall(C_UnitAuras.GetAuraDuration, "player", estado.auraEfecto)
            if correcto then estado.duracionEfecto = duracion end
        end
        if expiracion ~= nil then
            estado.finEfecto = expiracion
        elseif not estado.finEfecto or estado.finEfecto <= ahora then
            estado.finEfecto = math.huge
        end
    elseif expiracion == false then
        estado.auraEfecto = nil
        estado.duracionEfecto = nil
        estado.finEfecto = nil
    end
    return estado.finEfecto and estado.finEfecto > ahora
end

local function ActualizarReutilizacion(entrada, estado, ahora, utilizable, efectoVisible)
    if not utilizable then return nil end
    local restante, deshabilitado = TiempoReutilizacion(entrada, ahora)
    estado.lecturaReutilizacion = deshabilitado and "deshabilitado" or (restante ~= nil and "legible" or "restringido")
    if restante == 0 and (efectoVisible or (estado.esperaConfirmacion and ahora < estado.esperaConfirmacion)) then
        restante = nil
    end
    if restante ~= nil then estado.bloqueoTemporal = nil end
    if type(restante) == "number" and restante > 0 then
        -- Atacar o lanzar otra habilidad puede bloquear objetos sin haberlos usado.
        -- Ese bloqueo no inicia un ciclo de reutilización ni un aviso de disponibilidad.
        if estado.disponible and not estado.usoConfirmado and not estado.finReutilizacion then
            estado.bloqueoTemporal = true
            return nil
        end
        estado.finReutilizacion = ahora + restante
        estado.avisoPendiente = estado.usoConfirmado == true
        estado.disponible = false
    elseif deshabilitado then
        estado.disponible = false
        estado.bloqueoTemporal = true
        restante = nil
    elseif restante == 0 then
        -- Una lectura confirmada también permite detectar reinicios de cooldown.
        estado.finReutilizacion = nil
    elseif estado.finReutilizacion then
        restante = math.max(0, estado.finReutilizacion - ahora)
    elseif restante == nil and estado.disponible and not efectoVisible then
        restante = 0
    end
    if restante == 0 and not efectoVisible then
        if estado.avisoPendiente and Notice.Opcion(entrada.key, "expireSound") and not QuietHere(entrada.key) then
            SonarListoFila(entrada.key)
        end
        estado.avisoPendiente = false
        estado.usoConfirmado = nil
        estado.finReutilizacion = nil
        estado.disponible = true
    end
    return restante
end

local function AvisoPersonalizado(entrada, estado, ahora, utilizable)
    local efectoVisible = ActualizarEfecto(entrada, estado, ahora)
    local restante = ActualizarReutilizacion(entrada, estado, ahora, utilizable, efectoVisible)
    local tipo, segundos
    if efectoVisible then
        tipo = "active"
        if estado.finEfecto ~= math.huge then segundos = estado.finEfecto - ahora end
    elseif utilizable and estado.esperaEfecto and ahora < estado.esperaEfecto then
        tipo = "pending"
    elseif utilizable and estado.bloqueoTemporal then
        tipo = "blocked"
    elseif restante and restante <= (Notice.Opcion(entrada.key, "expireSeconds") or 30) then
        tipo = restante > 0 and "expiring" or "missing"
        if restante > 0 then segundos = restante end
    end
    estado.tipoVisible = tipo
    if not tipo then return nil end
    return { kind = tipo, icon = entrada.icon, remaining = segundos,
        duracionEfecto = tipo == "active" and estado.duracionEfecto or nil,
        tipId = entrada.top, tipItem = entrada.tipItem,
        custom = true, clave = entrada.key }
end

function Notice.Refresh()
    if not db then return end
    if ML.active then ML.Count("refresh") end
    if ns.editorWoWActivo and not ns.editorWoWMostrar then
        ns.Vista("draw", "nothing: Edit Mode is on and its Buff Beacon box is off")
        Draw({})
        return
    end
    if Notice.ModoDistribucion() and not ns.testMode then
        local vistaPrevia = {}
        for _, entrada in ipairs(entries) do
            vistaPrevia[#vistaPrevia + 1] = { kind = "missing", icon = entrada.icon,
                tipId = entrada.top, tipItem = entrada.tipItem, custom = entrada.custom, clave = entrada.key }
        end
        ns.Vista("draw", ("layout preview of %d icons (real state not shown): unlocked=%s cursor=%s dragging=%s editMode=%s")
            :format(#vistaPrevia, tostring(ns.noticeUnlocked), tostring(ns.cursorActivo), tostring(ns.arrastreIconoActivo),
            tostring(ns.editorWoWActivo)))
        Draw(vistaPrevia)
        return
    end
    if ns.testMode then
        -- fake icons so the look and position can be tried without any missing buff
        ns.Vista("draw", "test icons")
        local first = entries[1]
        local icon = (first and first.icon) or SpellTexture(1243) or "Interface/Icons/INV_Misc_QuestionMark"
        local label = (first and first.label) or "Test"
        local left = 30 - (GetTime() % 30)
        Draw({
            { kind = "missing", icon = icon, label = label, tipId = first and first.top or 1243 },
            { kind = "expiring", icon = icon, remaining = left, tipId = first and first.top or 1243 },
        })
        return
    end
    if not db.noticeOn or #entries == 0 then
        ns.Vista("draw", ("nothing: reminders %s, %d tracked"):format(db.noticeOn and "on" or "off", #entries))
        Draw({})
        return
    end
    local now = GetTime()
    local shows = {}
    for _, e in ipairs(entries) do
        local st = state[e.key]
        local usable = true
        if e.item then
            local correcto, cantidad = pcall(C_Item.GetItemCount, e.item)
            if correcto and not issecret(cantidad) and type(cantidad) == "number" then
                usable = cantidad > 0
                st.tieneObjeto = usable
            else
                usable = st.tieneObjeto ~= false
            end
        end
        if e.custom then
            local aviso = AvisoPersonalizado(e, st, now, usable)
            if aviso then shows[#shows + 1] = aviso end
        elseif e.situacion and not EnSituacion(e.situacion) then
            -- out of the water a breathing buff is not missing: no icon and no sound
            st.tipoVisible = nil
        else
        -- (careful: "usable and ReadBuff(...) or nil" would turn a definite "not there" (false) into nil)
        local read, aura = LeerEfectoRegistrado(e, st)
        if aura and not issecret(aura.auraInstanceID) then st.auraEfecto = aura.auraInstanceID end
        -- El éxito puede llegar antes que UNIT_AURA. El margen respeta una retirada confirmada.
        if read == false and not st.auraRetirada and st.esperaAura and now < st.esperaAura then read = nil end
        if aura or read == false then st.esperaAura = nil end
        if read == false then st.auraEfecto = nil end
        if read == false then
            st.exp = 0
        elseif read ~= nil then
            st.exp = read
        elseif aura and (not st.exp or st.exp == 0) then
            -- La presencia del aura es suficiente para ocultar el aviso de faltante.
            st.exp = math.huge
        end
        local resumen = "lectura=" .. DatoDiagnostico(read) .. ",exp=" .. DatoDiagnostico(st.exp)
            .. ",aura=" .. DatoDiagnostico(st.auraEfecto) .. ",retirada=" .. DatoDiagnostico(st.auraRetirada)
            .. ",existe=" .. tostring(InstanciaExiste(st.auraEfecto)) .. ",combate=" .. tostring(InCombatLockdown()) .. ",restringido=" .. tostring(Restringido())
        if resumen ~= st.ultimoEstadoDiagnostico then
            st.ultimoEstadoDiagnostico = resumen
            RegistrarSeguimiento("ESTADO", e.top, nil, e.key .. ":" .. resumen)
        end
        -- (nil: keep what was known before)
        local umbralAviso = Notice.Opcion(e.key, "expireSeconds") or 30
        st.tipoVisible = nil
        -- Conservar el vencimiento conocido evita que una lectura restringida oculte el faltante.
        if st.exp == 0 or (st.exp and st.exp ~= math.huge and st.exp <= now) then
            st.tipoVisible = "missing"
            shows[#shows + 1] = { kind = "missing", icon = e.icon, label = e.label, tipId = e.top, tipItem = e.tipItem, custom = e.custom, clave = e.key }
        elseif st.exp and st.exp ~= math.huge then
            local remaining = st.exp - now
            if remaining > 0 and remaining <= umbralAviso then
                st.tipoVisible = "expiring"
                -- the countdown: numbers on the icon from the chosen time on
                if Notice.Opcion(e.key, "countdownOn") then
                    shows[#shows + 1] = { kind = "expiring", icon = e.icon, remaining = remaining, tipId = e.top, tipItem = e.tipItem, custom = e.custom, clave = e.key }
                end
            end
        end
        ActualizarAvisoBuff(e.key, st, now, st.tipoVisible)
        local avisoDiagnostico = (st.tipoVisible or "oculto") .. ":" .. tostring(umbralAviso)
        if avisoDiagnostico ~= st.ultimoAvisoDiagnostico then
            st.ultimoAvisoDiagnostico = avisoDiagnostico
            local restantes = st.exp and st.exp ~= math.huge and st.exp > 0 and st.exp - now or nil
            RegistrarSeguimiento("AVISO_BUFF", e.top, nil, e.key .. ":estado=" .. (st.tipoVisible or "oculto")
                .. ",umbral=" .. tostring(umbralAviso) .. ",restantes=" .. DatoDiagnostico(restantes))
        end
        end
    end
    ProcesarSonidosFilas(now)
    local visibles = {}
    local resumen, callados = {}, {}
    for _, aviso in ipairs(shows) do
        if not QuietHere(aviso.clave) then
            visibles[#visibles + 1] = aviso
            resumen[#resumen + 1] = tostring(aviso.clave) .. "=" .. tostring(aviso.kind)
        else
            local motivo = (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) and "dead"
                or Notice.Opcion(aviso.clave, "habilitada") == false and "row off"
                or (Notice.Opcion(aviso.clave, "noticeHideRested") and IsResting and IsResting()) and "resting"
                or ("hide rule " .. tostring(Notice.Opcion(aviso.clave, "ocultarEn")))
            callados[#callados + 1] = tostring(aviso.clave) .. "(" .. motivo .. ")"
        end
    end
    ns.Vista("draw", ("real state: %d shown [%s]%s"):format(#visibles, table.concat(resumen, " "),
        #callados > 0 and (" quiet here [" .. table.concat(callados, " ") .. "]") or ""))
    Draw(visibles)
end

function Notice.SetUnlocked(on, guardarEnEditor)
    ns.Vista("unlocked", ("%s (editMode=%s)"):format(tostring(on and true or false), tostring(ns.editorWoWActivo)))
    ns.noticeUnlocked = on and true or false
    if ns.editorWoWActivo then
        ns.editorWoWMostrar = ns.noticeUnlocked
        if guardarEnEditor ~= false then db.mostrarEnEditor = ns.noticeUnlocked end
        if Notice.RefrescarCasillaEditor then Notice.RefrescarCasillaEditor() end
    end
    if not ns.noticeUnlocked and Notice.CancelarArrastre then Notice.CancelarArrastre() end
    for _, visual in pairs(filasVisuales) do ActualizarCapaFila(visual) end
    Notice.Refresh()
end

function Notice.Init()
    Notice.Rebuild()
    for i = 1, 12 do Icon(i) end   -- secure buttons must be made out of combat
    C_Timer.After(4, Notice.Rebuild)
    C_Timer.NewTicker(0.5, function() ns.Medir("refresh (ticker)", Notice.Refresh) end)
    Notice.Refresh()
    RegistrarSeguimiento("INICIO", nil, nil, "Confirmación de buffs de clase")
    local lanzamientos = CreateFrame("Frame")
    local pendientes = {}
    lanzamientos:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
    lanzamientos:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    lanzamientos:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    lanzamientos:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    lanzamientos:RegisterUnitEvent("UNIT_AURA", "player")
    lanzamientos:SetScript("OnEvent", function(_, evento, _, datos, identificador, hechizoEnviado)
        if evento == "UNIT_AURA" then
            Notice.ProcesarAuras(datos)
            Notice.Refresh()
            local resumen = { "oculto=" .. tostring(issecret(datos) and true or false) }
            for _, entrada in ipairs(entries) do
                if not entrada.custom then
                    local estado = state[entrada.key]
                    resumen[#resumen + 1] = entrada.key .. ":exp=" .. DatoDiagnostico(estado.exp)
                        .. ",aura=" .. DatoDiagnostico(estado.auraEfecto)
                        .. ",retirada=" .. DatoDiagnostico(estado.auraRetirada)
                        .. ",existe=" .. tostring(InstanciaExiste(estado.auraEfecto))
                end
            end
            RegistrarSeguimiento(evento, nil, nil, table.concat(resumen, ";"))
            return
        end
        local enviado = evento == "UNIT_SPELLCAST_SENT"
        local hechizo, guia
        if enviado then hechizo, guia = hechizoEnviado, identificador
        else hechizo, guia = identificador, datos end
        local guiaPublica = not issecret(guia) and type(guia) == "string" and guia ~= ""
        local hechizoPublico = not issecret(hechizo) and type(hechizo) == "number"
        local auraLanzada = hechizoPublico and { spellId = hechizo, name = SpellName(hechizo) } or nil
        local objetivoPropio = false
        local coincidencias = {}
        if enviado then
            wipe(pendientes)
            if not issecret(datos) and type(datos) == "string" and UnitName then
                local nombre, reino = UnitName("player")
                if not issecret(nombre) and type(nombre) == "string" then
                    objetivoPropio = datos == nombre
                    if not objetivoPropio and not issecret(reino) and type(reino) == "string" then
                        objetivoPropio = datos == nombre .. "-" .. reino
                    end
                end
            end
        end
        for _, entrada in ipairs(entries) do
            local pendiente = pendientes[entrada.key]
            local mismaGuia = pendiente and guiaPublica and pendiente.guia == guia
            local coincide = auraLanzada and CoincideAura(entrada, auraLanzada)
            if enviado then
                if coincide and guiaPublica then
                    pendientes[entrada.key] = { guia = guia, propio = objetivoPropio }
                end
            elseif evento ~= "UNIT_SPELLCAST_SUCCEEDED" then
                if mismaGuia then pendientes[entrada.key] = nil end
            elseif coincide or mismaGuia then
                local estado = state[entrada.key]
                if entrada.custom then
                    estado.usoConfirmado = true
                    estado.disponible = false
                    estado.esperaConfirmacion = GetTime() + 1
                    estado.esperaEfecto = estado.esperaConfirmacion
                    -- the new effect is a new aura instance: the old one going away is not a loss
                    estado.auraEfecto = nil
                elseif entrada.soloPersonal or (mismaGuia and pendiente.propio) then
                    -- La aplicación está confirmada; la duración vendrá únicamente del aura.
                    estado.exp = math.huge
                    estado.esperaAura = GetTime() + 1
                    estado.auraRetirada = nil
                    estado.auraEvento = nil
                    -- a recast replaces the aura instance: in combat the new one cannot be read, and the old
                    -- one disappearing must not count as the buff coming off
                    estado.auraEfecto = nil
                end
                pendientes[entrada.key] = nil
                coincidencias[#coincidencias + 1] = entrada.key .. ":exp=" .. DatoDiagnostico(estado.exp)
            end
        end
        RegistrarSeguimiento(evento, hechizo, guia, "propio=" .. tostring(objetivoPropio) .. ";" .. table.concat(coincidencias, ";"))
        if evento == "UNIT_SPELLCAST_SUCCEEDED" then
            Notice.Refresh()
            C_Timer.After(0.1, Notice.Refresh)
        end
    end)
    ns.Envolver(lanzamientos, "OnEvent", "lanzamientos")
    if Notice.InicializarModoEdicion then Notice.InicializarModoEdicion() end
end
end

---------------------------------------------------------------- advanced buff settings
-- "Activar configuración avanzada": a window in the style of Blizzard's tracker settings
-- (sections with icon slots) where the tracked buffs are chosen: the class buffs can be
-- hidden or shown again, and spells (racials too), items and active buffs can be added
-- through a picker in the style of OPie's action list (categories on the left, a list on the
-- right, double click to choose).
do
local Notice = ns.Notice
local lib = _G.VPBUI
local config = { editorFilas = {}, cells = {}, plus = {}, catalogo = {} }   -- state shared with the rows page
local IniciarArrastreIcono, FinalizarArrastreIcono
local CELL, CELL_GAP = 38, 6
local FALLBACK = "Interface/Icons/INV_Misc_QuestionMark"

local function Tables()
    db.noticeCustom = db.noticeCustom or {}
    db.noticeHidden = db.noticeHidden or {}
end

local function Changed()
    Tables()
    Notice.Rebuild()
    Notice.Refresh()
    Notice.RefreshConfig()
end

local function ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then
        local ok, icon = pcall(C_Item.GetItemIconByID, id)
        if ok and icon then return icon end
    end
    return FALLBACK
end

local function ItemName(id)
    if C_Item and C_Item.GetItemNameByID then
        local ok, name = pcall(C_Item.GetItemNameByID, id)
        if ok and name then return name end
    end
end

---------------------------------------------------------------- what can be picked
local RACIALES_BASE = { 20589, 20572, 20594, 20549, 7744, 20577, 26297, 20580, 58984, 20600, 1259821 }

local function NombresRaciales()
    local nombres = {}
    for _, identificador in ipairs(RACIALES_BASE) do
        local nombre = Notice.SpellName(identificador)
        if nombre then nombres[nombre] = true end
    end
    return nombres
end

local function RegistroBuffsClase()
    local registro = { identificadores = {}, nombres = {} }
    for _, beneficio in ipairs(Notice.ClassList()) do
        for _, identificador in ipairs(beneficio.ids) do registro.identificadores[identificador] = beneficio end
        for _, identificador in ipairs(beneficio.ranks or {}) do registro.identificadores[identificador] = beneficio end
        for _, nombre in ipairs(beneficio.names) do registro.nombres[nombre] = beneficio end
    end
    return registro
end

local function ClasificarHechizo(identificador, nombre, subtitulo, indice, banco, nombresRaciales, registroBuffs)
    if identificador == 6603 or (C_SpellBook.IsAutoAttackSpellBookItem
        and C_SpellBook.IsAutoAttackSpellBookItem(indice, banco)) then return nil end
    local etiquetaRacial = RACIAL or "Racial"
    if nombresRaciales[nombre] or subtitulo == etiquetaRacial then return "racials" end
    local beneficio = registroBuffs.identificadores[identificador] or registroBuffs.nombres[nombre]
    if beneficio then return "class", beneficio end
    return "spells"
end

-- One entry per spell: the spellbook lists every rank on its own, so ranks are grouped by
-- name and only the highest one is kept.
local function SpellList(categoria)
    local byName = {}
    local categoriasPorId = {}
    local nombresRaciales = NombresRaciales()
    local registroBuffs = RegistroBuffsClase()
    pcall(function()
        if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo) then return end
        local bank = (Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local future = Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
        local spell = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info and not info.shouldHide and not info.offSpecID and not info.isGuild then
                local first, count = info.itemIndexOffset or 0, info.numSpellBookItems or 0
                for idx = first + 1, first + count do
                    local item = C_SpellBook.GetSpellBookItemInfo(idx, bank)
                    if item and item.spellID
                        and (future == nil or item.itemType ~= future)
                        and (spell == nil or item.itemType == spell) then
                        local passive = C_Spell and C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(item.spellID)
                        local name = Notice.SpellName(item.spellID)
                        if name and not passive and not item.isOffSpec then
                            local sub = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(item.spellID)
                            local grupo, familia = ClasificarHechizo(item.spellID, name, sub, idx, bank, nombresRaciales, registroBuffs)
                            categoriasPorId[item.spellID] = grupo
                            local rank = tonumber((sub or ""):match("%d+")) or 0
                            local key = familia and ("class:" .. familia.key) or name:lower()
                            local prioridad = familia and item.spellID == familia.top and math.huge or rank
                            local kept = byName[key]
                            if grupo and (not categoria or grupo == categoria) and (not kept or prioridad > kept.prioridad) then
                                byName[key] = { kind = "spell", category = grupo, id = item.spellID, name = name, rank = rank,
                                    prioridad = prioridad,
                                    sub = (sub and sub ~= "") and sub or L.PK_SPELL,
                                    icon = Notice.SpellTexture(item.spellID) or FALLBACK }
                            end
                        end
                    end
                end
            end
        end
    end)
    local list = {}
    for _, entry in pairs(byName) do list[#list + 1] = entry end
    table.sort(list, function(x, y) return x.name:lower() < y.name:lower() end)
    return list, categoriasPorId
end

local function ItemList()
    local list, seen = {}, {}
    local function consider(id)
        if not id or seen[id] then return end
        local ok, spellName = pcall(C_Item.GetItemSpell, id)
        if ok and spellName then
            seen[id] = true
            list[#list + 1] = { kind = "item", id = id, name = ItemName(id) or spellName, sub = L.PK_ITEM, icon = ItemIcon(id) }
        end
    end
    pcall(function()
        for bag = 0, (NUM_BAG_SLOTS or 4) + 1 do
            for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do consider(C_Container.GetContainerItemID(bag, slot)) end
        end
        consider(GetInventoryItemID("player", 13))
        consider(GetInventoryItemID("player", 14))
    end)
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
end

local CATEGORIES = {
    class = { label = function() return L.CFG_CLASS end, list = function() return SpellList("class") end },
    spells = { label = function() return L.CFG_SPELLS end, list = function() return SpellList("spells") end },
    racials = { label = function() return L.CFG_RACIALS end, list = function() return SpellList("racials") end },
    items = { label = function() return L.CFG_ITEMS end, list = ItemList },
}

local function AddCustom(entry, filaDestino, slotDestino, reemplazar)
    Tables()
    filaDestino = filaDestino or Notice.FilaActual().id
    if entry.category == "class" then
        local registro = RegistroBuffsClase()
        local beneficio = registro.identificadores[entry.id] or registro.nombres[entry.name]
        if beneficio then
            Notice.OcultarBuff(beneficio, false)
            Notice.MoverIcono(beneficio.key, filaDestino, slotDestino, reemplazar)
            for indice = #db.noticeCustom, 1, -1 do
                local agregado = db.noticeCustom[indice]
                if agregado.kind == entry.kind and agregado.id == entry.id then
                    table.remove(db.noticeCustom, indice)
                end
            end
            Changed()
            return beneficio.key
        end
    end
    local clave = entry.kind .. ":" .. entry.id
    Notice.MoverIcono(clave, filaDestino, slotDestino, reemplazar)
    for _, c in ipairs(db.noticeCustom) do
        if c.kind == entry.kind and c.id == entry.id then
            c.hidden = nil   -- already there: just make sure it is shown
            c.category = entry.category
            Changed()
            return clave
        end
    end
    db.noticeCustom[#db.noticeCustom + 1] = { kind = entry.kind, id = entry.id, category = entry.category }
    Changed()
    return clave
end

local function IdentificadorPublico(identificador)
    return not issecret(identificador) and type(identificador) == "number" and identificador > 0 and identificador % 1 == 0
end

local function LeerCursorNativo()
    if C_Cursor and C_Cursor.GetCursorItem and C_Item and C_Item.GetItemID then
        local correcto, ubicacion = pcall(C_Cursor.GetCursorItem)
        if correcto and not issecret(ubicacion) and ubicacion then
            local leido, identificador = pcall(C_Item.GetItemID, ubicacion)
            if leido and IdentificadorPublico(identificador) then return "item", identificador end
        end
    end
    if not GetCursorInfo then return nil end
    local correcto, tipo, dato, banco, hechizo = pcall(GetCursorInfo)
    if not correcto then return nil end
    if issecret(tipo) or (tipo ~= "item" and tipo ~= "spell") then return false end
    local identificador
    if tipo == "item" then identificador = dato else identificador = hechizo end
    if tipo == "spell" and not issecret(identificador) and identificador == nil
        and C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
        local bancoConsulta = banco
        if bancoConsulta == "spell" then bancoConsulta = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0 end
        local correcto, informacion = pcall(C_SpellBook.GetSpellBookItemInfo, dato, bancoConsulta)
        if correcto and not issecret(informacion) and informacion then identificador = informacion.spellID end
    end
    if IdentificadorPublico(identificador) then return tipo, identificador end
end

function Notice.ActualizarCursor()
    if not db then return end
    local tipo = LeerCursorNativo()
    local activo = db.noticeAdvanced and (tipo == "item" or tipo == "spell") or false
    if ns.cursorActivo ~= activo then
        ns.cursorActivo = activo
        Notice.Refresh()
    end
end

local vigilanteCursor = CreateFrame("Frame")
vigilanteCursor:RegisterEvent("CURSOR_CHANGED")
vigilanteCursor:SetScript("OnEvent", Notice.ActualizarCursor)

function Notice.RecibirCursor(identificadorFila, posicion)
    local filaDestino
    for _, fila in ipairs(Notice.Filas()) do if fila.id == identificadorFila then filaDestino = fila break end end
    if not filaDestino or issecret(posicion) or type(posicion) ~= "number"
        or posicion < 1 or posicion > filaDestino.capacidad or posicion % 1 ~= 0 then return false end
    local tipo, identificador = LeerCursorNativo()
    if tipo ~= "item" and tipo ~= "spell" then return false end
    local entrada
    if tipo == "item" then
        entrada = { kind = "item", id = identificador, name = ItemName(identificador), icon = ItemIcon(identificador) }
    else
        if identificador == 6603 then return false end
        local nombre = Notice.SpellName(identificador)
        if not nombre then return false end
        if C_Spell.IsSpellPassive then
            local correcto, pasivo = pcall(C_Spell.IsSpellPassive, identificador)
            if not correcto or issecret(pasivo) or pasivo then return false end
        end
        local registro = RegistroBuffsClase()
        local categoria = (registro.identificadores[identificador] or registro.nombres[nombre]) and "class"
            or (NombresRaciales()[nombre] and "racials" or "spells")
        entrada = { kind = "spell", category = categoria, id = identificador, name = nombre,
            icon = Notice.SpellTexture(identificador) or FALLBACK }
    end
    local clave = AddCustom(entrada, identificadorFila, posicion, true)
    if not clave then return false end
    ClearCursor()
    Notice.ActualizarCursor()
    Notice.Refresh()
    return true
end

---------------------------------------------------------------- picker page (OPie style list)
-- A hidden page of the settings window (Libs/VPBUI/Settings.lua): the list of spells, racials or items
-- you can add. Double click one to add it and go back.
local pickerState = { category = "spells", search = "", listado = {} }
local pickerUI = { rows = {} }

local function PickerRow(i)
    local row = pickerUI.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, pickerUI.frame)
    row:SetHeight(44)
    lib:Decorate(row, "surface", "border", 6)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = lib:Text(row, "text", 14)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 12, -1)
    row.name:SetPoint("RIGHT", row, "RIGHT", -12, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.sub = lib:Text(row, "muted", 11)
    row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
    row.sub:SetPoint("RIGHT", row, "RIGHT", -12, 0)
    row.sub:SetJustifyH("LEFT")
    row.sub:SetWordWrap(false)
    row:SetScript("OnDoubleClick", function(self)
        if not self.entry then return end
        AddCustom(self.entry)
        if ns.UIBack then ns.UIBack() end
    end)
    row:SetScript("OnEnter", function(self)
        self:SetKeys("surface", "acc2")
        if not self.entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.entry.kind == "item" then
            pcall(GameTooltip.SetItemByID, GameTooltip, self.entry.id)
        else
            pcall(GameTooltip.SetSpellByID, GameTooltip, self.entry.id)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self:SetKeys("surface", "border")
        GameTooltip_Hide()
    end)
    pickerUI.rows[i] = row
    return row
end

function Notice.RefreshPicker()
    if ns.RefreshUI then ns.RefreshUI() end
end

local function PickerLayout(P, width)
    local top = 78
    local shown = 0
    for _, entry in ipairs(pickerState.listado) do
        if pickerState.search == "" or entry.name:lower():find(pickerState.search, 1, true) then
            shown = shown + 1
            local row = PickerRow(shown)
            row.entry = entry
            row.icon:SetTexture(entry.icon)
            row.name:SetLabel(entry.name)
            row.sub:SetLabel(entry.sub or "")
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", P, "TOPLEFT", 0, -(top + (shown - 1) * 48))
            row:SetPoint("TOPRIGHT", P, "TOPRIGHT", 0, -(top + (shown - 1) * 48))
            row:Show()
        end
    end
    for i = shown + 1, #pickerUI.rows do pickerUI.rows[i]:Hide() end
    return top + shown * 48 + 10
end

Notice.PickerPage = {
    build = function(parent, win)
        local P = CreateFrame("Frame", nil, parent)
        pickerUI.frame = P
        pickerUI.search = lib:SearchBox(P, L.SEARCH, function(text)
            local q = (text or ""):lower()
            if q == pickerState.search then return end
            pickerState.search = q
            Notice.RefreshPicker()
        end)
        pickerUI.search:SetPoint("TOPLEFT", P, "TOPLEFT", 0, -4)
        pickerUI.search:SetPoint("TOPRIGHT", P, "TOPRIGHT", 0, -4)
        pickerUI.hint = lib:Text(P, "muted", 12)
        pickerUI.hint:SetPoint("TOPLEFT", P, "TOPLEFT", 2, -50)
        pickerUI.hint:SetLabel(L.PK_TITLE)
        return P, 10
    end,
    layout = PickerLayout,
    title = function()
        local categoria = CATEGORIES[pickerState.category]
        return categoria and categoria.label() or L.PK_TITLE
    end,
}

function Notice.OpenPicker(categoryKey)
    local categoria = CATEGORIES[categoryKey]
    if not categoria then return end
    pickerState.category = categoryKey
    pickerState.search = ""
    pickerState.listado = categoria.list()
    if pickerUI.search then pickerUI.search.edit:SetText("") end
    if ns.UIPush then ns.UIPush("picker") end
end

---------------------------------------------------------------- settings window (tracker style)---------------------------------------------------------------- settings window (tracker style)
local function Sections()
    Tables()
    local classShown, spells, items, raciales = {}, {}, {}, {}
    local _, categoriasActuales = SpellList()
    local registroBuffs = RegistroBuffsClase()
    local actualizarCategorias = false
    -- Las armaduras y otros rangos de un mismo beneficio usan su aviso predeterminado.
    for indice = #db.noticeCustom, 1, -1 do
        local agregado = db.noticeCustom[indice]
        local familia = agregado.kind == "spell" and registroBuffs.identificadores[agregado.id]
        if familia then
            if not agregado.hidden then Notice.OcultarBuff(familia, false) end
            local clave = agregado.kind .. ":" .. agregado.id
            if db.noticeAsignaciones[clave] and not db.noticeAsignaciones[familia.key] then
                db.noticeAsignaciones[familia.key] = db.noticeAsignaciones[clave]
            end
            db.noticeAsignaciones[clave] = nil
            table.remove(db.noticeCustom, indice)
            actualizarCategorias = true
        end
    end
    for _, e in ipairs(Notice.ClassList()) do
        local cell = { icon = e.icon, name = e.label, spell = e.top, clave = e.key, remove = nil,
            toggle = function() Notice.OcultarBuff(e, not Notice.BuffOculto(e)) end }
        if not Notice.BuffOculto(e) then classShown[#classShown + 1] = cell end
    end
    for index, c in ipairs(db.noticeCustom) do
        local categoria = c.kind == "spell" and categoriasActuales[c.id]
        if categoria and c.category ~= categoria then
            c.category = categoria
            actualizarCategorias = true
        end
        local cell
        if c.kind == "item" then
            cell = { icon = ItemIcon(c.id), name = ItemName(c.id) or ("item:" .. c.id), item = c.id }
        else
            cell = { icon = Notice.SpellTexture(c.id) or FALLBACK, name = Notice.SpellName(c.id) or ("spell:" .. c.id), spell = c.id }
        end
        cell.clave = c.kind .. ":" .. c.id
        cell.toggle = function() c.hidden = (not c.hidden) or nil end
        cell.remove = function() table.remove(db.noticeCustom, index) end
        if not c.hidden then
            if c.kind == "item" then items[#items + 1] = cell
            elseif c.category == "class" then classShown[#classShown + 1] = cell
            elseif c.category == "racials" then raciales[#raciales + 1] = cell
            else spells[#spells + 1] = cell end
        end
    end
    if actualizarCategorias then Notice.Rebuild() end
    local function OrdenarPorNombre(primero, segundo) return primero.name:lower() < segundo.name:lower() end
    table.sort(classShown, OrdenarPorNombre)
    table.sort(spells, OrdenarPorNombre)
    table.sort(raciales, OrdenarPorNombre)
    table.sort(items, OrdenarPorNombre)
    return {
        { label = L.CFG_CLASS, cells = classShown, plus = "class" },
        { label = L.CFG_SPELLS, cells = spells, plus = "spells" },
        { label = L.CFG_RACIALS, cells = raciales, plus = "racials" },
        { label = L.CFG_ITEMS, cells = items, plus = "items" },
    }
end

function Notice.QuitarIcono(clave, actualizar)
    if not clave then return false end
    for _, seccion in ipairs(Sections()) do
        for _, celda in ipairs(seccion.cells) do
            if celda.clave == clave then
                celda.toggle()
                if actualizar ~= false then Changed() end
                return true
            end
        end
    end
    return false
end

local function ActualizarControlesFilas()
    if config.moverFilas then config.moverFilas:SetLabel(L.ROWS_MOVE) end
end

local function ActualizarContenidoCelda(celda, icono)
    celda.icon:SetTexture(icono)
    celda.icon:SetShown(icono ~= nil)
    celda.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    celda.fondoVacio:SetShown(icono == nil and celda.fondoDisponible)
end

local function AjustarTamanoCelda(celda, tamano)
    celda:SetSize(tamano, tamano)
    celda.slot:SetSize(tamano * 66 / 36, tamano * 66 / 36)
    celda.fondoVacio:ClearAllPoints()
    local margen = tamano * 15 / 36
    celda.fondoVacio:SetPoint("TOPLEFT", celda, "TOPLEFT", -margen, margen)
    celda.fondoVacio:SetPoint("BOTTOMRIGHT", celda, "BOTTOMRIGHT", margen, -margen)
end

local function CrearCeldaVisual(padre, skin)
    local c = CreateFrame("Button", nil, padre)
    skin = skin and lib and true or false
    if skin then lib:Decorate(c, "inset", "line", 4) end
    c.icon = c:CreateTexture(nil, "ARTWORK")
    if skin then
        c.icon:SetPoint("TOPLEFT", 3, -3)
        c.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    else
        c.icon:SetAllPoints()
    end
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.fondoVacio = c:CreateTexture(nil, "BACKGROUND")
    c.slot = c:CreateTexture(nil, "OVERLAY")
    if skin then
        c.fondoDisponible = false   -- the frame itself is the empty slot
        c.fondoVacio:Hide()
        c.slot:Hide()
    else
        -- Fondo y proporciones del slot vacío nativo de la barra clásica.
        c.fondoDisponible = c.fondoVacio:SetTexture("Interface/Buttons/UI-Quickslot") ~= false
        c.fondoVacio:SetAlpha(0.4)
        c.fondoVacio:Hide()
        c.slot:SetTexture("Interface/Buttons/UI-Quickslot2")
        c.slot:SetPoint("CENTER", 0, -1)
    end
    c:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    c:RegisterForDrag("LeftButton")
    c:SetScript("OnDragStart", function(self) IniciarArrastreIcono(self) end)
    c:SetScript("OnDragStop", function() FinalizarArrastreIcono() end)
    AjustarTamanoCelda(c, CELL)
    return c
end

local function MostrarTooltipCelda(self)
    local cell = self.cell
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not cell then
        GameTooltip:SetText(L.ROWS_DROP, 1, 1, 1)
    else
        if cell.item then pcall(GameTooltip.SetItemByID, GameTooltip, cell.item)
        elseif cell.spell then pcall(GameTooltip.SetSpellByID, GameTooltip, cell.spell)
        else GameTooltip:SetText(cell.name, 1, 1, 1) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.ROW .. " " .. Notice.FilaDelIcono(cell.clave).id, 1, 0.82, 0)
        local moverFila = self.filaEditor and not self.enPanelAjustes and ns.noticeUnlocked
        GameTooltip:AddLine(moverFila and L.ROWS_MOVE or L.ROWS_DRAG_HELP, 0.6, 0.8, 1)
        if self.enPanelAjustes then
            GameTooltip:AddLine(L.ROWS_REMOVE_HELP, 0.6, 0.8, 1)
        elseif not self.filaEditor then
            GameTooltip:AddLine(L.CFG_HINT_TOGGLE, 0.6, 0.8, 1)
            GameTooltip:AddLine(L.CFG_HINT_REMOVE, 0.6, 0.8, 1)
        end
    end
    GameTooltip:Show()
end

local function ClicSlot(self, boton)
    if self.cancelarClic or (ns.noticeUnlocked and not self.enPanelAjustes) then return end
    if boton == "RightButton" then
        if self.enPanelAjustes and self.cell then Notice.QuitarIcono(self.cell.clave) end
        return
    end
    if Notice.RecibirCursor(self.filaEditor, self.indiceSlot) then return end
    db.noticeFilaActual = self.filaEditor
    ActualizarControlesFilas()
end

local arrastreIcono, vistaArrastre
local destinosPantalla = {}
IniciarArrastreIcono = function(origen)
    if arrastreIcono or not origen.cell or not origen.cell.clave then return end
    if not vistaArrastre then
        vistaArrastre = CrearCeldaVisual(UIParent, true)
        vistaArrastre:SetFrameStrata("TOOLTIP")
        vistaArrastre:SetFrameLevel(200)
        vistaArrastre:EnableMouse(false)
        vistaArrastre:SetScript("OnUpdate", function(self)
            if not arrastreIcono then return end
            if arrastreIcono.origen.arrastrando and InCombatLockdown() then
                FinalizarArrastreIcono(nil, true)
                return
            end
            local x, y = GetCursorPosition()
            local escala = UIParent:GetEffectiveScale()
            self:ClearAllPoints()
            self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / escala, y / escala)
        end)
    end
    arrastreIcono = { clave = origen.cell.clave, origen = origen, alfa = origen:GetAlpha() }
    ns.arrastreIconoActivo = true
    origen.cancelarClic = true
    origen:SetAlpha(0.4)
    AjustarTamanoCelda(vistaArrastre, origen:GetWidth())
    ActualizarContenidoCelda(vistaArrastre, origen.cell.icon)
    vistaArrastre:Show()
    local actualizar = vistaArrastre:GetScript("OnUpdate")
    if actualizar then actualizar(vistaArrastre) end
    GameTooltip:Hide()
    Notice.Refresh()
end

FinalizarArrastreIcono = function(destino, cancelar)
    if destino and ns.noticeUnlocked and not destino.enPanelAjustes then cancelar = true end
    if not arrastreIcono then
        if destino and not cancelar then return Notice.RecibirCursor(destino.filaEditor, destino.indiceSlot) end
        return
    end
    if not destino and not cancelar and not ns.noticeUnlocked then
        for _, slots in pairs(destinosPantalla) do
            for _, slot in ipairs(slots) do
                if slot:IsVisible() and slot:IsMouseOver() then destino = slot break end
            end
            if destino then break end
        end
    end
    if not destino and not cancelar and config then
        for _, editor in pairs(config.editorFilas or {}) do
            for _, slot in ipairs(editor.slots) do
                if slot:IsVisible() and slot:IsMouseOver() then destino = slot break end
            end
            if destino then break end
        end
    end
    local arrastre = arrastreIcono
    arrastreIcono = nil
    ns.arrastreIconoActivo = false
    arrastre.origen.arrastrando = nil
    vistaArrastre:Hide()
    arrastre.origen:SetAlpha(arrastre.alfa)
    C_Timer.After(0, function()
        arrastre.origen.cancelarClic = nil
        Notice.Refresh()
    end)
    if destino and destino.filaEditor and not cancelar then
        Notice.MoverIcono(arrastre.clave, destino.filaEditor, destino.indiceSlot)
    end
    Notice.Refresh()
    Notice.RefreshConfig()
end

function Notice.IniciarArrastrePantalla(icono)
    if ns.noticeUnlocked or not db.noticeAdvanced or InCombatLockdown() or not icono.clave or arrastreIcono then return end
    local celda = Notice.CatalogoIconos()[icono.clave]
    if not celda then return end
    -- Lanzar al soltar permite distinguir un clic de un arrastre sin usar la habilidad.
    icono.cell = celda
    icono.arrastrando = true
    icono.cast:SetAttribute("type1", nil)
    icono.accionAplicada = nil
    IniciarArrastreIcono(icono)
end

Notice.FinalizarArrastreIcono = FinalizarArrastreIcono
function Notice.CancelarArrastre() FinalizarArrastreIcono(nil, true) end

function Notice.ActualizarSlotsEdicion(visual, datos, tamano, espacio)
    visual.slotsEdicion = visual.slotsEdicion or {}
    destinosPantalla[datos.id] = visual.slotsEdicion
    if not Notice.ModoDistribucion() then
        for _, slot in ipairs(visual.slotsEdicion) do slot:Hide() end
        if visual.asa then visual.asa:Hide() end
        return
    end
    visual.asa:SetShown(ns.noticeUnlocked and true or false)
    local orden, catalogo = Notice.OrdenFila(datos), Notice.CatalogoIconos()
    for indice = 1, datos.capacidad do
        local slot = visual.slotsEdicion[indice]
        if not slot then
            slot = CrearCeldaVisual(visual.marco)
            slot:RegisterForClicks("LeftButtonUp")
            slot:SetScript("OnReceiveDrag", function(self) FinalizarArrastreIcono(self) end)
            slot:SetScript("OnClick", ClicSlot)
            slot:SetScript("OnEnter", MostrarTooltipCelda)
            slot:SetScript("OnLeave", GameTooltip_Hide)
            slot:SetScript("OnDragStart", function(self)
                if ns.noticeUnlocked then
                    self.moviendoFila = true
                    visual.marco:GetScript("OnDragStart")(visual.marco)
                elseif self.cell then IniciarArrastreIcono(self) end
            end)
            slot:SetScript("OnDragStop", function(self)
                if self.moviendoFila then
                    self.moviendoFila = nil
                    visual.marco:GetScript("OnDragStop")(visual.marco)
                else FinalizarArrastreIcono() end
            end)
            visual.slotsEdicion[indice] = slot
        end
        slot.filaEditor, slot.indiceSlot = datos.id, indice
        slot.cell = catalogo[orden[indice]]
        AjustarTamanoCelda(slot, tamano)
        ActualizarContenidoCelda(slot, slot.cell and slot.cell.icon or nil)
        slot:ClearAllPoints()
        local vertical = datos.orientacion == "vertical"
        slot:SetPoint("TOPLEFT", visual.marco, "TOPLEFT", vertical and 0 or (indice - 1) * (tamano + espacio),
            vertical and -(indice - 1) * (tamano + espacio) or 0)
        slot:Show()
    end
    for indice = datos.capacidad + 1, #visual.slotsEdicion do visual.slotsEdicion[indice]:Hide() end
end

---------------------------------------------------------------- rows and buffs page
-- A hidden page of the settings window (Libs/VPBUI/Settings.lua): the buffs you can track
-- ("available") and the rows with their slots. Drag an icon from the available ones to a slot,
-- or onto a row on the screen. Right click an available icon for its menu.
local rowsState = { groups = {}, cells = {}, plus = {}, editors = {} }
config.editorFilas = rowsState.editors

local function Cell(i)
    local c = rowsState.cells[i]
    if c then return c end
    c = CrearCeldaVisual(rowsState.frame, true)
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c:SetScript("OnClick", function(self, button)
        if self.cancelarClic then return end
        local cell = self.cell
        if not cell then return end
        if button == "RightButton" then
            MenuUtil.CreateContextMenu(self, function(_, menu)
                menu:CreateTitle(L.ROW)
                for _, datos in ipairs(Notice.Filas()) do
                    local identificador = datos.id
                    menu:CreateRadio(L.ROW .. " " .. identificador,
                        function() return Notice.FilaDelIcono(cell.clave).id == identificador end,
                        function() Notice.AsignarFila(cell.clave, identificador) Notice.Refresh() Notice.RefreshConfig() end)
                end
                if cell.remove then menu:CreateButton(L.CFG_REMOVE, function() cell.remove() Changed() end) end
            end)
        else
            cell.toggle()
            Changed()
        end
    end)
    c:SetScript("OnEnter", MostrarTooltipCelda)
    c:SetScript("OnLeave", GameTooltip_Hide)
    rowsState.cells[i] = c
    return c
end

local function Group(i)
    local g = rowsState.groups[i]
    if not g then
        g = lib:Section(rowsState.frame, "")
        rowsState.groups[i] = g
    end
    return g
end

local function PlusButton(i)
    local b = rowsState.plus[i]
    if b then return b end
    b = lib:Button(rowsState.frame, "", "normal", function() Notice.OpenPicker(b.category) end)
    b:SetSize(CELL, CELL)
    b:SetIcon("Plus", 16)
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.CFG_ADD, 1, 1, 1)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", GameTooltip_Hide)
    rowsState.plus[i] = b
    return b
end

-- options of one row: the same rows the settings pages use, reading and writing the row's own data
local function RowOptionDefs(editor)
    local function Fila() return editor.datos end
    local function Opt(t)
        t.get = function()
            local valor = Fila()[t.field]
            if valor == nil then valor = db[t.field] end
            if valor == nil then valor = t.default end
            return valor
        end
        t.set = function(valor) Fila()[t.field] = valor end
        t.height = 40
        return t
    end
    local function Elecciones(lista)
        return function()
            local opciones = {}
            for indice, texto in ipairs(lista) do opciones[indice] = { value = indice, label = texto } end
            return opciones
        end
    end
    local function Sonidos()
        local opciones = {}
        for indice = 1, ns.ALERT_COUNT do opciones[indice] = { value = indice, label = L["SND_" .. indice] } end
        return opciones
    end
    return {
        Opt { type = "toggle", field = "habilitada", default = true, label = L.ROW_ENABLED },
        Opt { type = "dropdown", field = "ocultarEn", default = 1, label = L.ROW_HIDE_IN, width = 260,
            options = Elecciones({ L.ROW_HIDE_NEVER, L.ROW_HIDE_COMBAT, L.ROW_HIDE_OUT_OF_COMBAT, L.ROW_HIDE_ALWAYS }) },
        Opt { type = "slider", field = "noticeSize", label = L.BUFF_SIZE, min = 16, max = 96, step = 1, fmt = plain },
        Opt { type = "slider", field = "noticeGap", label = L.NOTICE_GAP, min = 4, max = 40, step = 1, fmt = plain },
        Opt { type = "slider", field = "noticeAlpha", label = L.NOTICE_ALPHA, min = 10, max = 100, step = 5, fmt = pct,
            tip = L.NOTICE_ALPHA_TIP },
        Opt { type = "slider", field = "expireSeconds", label = L.EXPIRE_SECONDS, min = 5, max = 300, step = 5, fmt = secs,
            tip = L.EXPIRE_SECONDS_TIP },
        Opt { type = "toggle", field = "countdownOn", default = true, label = L.COUNTDOWN_ON, tip = L.COUNTDOWN_ON_TIP },
        Opt { type = "toggle", field = "noticeTooltip", default = false, label = L.NOTICE_TOOLTIP, tip = L.NOTICE_TOOLTIP_TIP },
        Opt { type = "toggle", field = "noticeHideRested", default = false, label = L.NOTICE_REST, tip = L.NOTICE_REST_TIP },
        Opt { type = "toggle", field = "expireSound", default = false, label = L.ROW_SOUND, tip = L.ROW_SOUND_TIP },
        Opt { type = "slider", field = "expireRepeat", label = L.EXPIRE_REPEAT, width = 360, min = 0, max = 30, step = 1,
            fmt = function(valor) return valor == 0 and L.ONCE or secs(valor) end, tip = L.EXPIRE_REPEAT_TIP },
        Opt { type = "dropdown", field = "expireSoundChoice", label = L.SOUND_CHOICE, width = 260, options = Sonidos, tip = L.SOUND_TEST,
            lead = function(padre)
                return ns.CrearBotonPruebaSonido(padre, function()
                    return Fila().expireSoundChoice or db.expireSoundChoice, Fila().expireRepeat or db.expireRepeat
                end)
            end },
    }
end

local function EnsureOptions(editor)
    if editor.optItems then return end
    editor.optItems = {}
    local ctx = {
        win = rowsState.win,
        db = function() return db end,
        get = function(opt) return opt.get() end,
        set = function(opt, valor)
            opt.set(valor)
            if opt.onChange then opt.onChange(valor) end
            Notice.Refresh()
        end,
    }
    for _, opt in ipairs(RowOptionDefs(editor)) do
        local item = lib:OptionRow(editor, opt, ctx)
        if opt.tip then
            item.f:EnableMouse(true)
            item.f:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(opt.label, 1, 1, 1)
                GameTooltip:AddLine(opt.tip, nil, nil, nil, true)
                GameTooltip:Show()
            end)
            item.f:SetScript("OnLeave", GameTooltip_Hide)
        end
        editor.optItems[#editor.optItems + 1] = item
    end
end

local function Editor(datos)
    local e = rowsState.editors[datos.id]
    if e then e.datos = datos return e end
    e = lib:Surface(rowsState.frame, "surface", "border")
    e.slots, e.datos = {}, datos
    e.titulo = lib:Text(e, "title", 15)
    e.titulo:SetPoint("TOPLEFT", 14, -16)
    local function Boton(texto, tipo, minimo, ancho, accion)
        local b = lib:Button(e, texto, tipo, function()
            accion()
            Notice.Refresh()
            Notice.RefreshConfig()
        end)
        b:SetHeight(28)
        b.minW = minimo
        b:SetLabel(texto)
        if ancho then b:SetWidth(ancho) end
        return b
    end
    e.quitar = Boton("x", "danger", 30, 30, function() Notice.EliminarFila(e.datos.id) end)
    e.quitar:SetPoint("TOPRIGHT", e, "TOPRIGHT", -10, -10)
    e.orientacion = Boton("", "normal", 110, nil, function()
        local fila = e.datos
        fila.orientacion = fila.orientacion == "vertical" and "horizontal" or "vertical"
    end)
    e.orientacion:SetPoint("RIGHT", e.quitar, "LEFT", -6, 0)
    e.ampliar = Boton("+", "normal", 30, 30, function() Notice.CambiarCapacidad(e.datos.id, 1) end)
    e.ampliar:SetPoint("RIGHT", e.orientacion, "LEFT", -6, 0)
    e.reducir = Boton("-", "normal", 30, 30, function() Notice.CambiarCapacidad(e.datos.id, -1) end)
    e.reducir:SetPoint("RIGHT", e.ampliar, "LEFT", -6, 0)
    e.ajustes = Boton("", "normal", 30, 30, function() e.abierto = not e.abierto end)
    e.ajustes:SetIcon("Gear", 15)
    e.ajustes:SetPoint("TOP", e.quitar, "BOTTOM", 0, -6)   -- under the X
    e.ajustes:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.ROW_SETTINGS, 1, 1, 1)
        GameTooltip:Show()
    end)
    e.ajustes:HookScript("OnLeave", GameTooltip_Hide)
    rowsState.editors[datos.id] = e
    return e
end

local function DrawEditors(F, width, y)
    if not rowsState.rowsHeader then
        rowsState.rowsHeader = lib:Section(F, L.ROWS_SECTION)
        rowsState.hint = lib:Text(F, "muted", 12)
        rowsState.hint:SetJustifyH("LEFT")
        rowsState.hint:SetWordWrap(true)
        rowsState.hint:SetLabel(L.ROWS_EDITOR_HINT)
    end
    local header = rowsState.rowsHeader
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -(y + 8))
    header:SetPoint("TOPRIGHT", F, "TOPRIGHT", 0, -(y + 8))
    header:Show()
    y = y + 8 + 34
    rowsState.hint:ClearAllPoints()
    rowsState.hint:SetPoint("TOPLEFT", F, "TOPLEFT", 2, -y)
    rowsState.hint:SetWidth(math.max(100, width - 4))
    rowsState.hint:Show()
    y = y + math.max(16, rowsState.hint:GetStringHeight()) + 12

    for _, editor in pairs(rowsState.editors) do editor:Hide() end
    local filas = Notice.Filas()
    for _, datos in ipairs(filas) do
        local orden = Notice.OrdenFila(datos)
        local e = Editor(datos)
        e:ClearAllPoints()
        e:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -y)
        e:SetPoint("TOPRIGHT", F, "TOPRIGHT", 0, -y)
        e.titulo:SetLabel(L.ROW .. " " .. datos.id)
        e.orientacion:SetLabel(datos.orientacion == "vertical" and L.VERTICAL or L.HORIZONTAL)
        e.quitar:SetEnabled(datos.id ~= filas[1].id)
        -- the right band (the gear sits under the X) stays free of slots
        local columnas = math.max(1, math.floor((width - 28 - 40 + CELL_GAP) / (CELL + CELL_GAP)))
        for indice = 1, datos.capacidad do
            local slot = e.slots[indice]
            if not slot then
                slot = CrearCeldaVisual(e, true)
                slot.enPanelAjustes = true
                slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                slot:SetScript("OnReceiveDrag", function(self) FinalizarArrastreIcono(self) end)
                slot:SetScript("OnEnter", MostrarTooltipCelda)
                slot:SetScript("OnLeave", GameTooltip_Hide)
                slot:SetScript("OnClick", ClicSlot)
                e.slots[indice] = slot
            end
            slot.filaEditor, slot.indiceSlot = datos.id, indice
            slot.cell = config.catalogo[orden[indice]]
            ActualizarContenidoCelda(slot, slot.cell and slot.cell.icon or nil)
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", e, "TOPLEFT", 14 + ((indice - 1) % columnas) * (CELL + CELL_GAP),
                -58 - math.floor((indice - 1) / columnas) * (CELL + CELL_GAP))
            slot:Show()
        end
        for indice = datos.capacidad + 1, #e.slots do e.slots[indice]:Hide() end
        local alto = 58 + math.ceil(datos.capacidad / columnas) * (CELL + CELL_GAP) + 10
        if e.abierto then
            EnsureOptions(e)
            for _, item in ipairs(e.optItems) do
                item.refresh()
                item.f:ClearAllPoints()
                item.f:SetPoint("TOPLEFT", e, "TOPLEFT", 14, -alto)
                item.f:SetPoint("TOPRIGHT", e, "TOPRIGHT", -14, -alto)
                item.f:Show()
                alto = alto + item.f:GetHeight()
            end
            alto = alto + 8
        elseif e.optItems then
            for _, item in ipairs(e.optItems) do item.f:Hide() end
        end
        e:SetHeight(alto)
        e:Show()
        y = y + alto + 10
    end

    if not rowsState.nuevaFila then
        rowsState.nuevaFila = lib:Button(F, L.ROWS_NEW, "primary", function()
            -- the new row is placed right away: the window closes and the Save / Cancel bar takes over
            if ns.EnterMoveMode then ns.EnterMoveMode(Notice.AgregarFila) end
        end)
        rowsState.nuevaFila:SetHeight(32)
        rowsState.nuevaFila.minW = 140
        rowsState.nuevaFila:SetLabel(L.ROWS_NEW)
        rowsState.moverFilas = lib:Button(F, "", "normal", function()
            if ns.EnterMoveMode then ns.EnterMoveMode() end
        end)
        rowsState.moverFilas:SetHeight(32)
        rowsState.moverFilas.minW = 190
        config.moverFilas = rowsState.moverFilas
        rowsState.restablecer = lib:Button(F, L.CFG_RESET, "danger", function()
            wipe(db.noticeCustom)
            wipe(db.noticeHidden)
            db.noticeFilas, db.noticeAsignaciones, db.noticeFilaActual = nil, nil, nil
            Notice.SetUnlocked(false)
            Changed()
        end)
        rowsState.restablecer:SetHeight(32)
        rowsState.restablecer.minW = 150
        rowsState.restablecer:SetLabel(L.CFG_RESET)
    end
    ActualizarControlesFilas()   -- sets the label (and width) of the move / lock button first
    -- the three buttons are centred as a group
    local huecos = 10
    local total = rowsState.nuevaFila:GetWidth() + rowsState.moverFilas:GetWidth() + rowsState.restablecer:GetWidth() + 2 * huecos
    local inicio = math.max(0, (width - total) / 2)
    y = y + 10
    rowsState.nuevaFila:ClearAllPoints()
    rowsState.nuevaFila:SetPoint("TOPLEFT", F, "TOPLEFT", inicio, -y)
    rowsState.moverFilas:ClearAllPoints()
    rowsState.moverFilas:SetPoint("LEFT", rowsState.nuevaFila, "RIGHT", huecos, 0)
    rowsState.restablecer:ClearAllPoints()
    rowsState.restablecer:SetPoint("LEFT", rowsState.moverFilas, "RIGHT", huecos, 0)
    return y + 42
end

local function RowsLayout(F, width)
    config.catalogo = {}
    local perRow = math.max(1, math.floor((width + CELL_GAP) / (CELL + CELL_GAP)))
    local y, cellIndex = 4, 0
    for si, sec in ipairs(Sections()) do
        local group = Group(si)
        group:ClearAllPoints()
        group:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -y)
        group:SetPoint("TOPRIGHT", F, "TOPRIGHT", 0, -y)
        group.text:SetLabel(sec.label)
        group:Show()
        y = y + 34
        local n = #sec.cells + (sec.plus and 1 or 0)
        for k, cell in ipairs(sec.cells) do
            config.catalogo[cell.clave] = cell
            cellIndex = cellIndex + 1
            local c = Cell(cellIndex)
            c.cell = cell
            ActualizarContenidoCelda(c, cell.icon)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", F, "TOPLEFT", ((k - 1) % perRow) * (CELL + CELL_GAP), -(y + math.floor((k - 1) / perRow) * (CELL + CELL_GAP)))
            c:Show()
        end
        local plus = PlusButton(si)
        if sec.plus then
            local k = #sec.cells + 1
            plus.category = sec.plus
            plus:ClearAllPoints()
            plus:SetPoint("TOPLEFT", F, "TOPLEFT", ((k - 1) % perRow) * (CELL + CELL_GAP), -(y + math.floor((k - 1) / perRow) * (CELL + CELL_GAP)))
            plus:Show()
        else
            plus:Hide()
        end
        y = y + math.max(1, math.ceil(math.max(n, 1) / perRow)) * (CELL + CELL_GAP) + 8
    end
    for i = cellIndex + 1, #rowsState.cells do rowsState.cells[i]:Hide() end
    return DrawEditors(F, width, y) + 10
end

Notice.RowsPage = {
    build = function(parent, win)
        rowsState.win = win
        rowsState.frame = CreateFrame("Frame", nil, parent)
        config.frame = rowsState.frame
        return rowsState.frame, 10
    end,
    layout = function(F, width)
        if width < 100 then return 10 end
        return RowsLayout(F, width)
    end,
}

-- the settings window of the addon (UI.lua) owns these views
function Notice.RefreshConfig()
    if ns.RefreshUI then ns.RefreshUI() end
end

function Notice.OpenConfig()
    if ns.OpenUI then ns.OpenUI("rows") end
end

function Notice.CloseConfig()
    if ns.CloseSubviews then ns.CloseSubviews() end
end
end

---------------------------------------------------------------- modo de edición de WoW
-- In WoW's Edit Mode a check box shows or hides the icons rows so they can be moved. The box lives in the panel shared
-- with the other addons of the same author (Libs/VPBEditPanel): one panel with a row for each one installed, or a panel
-- of its own when it is alone. Here the addon only says what its row does.
do
local Notice = ns.Notice
local movimientoAnterior, registrado

function Notice.RefrescarCasillaEditor()
    if VPBEditPanel then VPBEditPanel:Refresh("BuffBeacon") end
end

local function AplicarVistaEditor(mostrar)
    ns.Vista("edit mode box", ("apply %s: Edit Mode window shown=%s, our panel shown=%s")
        :format(tostring(mostrar), tostring(EditModeManagerFrame and EditModeManagerFrame:IsShown()),
        tostring(VPBEditPanel and VPBEditPanel.panel and VPBEditPanel.panel:IsShown())))
    if ns.editorWoWMostrar ~= mostrar or ns.noticeUnlocked ~= mostrar then Notice.SetUnlocked(mostrar, false) end
end

local function EntrarEditor()
    if not db or ns.editorWoWActivo then return end
    if InCombatLockdown() then
        ns.Vista("edit mode", "enter ignored: in combat")
        return
    end
    ns.Vista("edit mode", "enter")
    movimientoAnterior = ns.noticeUnlocked and true or false
    ns.editorWoWActivo = true
    if Notice.CancelarArrastre then Notice.CancelarArrastre() end
    if ns.RefrescarDistribucionParty then ns.RefrescarDistribucionParty() end
end

local function SalirEditor()
    if not ns.editorWoWActivo then return end
    ns.Vista("edit mode", "exit")
    ns.editorWoWActivo, ns.editorWoWMostrar = nil, nil
    Notice.SetUnlocked(movimientoAnterior or false)
    movimientoAnterior = nil
    if ns.RefrescarDistribucionParty then ns.RefrescarDistribucionParty() end
end

function Notice.InicializarModoEdicion()
    if registrado or not VPBEditPanel then return end
    registrado = true
    VPBEditPanel:Register("BuffBeacon", {
        title = "Buff Beacon", tip = L.EDIT_MODE_TIP, order = 1,
        get = function() return db.mostrarEnEditor ~= false end,
        set = function(valor) db.mostrarEnEditor = valor end,
        apply = AplicarVistaEditor,
        onEnter = EntrarEditor, onExit = SalirEditor,
    })
end
end

---------------------------------------------------------------- options panel
local function BuildPanel()
    panel = CreateFrame("Frame")
    panel.name = "Buff Beacon"
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(L.TITLE)
    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    sub:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(true)
    sub:SetText(L.SUBTITLE)

    -- Language: automatic (client language) or a fixed one. Applied by reloading the UI.
    local langLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    langLabel:SetText(L.LANGUAGE)
    local ldd = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    ldd:SetWidth(130)
    ldd:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -14)
    langLabel:ClearAllPoints()
    langLabel:SetPoint("RIGHT", ldd, "LEFT", -8, 0)
    local langChoices = { { code = false, name = L.LANG_AUTO } }
    for _, c in ipairs(ns.LANGS) do langChoices[#langChoices + 1] = c end
    ldd:SetupMenu(function(_, root)
        for _, c in ipairs(langChoices) do
            root:CreateRadio(c.name,
                function() return (db.lang or false) == c.code end,
                function()
                    if (db.lang or false) == c.code then return end
                    db.lang = c.code or nil
                    print("|cff33ff99Buff Beacon|r: " .. L.LANG_RELOAD)
                    ReloadUI()
                end)
        end
    end)

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -72)
    scroll:SetPoint("BOTTOMRIGHT", -36, 58)   -- room left for the reset button
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(560, 600)
    scroll:SetScrollChild(body)
    -- Scrollbar only when there is something to scroll
    local bar = scroll.ScrollBar or _G[scroll:GetName() and (scroll:GetName() .. "ScrollBar") or ""]
    local function UpdateBar()
        if not bar then return end
        bar:SetShown((scroll:GetVerticalScrollRange() or 0) > 0.5)
    end
    scroll:HookScript("OnScrollRangeChanged", UpdateBar)
    scroll:HookScript("OnShow", UpdateBar)
    scroll:HookScript("OnSizeChanged", function(_, w)
        if w and w > 0 then body:SetWidth(w) end
    end)

    local sections, open = {}, {}   -- categories start open
    local Refresh

    local function addSection(key, label)
        local sec = { key = key, rows = {} }
        open[key] = true
        sec.band = CreateFrame("Button", nil, body)
        sec.band:SetSize(BAND_W, HEADER_H)
        local bg = sec.band:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.35, 0.35, 0.35, 0.35)
        sec.band:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
        sec.band:SetScript("OnClick", function()
            open[key] = not open[key]
            Refresh()
        end)
        sec.label = sec.band:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        sec.label:SetPoint("LEFT", 14, 0)
        sec.label:SetText(label)
        sec.arrow = sec.band:CreateTexture(nil, "ARTWORK")
        sec.arrow:SetPoint("RIGHT", -10, 0)
        sections[#sections + 1] = sec
        return sec
    end

    -- A row holding one control (no background: only the category bands are gray)
    local function add(sec, widget, height)
        local row = { widget = widget, h = height or 30 }
        sec.rows[#sec.rows + 1] = row
        return widget
    end

    -- Fixed at the bottom right of the window (it does not scroll), taller than a normal button
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(240, 34)
    reset:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 14)
    reset:SetText(L.RESET)
    reset:SetScript("OnClick", function() ns.ResetDB() end)

    function Refresh()
        local y = -8
        for _, sec in ipairs(sections) do
            y = y - 4
            sec.band:ClearAllPoints()
            sec.band:SetPoint("TOPLEFT", 8, y)
            SetArrow(sec.arrow, open[sec.key])
            y = y - HEADER_H - 2
            for i, row in ipairs(sec.rows) do
                if open[sec.key] then
                    row.widget:ClearAllPoints()
                    row.widget:SetPoint("TOPLEFT", 24, y - ROW_PAD)
                    row.widget:Show()
                    y = y - row.h
                else
                    row.widget:Hide()
                end
            end
        end
        y = y - 10
        body:SetHeight(-y + 10)
    end

    ---- Missing buffs
    local notice = addSection("notice", L.SEC_NOTICE)
    add(notice, NewCheck(body, L.NOTICE_ON,
        function() return db.noticeOn end,
        function(v) db.noticeOn = v ns.RefreshAll() end, L.NOTICE_ON_TIP))
    local openAdv = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    openAdv:SetSize(220, 24)
    openAdv:SetText(L.NOTICE_OPEN)
    openAdv:SetScript("OnClick", function() ns.Notice.OpenConfig() end)
    add(notice, openAdv, 32)
    add(notice, NewCheck(body, L.NOTICE_REST,
        function() return db.noticeHideRested end,
        function(v) db.noticeHideRested = v ns.RefreshAll() end, L.NOTICE_REST_TIP))
    add(notice, NewSlider(body, L.SOUND_VOLUME, "soundVolume", 0, 100, 5, pct, L.SOUND_VOLUME_TIP))

    local perfiles = addSection("perfiles", L.SEC_PROFILES)
    local controlesPerfiles = ns.Perfiles.CrearPanel(body)
    controls[#controls + 1] = controlesPerfiles
    add(perfiles, controlesPerfiles, 156)

    ---- Test
    local test = addSection("test", L.SEC_TEST)
    open.test = false   -- collapsed by default
    add(test, NewCheck(body, L.TEST_MODE,
        function() return ns.testMode end,
        function(v) ns.SetTest(v) end, L.TEST_MODE_TIP))

    panel:SetScript("OnShow", function()
        for _, c in ipairs(controls) do c.refresh() end
        Refresh()
    end)
    panel:SetScript("OnHide", function()
        if ns.noticeUnlocked and ns.Notice then ns.Notice.SetUnlocked(false) end   -- locks again when closed
    end)
    ns.RefreshControls = function()
        for _, c in ipairs(controls) do c.refresh() end
        Refresh()
    end
    Refresh()

    local category = Settings.RegisterCanvasLayoutCategory(panel, "Buff Beacon")
    Settings.RegisterAddOnCategory(category)
    categoryID = category:GetID()
end

---------------------------------------------------------------- init
local CLAVES_SEGUIMIENTO = { "noticeCustom", "noticeHidden", "noticeFilas", "noticeAsignaciones", "noticeFilaActual" }

function ns.CapturarConfiguracion()
    local configuracion = {}
    for clave, predeterminado in pairs(DEFAULTS) do
        local valor = db[clave]
        if valor == nil then valor = predeterminado end
        configuracion[clave] = valor
    end
    for _, clave in ipairs(CLAVES_SEGUIMIENTO) do
        local valor = db[clave]
        configuracion[clave] = type(valor) == "table" and CopyTable(valor) or valor
    end
    return configuracion
end

function ns.AplicarConfiguracion(configuracion)
    if InCombatLockdown() then return false, L.PROFILE_COMBAT end
    StopPreview()
    if ns.Notice and ns.Notice.CancelarArrastre then ns.Notice.CancelarArrastre() end
    for clave, predeterminado in pairs(DEFAULTS) do
        local valor = configuracion[clave]
        if valor == nil then valor = predeterminado end
        db[clave] = valor
    end
    for _, clave in ipairs(CLAVES_SEGUIMIENTO) do
        local valor = configuracion[clave]
        db[clave] = type(valor) == "table" and CopyTable(valor) or valor
    end
    db.noticeCustom, db.noticeHidden = db.noticeCustom or {}, db.noticeHidden or {}
    db.noticeAdvanced = true
    db.noticeGap = math.max(4, db.noticeGap)
    db.perfilActivo = nil
    if not ns.editorWoWActivo then ns.noticeUnlocked = false end
    if ns.Notice then
        ns.Notice.Rebuild()
        if ns.Notice.RefreshConfig then ns.Notice.RefreshConfig() end
    end
    if ns.RefreshControls then ns.RefreshControls() end
    ns.RefreshAll()
    return true
end

function ns.ResetDB()
    local correcto, mensaje = ns.AplicarConfiguracion({})
    if correcto and ns.Notice then ns.Notice.CloseConfig() end
    if not correcto then print("|cff33ff99Buff Beacon|r: " .. mensaje) end
end

-- Recupera los ajustes anteriores sin modificar los datos guardados de BR.
local function CargarConfiguracionPersonaje()
    if type(BuffBeaconDB) ~= "table" or type(BuffBeaconPersonajeDB) ~= "table" then
        local cargar = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if cargar then pcall(cargar, "BuffReminder") end
    end
    if type(BuffBeaconDB) ~= "table" then
        BuffBeaconDB = type(BuffReminderDB) == "table" and CopyTable(BuffReminderDB) or {}
    end
    if type(BuffBeaconPersonajeDB) ~= "table" then
        BuffBeaconPersonajeDB = type(BuffReminderPersonajeDB) == "table" and CopyTable(BuffReminderPersonajeDB) or {}
    end
    return BuffBeaconPersonajeDB
end

local function Init()
    db = CargarConfiguracionPersonaje()
    ns.db = db
    db.noticeCustom = db.noticeCustom or {}   -- entries added in the advanced settings
    db.noticeHidden = db.noticeHidden or {}   -- class buffs hidden in the advanced settings
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    db.noticeAdvanced = true
    RestoreVolume()
    ns.SetLocale(db.lang)
    db.noticeGap = math.max(4, tonumber(db.noticeGap) or DEFAULTS.noticeGap)
    if ns.Perfiles then ns.Perfiles.Inicializar() end
    BuildPanel()
    if ns.Notice then ns.Notice.Init() end
    ns.RefreshAll()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:SetScript("OnEvent", function(_, event)
    if ML.active then ML.Count("event:" .. tostring(event)) end
    if event == "PLAYER_LOGIN" then
        Init()
    elseif not db then
        return
    elseif event == "SPELLS_CHANGED" then
        if ns.Notice then ns.Notice.Rebuild() end
        ns.RefreshAll()
    elseif event == "PLAYER_LOGOUT" then
        if ns.Perfiles then ns.Perfiles.GuardarPersonaje() end
        StopPreview()
    elseif ns.Notice then
        if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then ns.cambioCombate = GetTime() end
        ns.Notice.Refresh()
    end
end)
ns.Envolver(events, "OnEvent", "evento")

-- (view log) combat, the game's own Edit Mode signals and the actions of this addon that the game blocked
local vigilanteVista = CreateFrame("Frame")
for _, evento in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    vigilanteVista:RegisterEvent(evento)
end
vigilanteVista:SetScript("OnEvent", function(_, evento, addon, funcion)
    if evento == "PLAYER_REGEN_DISABLED" then ns.Vista("combat", "starts")
    elseif evento == "PLAYER_REGEN_ENABLED" then ns.Vista("combat", "ends")
    elseif addon == "BuffBeacon" then ns.Vista("blocked", evento .. " " .. tostring(funcion)) end
end)
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Enter", function() ns.Vista("game edit mode", "enter") end, vigilanteVista)
    EventRegistry:RegisterCallback("EditMode.Exit", function() ns.Vista("game edit mode", "exit") end, vigilanteVista)
end

SLASH_BUFFBEACON1 = "/bb"
SLASH_BUFFBEACON2 = "/buffbeacon"
SlashCmdList.BUFFBEACON = function(msg)
    if not db then return end
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local prefix = "|cff33ff99Buff Beacon|r: "
    if msg == "diag" or msg == "notice" then
        if ns.Notice then ns.Notice.Diagnose() end
    elseif msg:match("^movelog") then
        local arg = msg:match("^movelog%s*(.-)$")
        if arg == "" then
            if ML.active then ML.Off() else ML.On() end
            print(prefix .. "movement log " .. (ML.active and "on" or "off"))
        elseif arg == "chat" then
            print(prefix .. "movement log in the chat: " .. (ML.ToggleEcho() and "on" or "off"))
        elseif arg:match("^show") then
            ML.Show(tonumber(arg:match("show%s*(%d+)")) or 30)
        elseif arg == "stats" then
            ML.Stats()
        elseif arg == "clear" then
            ML.Clear()
        end
    elseif msg:match("^perf") then
        ns.Perf(prefix, msg:match("^perf%s*(%d*)$"))
    elseif msg == "test" then
        ns.SetTest(not ns.testMode)
        for _, c in ipairs(controls) do c.refresh() end
        print(prefix .. (ns.testMode and L.TEST_ON or L.TEST_OFF))
    elseif msg == "sound" then
        PlayAlert(true, db.expireSoundChoice)
    elseif msg == "reset" then
        ns.ResetDB()
        print(prefix .. L.RESET_DONE)
    elseif msg == "help" or msg == "?" then
        print(prefix .. L.USAGE)
    elseif ns.OpenUI then
        ns.OpenUI()   -- the window with the shared look
    elseif categoryID then
        Settings.OpenToCategory(categoryID)
    end
end
