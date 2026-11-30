-- VPBUI Settings: a settings window described as data, drawn with the VPBUI look.
--
-- An addon does not draw anything: it lists pages, sections and options, and the library
-- builds the window (sidebar + list + preview pane + footer), keeps the controls in sync
-- with the addon's saved table, and restyles everything when the look changes. Every addon
-- gets a different window, because the content is the addon's own; the design stays the same.
--
--   local win = VPBUI:SettingsWindow({
--       name    = "MyAddonWindow",
--       title   = "My Addon", version = "v1.0",
--       db      = function() return MyAddonDB end,     -- table (or function) the options read and write
--       styleStore = MyAddonDB,                         -- optional: the look is saved in styleStore.style
--       defaults = { theme = "blizzard", accent = "blizzard" },
--       search  = true,                                 -- search box in the sidebar
--       language = { label = "Idioma", get = f, set = f, options = { {value=, label=} } },
--       onChange = function(key, value) end,            -- after any option changed
--       pages = {
--           { key = "main", title = "Main", subtitle = "What this page is for",
--             info = { title = "Main", desc = "Shown in the side pane until an option is hovered." },
--             sections = {
--               { title = "Section", options = {
--                   { type = "toggle",   key = "enabled", label = "Enable", tip = "Longer explanation." },
--                   { type = "slider",   key = "size", label = "Size", min = 10, max = 40, step = 1, fmt = "%d px" },
--                   { type = "dropdown", key = "mode", label = "Mode", options = { {value="a", label="A"} } },
--                   { type = "button",   text = "Do it", kind = "primary", onClick = function(win) end },
--                   { type = "text",     text = "A note." },
--                   { type = "custom",   height = 60, build = function(parent, row, win) end },
--               } },
--             } },
--           { key = "free", title = "Free page", build = function(parent, win) return frame, height end },
--       },
--       preview = { build = function(pane, win) return { anchor = someFrame } end,   -- nil: no preview pane
--                   refresh = function(win) end },
--       onRefresh = function(win, db) end,               -- after every refresh (to update things the window does not own)
--       sidebar = function(side, win) end,               -- extra content at the bottom of the sidebar
--       footer  = function(footer, win) end,             -- left side of the footer (profiles, ...)
--       reset   = { label = "Restore defaults", onClick = function(win) end },
--       stylePanel = false,                              -- true: a panel to try looks (for development)
--   })
--   win:Toggle() / win:Show() / win:Hide() / win:Refresh() / win:SelectPage("key") / win:ShowInfo({title=, desc=})
--
-- Single-list windows: width / height, noSidebar = true, hideHead = true (no page title strip).
-- Option fields: key (read/write spec.db[key]) or get/set functions, label, tip (hover text),
-- show = function(db) -> bool (hides the row), onChange = function(value), info = {title=, desc=}.
-- dropdown: options (list or function), width, lead = function(parent) -> frame placed before it.
-- toggle: indent (pixels), label can be a function, trail = function(parent) -> widget at the end of the row.
-- button: text, kind, minW, center = true to centre it in the row, height for more room around it.
local lib = _G.VPBUI
local SMINOR = 5
if not lib then return end
if (lib.settingsMinor or 0) >= SMINOR then return end
lib.settingsMinor = SMINOR

-- one onRestyle for every window of every addon
lib.restyleHooks = lib.restyleHooks or {}
lib.onRestyle = function(T)
    for _, fn in ipairs(lib.restyleHooks) do fn(T) end
end

-- the look is shared by every window, so every addon that gave a styleStore saves it
lib.styleStores = lib.styleStores or {}
lib.onStyleChanged = function()
    for _, store in ipairs(lib.styleStores) do
        store.style = {}
        for k, v in pairs(lib.style) do store.style[k] = v end
    end
end

local LABEL_W = 170

---------------------------------------------------------------- style panel (development tool)
function lib:StylePanel(win)
    local f = win.frame
    local panel = lib:Surface(UIParent, "win", "line")
    panel:SetSize(284, 40 + 9 * 56 + 16)
    panel:SetPoint("TOPLEFT", f, "TOPRIGHT", 8, 0)
    panel:SetFrameStrata("HIGH")
    panel:SetToplevel(true)
    panel:EnableMouse(true)
    panel:Hide()
    local title = lib:Text(panel, "title", 16)
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetLabel("Estilo")
    local function opts(list) return function() return list end end
    local themes, accents = {}, {}
    for _, k in ipairs(lib.themeOrder) do themes[#themes + 1] = { value = k, label = lib.themes[k].label } end
    for _, k in ipairs(lib.accentOrder) do accents[#accents + 1] = { value = k, label = lib.accents[k].label } end
    local defs = {
        { "theme", "TEMA", opts(themes) },
        { "accent", "ACENTO", opts(accents) },
        { "density", "DENSIDAD", opts({ { value = "comoda", label = "Cómoda" }, { value = "compacta", label = "Compacta" } }) },
        { "radius", "ESQUINAS", opts({ { value = "recta", label = "Rectas" }, { value = "suave", label = "Suaves" }, { value = "redonda", label = "Redondas" } }) },
        { "rows", "FILAS", opts({ { value = "lista", label = "Lista" }, { value = "tarjetas", label = "Tarjetas" } }) },
        { "ctl", "CASILLAS", opts({ { value = "casilla", label = "Casilla" }, { value = "interruptor", label = "Interruptor" } }) },
        { "slider", "DESLIZADOR", opts({ { value = "rombo", label = "Rombo" }, { value = "circulo", label = "Círculo" },
            { value = "flechas", label = "Flechas de Blizzard" }, { value = "segmentos", label = "Segmentos" } }) },
        { "nav", "NAVEGACIÓN", opts({ { value = "lateral", label = "Lateral con texto" }, { value = "rail", label = "Barra de iconos" } }) },
        { "preview", "VISTA PREVIA", opts({ { value = "derecha", label = "A la derecha" }, { value = "oculta", label = "Oculta" } }) },
    }
    for i, def in ipairs(defs) do
        local cap = lib:Text(panel, "faint", 11)
        cap:SetPoint("TOPLEFT", 18, -46 - (i - 1) * 56)
        cap:SetLabel(def[2])
        local dd = lib:Dropdown(panel, 248, def[3], function() return lib.style[def[1]] end,
            function(v) lib:SetStyle(def[1], v) end)
        dd:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", 0, -4)
    end
    f:HookScript("OnShow", function() panel:Show() end)
    f:HookScript("OnHide", function() panel:Hide() end)
    return panel
end

---------------------------------------------------------------- one option row
-- ctx = { win =, db = function() -> table, get = function(opt), set = function(opt, value, item) }
-- Returns { f = row frame, refresh = function, search = text, isRow = bool }.
function lib:OptionRow(parent, opt, ctx)
    local win = ctx.win
    local function DB() return ctx.db and ctx.db() or {} end
    local function Get(o) return ctx.get(o) end
    local function Set(o, value, item) ctx.set(o, value, item) end
        local row = lib:Row(parent, opt.height)
        local inner = row.inner
        local item = { f = row, opt = opt, isRow = true }
        local labelText = type(opt.label) == "function" and opt.label() or opt.label
        row.info = opt.info or { title = labelText or opt.text or "", desc = opt.tip }
        item.search = ((labelText or opt.text or "") .. " " .. (opt.tip or "")):lower()
        local kind = opt.type or "toggle"

        local function Label(point, relative, rel, x)
            local fs = lib:Text(inner, "text")
            fs:SetPoint(point or "LEFT", relative or inner, rel or point or "LEFT", x or 0, 0)
            fs:SetLabel(opt.label or "")
            return fs
        end

        if kind == "toggle" then
            local ctl = lib:Toggle(inner, function() return Get(opt) and true or false end, function(v) Set(opt, v, item) end)
            ctl:SetPoint("LEFT", opt.indent or 0, 0)
            local fs = lib:Text(inner, "text")
            fs:SetPoint("LEFT", ctl, "RIGHT", 12, 0)
            fs:SetJustifyH("LEFT")
            -- label can be a function (text that changes with the state, like a "partial" marker)
            local function Label() return type(opt.label) == "function" and opt.label() or opt.label or "" end
            fs:SetLabel(Label())
            if opt.trail then   -- a widget at the end of the row (play button, expand arrow)
                local trail = opt.trail(inner, win)
                trail:SetPoint("RIGHT", inner, "RIGHT", 0, 0)
                fs:SetPoint("RIGHT", trail, "LEFT", -8, 0)
            end
            item.refresh = function() ctl:Refresh(false) fs:SetLabel(Label()) end
            item.refreshLabel = function() fs:SetLabel(Label()) end
        elseif kind == "slider" then
            Label()
            local fmt = opt.fmt
            if type(fmt) == "string" then
                local pattern = fmt
                fmt = function(v) return pattern:format(v) end
            end
            local ctl = lib:Slider(inner, opt.min or 0, opt.max or 100, opt.step or 1, fmt, function(v) Set(opt, v, item) end)
            if opt.width then
                local function AjustarAncho()
                    ctl:SetWidth(math.min(opt.width, math.max(0, inner:GetWidth() - LABEL_W)))
                end
                ctl:SetPoint("CENTER", inner, "CENTER", LABEL_W / 2, 0)
                inner:HookScript("OnSizeChanged", AjustarAncho)
                AjustarAncho()
            else
                ctl:SetPoint("LEFT", inner, "LEFT", LABEL_W, 0)
                ctl:SetPoint("RIGHT", inner, "RIGHT", 0, 0)
            end
            item.refresh = function() ctl:SetValue(tonumber(Get(opt)) or opt.min or 0) end
        elseif kind == "dropdown" then
            Label()
            local previo = opt.lead and opt.lead(inner, win)
            local function Options()
                local o = opt.options
                if type(o) == "function" then o = o() end
                return o or {}
            end
            local ctl = lib:Dropdown(inner, opt.width or 230, Options, function() return Get(opt) end, function(v) Set(opt, v, item) end)
            local anchoPrevio = previo and (previo:GetWidth() + 10) or 0
            ctl:SetPoint("CENTER", inner, "CENTER", anchoPrevio / 2, 0)
            if previo then previo:SetPoint("RIGHT", ctl, "LEFT", -10, 0) end
            item.refresh = function() ctl:Refresh() end
        elseif kind == "button" then
            local x = 0
            if opt.label then Label() x = LABEL_W end
            local ctl = lib:Button(inner, opt.text or opt.label or "", opt.kind or "normal", function()
                if opt.onClick then opt.onClick(win) end
            end)
            ctl:SetHeight(32)
            ctl.minW = opt.minW or 120
            ctl:SetLabel(opt.text or opt.label or "")
            if opt.center and not opt.label then ctl:SetPoint("CENTER", inner, "CENTER", 0, 0)
            else ctl:SetPoint("LEFT", inner, "LEFT", x, 0) end
            item.button = ctl
            item.refresh = function()
                if opt.enabled then ctl:SetEnabled(opt.enabled(DB()) and true or false) end
            end
        elseif kind == "text" then
            local fs = lib:Text(inner, "muted", 12)
            fs:SetPoint("LEFT", 0, 0)
            fs:SetPoint("RIGHT", 0, 0)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(true)
            fs:SetLabel(opt.text or "")
            item.isRow = false
            row.info = nil
        elseif kind == "custom" then
            if opt.build then opt.build(inner, row, win) end
        end
        if opt.height then row.baseH = opt.height end
        return item
end


---------------------------------------------------------------- the window
function lib:SettingsWindow(spec)
    local win = lib:Window(spec.name, spec.title, spec.version)
    local f = win.frame
    win.spec = spec
    if spec.width or spec.height then f:SetSize(spec.width or 1120, spec.height or 700) end
    win.noSide, win.hideHead = spec.noSidebar and true or false, spec.hideHead and true or false

    -- ---------------------------------------------------------- saved look and defaults
    if spec.styleStore then
        local store = spec.styleStore
        local known = false
        for _, s in ipairs(lib.styleStores) do if s == store then known = true end end
        if not known then lib.styleStores[#lib.styleStores + 1] = store end
        if type(store.style) == "table" then
            for k, v in pairs(store.style) do lib.style[k] = v end
        elseif spec.defaults then
            for k, v in pairs(spec.defaults) do lib.style[k] = v end
        end
    elseif spec.defaults and not lib.defaultsApplied then
        for k, v in pairs(spec.defaults) do lib.style[k] = v end
    end
    lib.defaultsApplied = true

    local function DB()
        local d = spec.db
        if type(d) == "function" then d = d() end
        return d or {}
    end
    local function Get(opt)
        if opt.get then return opt.get() end
        return DB()[opt.key]
    end

    win.noPreview = spec.preview == nil

    -- ---------------------------------------------------------- header: language
    if spec.language then
        local lang = spec.language
        local dd = lib:Dropdown(win.header, 130, function() return lang.options end, lang.get, lang.set)
        dd:SetPoint("RIGHT", win.close, "LEFT", -12, 0)
        win.langLabel:ClearAllPoints()
        win.langLabel:SetPoint("RIGHT", dd, "LEFT", -8, 0)
        win.langLabel:SetLabel(lang.label or "")
        win.language = dd
    else
        win.langLabel:Hide()
    end

    -- ---------------------------------------------------------- pages
    local content = win.listScroll.content
    local pages, navItems = {}, {}
    local current, query = 1, ""
    local LayoutAll, Refresh

    local function Set(opt, value, item)
        if opt.set then opt.set(value) else DB()[opt.key] = value end
        if opt.onChange then opt.onChange(value) end
        if spec.onChange then spec.onChange(opt.key, value) end
        Refresh(item)
    end

    local function AddOption(page, opt)
        local item = lib:OptionRow(page.frame, opt, { win = win, db = DB,
            get = Get, set = Set })
        page.items[#page.items + 1] = item
        page.options[#page.options + 1] = item
        if page.currentSection then page.currentSection.children[#page.currentSection.children + 1] = item end
        if item.isRow then page.rows[#page.rows + 1] = item.f end
        return item
    end

    for _, def in ipairs(spec.pages) do
        local page = { key = def.key, title = def.title, sub = def.subtitle or "", def = def,
            items = {}, options = {}, rows = {}, height = 10 }
        -- the pane under the preview explains the hovered option; a page only fills it when it has something to add
        page.info = def.info or { title = "", desc = "" }
        page.frame = CreateFrame("Frame", nil, content)
        page.frame:SetHeight(10)
        page.frame:Hide()
        if def.build then
            local frame, height = def.build(page.frame, win)
            frame:SetParent(page.frame)
            page.items[1] = { f = frame, height = height or 10, custom = true }
            page.count = def.count or 0
        else
            for index, section in ipairs(def.sections or {}) do
                local sec
                if section.title and section.title ~= "" then   -- a section without title has no header
                    sec = { f = lib:Section(page.frame, section.title), isSection = true, children = {}, gap = section.gap }
                    page.items[#page.items + 1] = sec
                end
                page.currentSection = sec
                for _, opt in ipairs(section.options or {}) do AddOption(page, opt) end
                page.currentSection = nil
            end
            local n = 0
            for _, it in ipairs(page.options) do if it.isRow then n = n + 1 end end
            page.count = def.count or n
        end
        pages[#pages + 1] = page
    end

    -- ---------------------------------------------------------- layout
    local function Visible(item)
        if item.isSection or item.custom then return true end
        local opt = item.opt
        if opt.show and not opt.show(DB()) then return false end
        if query ~= "" and not (item.search and item.search:find(query, 1, true)) then return false end
        return true
    end

    local function LayoutPage(page)
        local T = lib.T or lib:Tokens()
        local cards = T.s.rows == "tarjetas"
        local y, shown = 0, 0
        for _, it in ipairs(page.items) do if it.isSection then it.placed = false it.f:Hide() end end
        local section
        local function Place(it, gap)
            it.f:ClearAllPoints()
            it.f:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, -(y + gap))
            it.f:SetPoint("TOPRIGHT", page.frame, "TOPRIGHT", 0, -(y + gap))
            it.f:Show()
            y = y + gap + (it.height or it.f:GetHeight())
        end
        for _, it in ipairs(page.items) do
            if it.isSection then
                section = it
            elseif it.custom then
                if query == "" then
                    -- a custom page can draw itself again for the width it has now
                    if page.def.layout then it.height = page.def.layout(it.f, page.frame:GetWidth() or 0, win) or it.height end
                    it.f:SetHeight(it.height)
                    Place(it, 0)
                    shown = shown + 1
                else
                    it.f:Hide()
                end
            elseif Visible(it) then
                if section and not section.placed then
                    Place(section, section.gap or (y == 0 and 6 or 14))
                    section.placed = true
                end
                Place(it, 0)
                if it.isRow and cards then y = y + 6 end
                shown = shown + 1
            else
                it.f:Hide()
            end
        end
        page.height = y + 10
        return page.height, shown
    end

    function LayoutAll()
        local y = 0
        if query ~= "" then
            for _, page in ipairs(pages) do
                local h, shown = 0, 0
                if not page.def.hidden then h, shown = LayoutPage(page) end
                if shown > 0 then
                    page.frame:ClearAllPoints()
                    page.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
                    page.frame:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
                    page.frame:SetHeight(h)
                    page.frame:Show()
                    y = y + h + 4
                else
                    page.frame:Hide()
                end
            end
        else
            for index, page in ipairs(pages) do
                if index == current then
                    local h = LayoutPage(page)
                    page.frame:ClearAllPoints()
                    page.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
                    page.frame:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
                    page.frame:SetHeight(h)
                    page.frame:Show()
                    y = h
                else
                    page.frame:Hide()
                end
            end
        end
        content:SetHeight(math.max(y, 10))
    end

    -- ---------------------------------------------------------- navigation
    local history = {}
    local function PageTitle(page)
        local title = page.title
        if type(title) == "function" then title = title() end
        return title or ""
    end
    local function ResolveIndex(which)
        if type(which) == "string" then
            for i, p in ipairs(pages) do if p.key == which then return i end end
            return nil
        end
        return which
    end
    local function MarkNav()
        local target = current
        if pages[current] and pages[current].def.hidden then target = history[1] or current end
        for _, n in ipairs(navItems) do n:SetActive(n.pageIndex == target) end
    end

    local function LayoutNav()
        local y = 0
        for _, n in ipairs(navItems) do
            n:ClearAllPoints()
            n:SetPoint("TOPLEFT", win.nav, "TOPLEFT", 0, -y)
            n:SetPoint("TOPRIGHT", win.nav, "TOPRIGHT", 0, -y)
            y = y + n:GetHeight() + 3
        end
    end

    local search
    function win:ShowInfo(info)
        if not info then return end
        if self.infoTitle then
            self.infoTitle:SetLabel(info.title or "")
            self.infoDesc:SetLabel(info.desc or "")
        end
    end

    function win:SelectPage(which, keepHistory)
        local index = ResolveIndex(which)
        if not index or not pages[index] then return end
        if not keepHistory then wipe(history) end
        current = index
        if search and (search.edit:GetText() or "") ~= "" then
            search.edit:SetText("")   -- clearing the box runs the search handler, which lays everything out
        end
        query = ""
        self.pageKey = pages[index].key
        -- a page can ask for the full width (no preview pane)
        win.noPreview = (spec.preview == nil) or (pages[index].def.hidePreview and true or false)
        win:Layout()
        if pages[index].def.onShow then pages[index].def.onShow(win) end
        LayoutAll()
        win.listScroll:SetVerticalScroll(0)
        MarkNav()
        win.back:SetShown(#history > 0)
        win:Layout()
        win.h1:SetLabel(PageTitle(pages[index]))
        win.sub:SetLabel(pages[index].sub or "")
        win:ShowInfo(pages[index].info)
        Refresh()
    end

    for i, page in ipairs(pages) do
        if not page.def.hidden then
            local n = lib:NavItem(win.nav, PageTitle(page), page.count, function() win:SelectPage(i) end)
            n.pageIndex = i
            navItems[#navItems + 1] = n
        end
    end

    -- sub-views (hidden pages) open on top of the page you were on, with a back button
    win.back = lib:Button(win.listHead, spec.backLabel or "Back", "normal", function() win:Back() end)
    win.back:SetHeight(30)
    win.back.minW = 100
    win.back:SetLabel(spec.backLabel or "Back")
    win.back:SetWidth(win.back:GetWidth() + 26)
    win.back:SetPoint("BOTTOMLEFT", win.listHead, "BOTTOMLEFT", 28, 12)
    win.back.arrow = lib:Icon(win.back, "Chevron", 12)
    win.back.arrow:SetRotation(math.rad(-90))
    win.back.arrow:SetPoint("LEFT", 12, 0)
    lib:Reg(win.back.arrow, function(self, T) self:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 1) end)
    win.back.text:ClearAllPoints()
    win.back.text:SetPoint("CENTER", 8, 0)
    win.back:Hide()
    -- the window lays its title out at the left edge; with a sub-view open it goes after the back button
    win.onLayout = function(T)
        win.back:ClearAllPoints()
        win.back:SetPoint("BOTTOMLEFT", win.listHead, "BOTTOMLEFT", T.pad, 12)
        if win.back:IsShown() then
            win.h1:ClearAllPoints()
            win.h1:SetPoint("BOTTOMLEFT", win.back, "BOTTOMRIGHT", 18, 0)
        end
    end
    function win:Push(which)
        local index = ResolveIndex(which)
        if not index or not pages[index] or index == current then return end
        history[#history + 1] = current
        win:SelectPage(index, true)
    end
    function win:Back()
        local previous = table.remove(history)
        if previous then win:SelectPage(previous, true) end
    end
    function win:BackToRoot()
        local first = history[1]
        wipe(history)
        if first then win:SelectPage(first, true) end
    end
    function win:InSubview() return #history > 0 end

    if spec.search and not spec.noSidebar then
        search = lib:SearchBox(win.side, spec.searchPlaceholder or "Buscar", function(text)
            local q = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            if q == query then return end
            query = q
            if q ~= "" then
                for _, n in ipairs(navItems) do n:SetActive(false) end
                win.back:Hide()
                win:Layout()
                win.h1:SetLabel(spec.searchTitle or "Resultados")
                win.sub:SetLabel("")
            else
                MarkNav()
                win.back:SetShown(#history > 0)
                win:Layout()
                win.h1:SetLabel(PageTitle(pages[current]))
                win.sub:SetLabel(pages[current].sub or "")
            end
            LayoutAll()
            win.listScroll:SetVerticalScroll(0)
        end)
        search:SetPoint("TOPLEFT", win.side, "TOPLEFT", 12, -14)
        search:SetPoint("TOPRIGHT", win.side, "TOPRIGHT", -12, -14)
        win.search = search
    end

    -- ---------------------------------------------------------- preview pane and info text
    if spec.preview then
        local pane = win.previewPane
        local caption = lib:Text(pane, "faint", 11)
        caption:SetPoint("TOPLEFT", 18, -18)
        caption:SetLabel(spec.previewTitle or "VISTA PREVIA")
        local result = spec.preview.build and spec.preview.build(pane, win) or {}
        win.infoTitle = lib:Text(pane, "title", 16)
        if result.anchor then win.infoTitle:SetPoint("TOPLEFT", result.anchor, "BOTTOMLEFT", 0, -18)
        else win.infoTitle:SetPoint("TOPLEFT", 18, -42) end
        win.infoDesc = lib:Text(pane, "muted", 13)
        win.infoDesc:SetPoint("TOPLEFT", win.infoTitle, "BOTTOMLEFT", 0, -8)
        win.infoDesc:SetWidth(268)
        win.infoDesc:SetJustifyH("LEFT")
        win.infoDesc:SetWordWrap(true)
        win.previewResult = result
    end

    -- ---------------------------------------------------------- sidebar, footer
    if spec.sidebar then spec.sidebar(win.side, win) end
    if spec.footer then spec.footer(win.footer, win) end
    if spec.reset then
        local reset = lib:Button(win.footer, spec.reset.label or "", "primary", function()
            if spec.reset.onClick then spec.reset.onClick(win) end
            Refresh()
        end)
        reset:SetHeight(34)
        reset.minW = 200
        reset:SetLabel(spec.reset.label or "")
        reset:SetPoint("RIGHT", win.footer, "RIGHT", -22, 0)
        win.resetButton = reset
    end

    -- ---------------------------------------------------------- refresh: values, rows that show or hide, preview
    function Refresh(skip)
        for _, page in ipairs(pages) do
            for _, it in ipairs(page.options) do
                if it.refresh and it ~= skip then it.refresh()
                elseif it == skip and it.refreshLabel then it.refreshLabel() end
            end
        end
        LayoutAll()
        if spec.preview and spec.preview.refresh then spec.preview.refresh(win, DB()) end
        if spec.onRefresh then spec.onRefresh(win, DB()) end
    end
    win.Refresh = function(_, skip) Refresh(skip) end

    -- ---------------------------------------------------------- hover: description of the option under the mouse
    local last
    local hover = CreateFrame("Frame", nil, f)
    hover:SetScript("OnUpdate", function()
        local hot
        if win.listScroll:IsMouseOver() then
            for _, page in ipairs(pages) do
                if page.frame:IsShown() then
                    for _, r in ipairs(page.rows) do
                        if r:IsShown() and r:IsMouseOver() then hot = r break end
                    end
                end
                if hot then break end
            end
        end
        if hot == last then return end
        if last then last:SetHot(false) end
        if hot then hot:SetHot(true) end
        if win.noPreview then
            if hot and hot.info and hot.info.desc then
                GameTooltip:SetOwner(hot, "ANCHOR_BOTTOMRIGHT", -20, 10)
                GameTooltip:SetText(hot.info.title or "", 1, 1, 1)
                GameTooltip:AddLine(hot.info.desc, nil, nil, nil, true)
                GameTooltip:Show()
            else
                GameTooltip:Hide()
            end
        else
            win:ShowInfo(hot and hot.info or pages[current].info)
        end
        last = hot
    end)

    -- ---------------------------------------------------------- whole-window API
    content:HookScript("OnSizeChanged", function() if f:IsShown() then LayoutAll() end end)
    function win:Toggle() f:SetShown(not f:IsShown()) end
    function win:Show() f:Show() end
    function win:Hide() f:Hide() end
    function win:IsShown() return f:IsShown() end
    f:HookScript("OnShow", function() Refresh() end)

    lib.restyleHooks[#lib.restyleHooks + 1] = function(T)
        LayoutNav()
        LayoutAll()
        if spec.preview and spec.preview.refresh then spec.preview.refresh(win, DB()) end
    end

    if spec.stylePanel then win.stylePanel = lib:StylePanel(win) end

    win:SelectPage(spec.startPage or 1)
    lib:Restyle()
    return win
end
