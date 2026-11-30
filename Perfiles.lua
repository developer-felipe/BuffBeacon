local _, ns = ...
local L = ns.L
local Perfiles = {}
ns.Perfiles = Perfiles

local function NombrePersonaje()
    local correcto, nombre = pcall(UnitName, "player")
    if correcto and not (issecretvalue and issecretvalue(nombre)) and type(nombre) == "string" and nombre ~= "" then return nombre end
    return UNKNOWNOBJECT or "Personaje"
end

local function Biblioteca()
    if type(ns.db.perfiles) ~= "table" then ns.db.perfiles = {} end
    return ns.db.perfiles
end

local function CatalogoCompartido()
    if type(BuffBeaconDB) ~= "table" then BuffBeaconDB = { migracionPersonajeRealizada = true } end
    if type(BuffBeaconDB.perfilesCompartidos) ~= "table" then BuffBeaconDB.perfilesCompartidos = {} end
    return BuffBeaconDB.perfilesCompartidos
end

local function Propietario()
    local reino = ""
    if GetRealmName then
        local correcto, valor = pcall(GetRealmName)
        if correcto and not (issecretvalue and issecretvalue(valor)) and type(valor) == "string" then reino = valor end
    end
    local _, clase = UnitClass("player")
    return NombrePersonaje() .. "@" .. reino .. ":" .. clase
end

local function PublicarPerfiles()
    local catalogo, propietario = CatalogoCompartido(), Propietario()
    for clave, perfil in pairs(Biblioteca()) do
        if type(perfil) == "table" then
            catalogo[propietario .. "/" .. clave] = { perfil = CopyTable(perfil), propietario = propietario, personaje = NombrePersonaje() }
        end
    end
end

local function PerfilPersonaje()
    local biblioteca = Biblioteca()
    local nombre = NombrePersonaje()
    local clave = ns.db.clavePerfilPersonaje
    if not clave or type(biblioteca[clave]) ~= "table" then
        for identificador, perfil in pairs(biblioteca) do
            if type(perfil) == "table" and perfil.nombre == nombre then clave = identificador break end
        end
    end
    if not clave or type(biblioteca[clave]) ~= "table" then
        clave = "personaje"
        local _, clase = UnitClass("player")
        biblioteca[clave] = { id = clave, version = 1, clase = clase, configuracion = ns.CapturarConfiguracion() }
    end
    biblioteca[clave].nombre = nombre
    biblioteca[clave].predeterminado = true
    ns.db.clavePerfilPersonaje = clave
    return clave, biblioteca[clave]
end

function Perfiles.Inicializar()
    for _, perfil in pairs(Biblioteca()) do
        if type(perfil) == "table" then perfil.numeroNombre = nil end
    end
    ns.db.secuenciaNombresPerfiles = nil
    local clave, perfil = PerfilPersonaje()
    -- Al entrar, el perfil del personaje refleja sus últimos ajustes guardados.
    perfil.configuracion = ns.CapturarConfiguracion()
    ns.db.perfilSeleccionado, ns.db.perfilActivo = clave, clave
    PublicarPerfiles()
end

function Perfiles.GuardarPersonaje()
    local _, perfil = PerfilPersonaje()
    perfil.configuracion = ns.CapturarConfiguracion()
    PublicarPerfiles()
end

local function Nombre(perfil)
    if perfil.personajeActual then return NombrePersonaje() end
    if type(perfil.nombre) == "table" then
        local idioma = ns.db.lang or GetLocale()
        local traduccion = (idioma == "esES" or idioma == "esMX") and perfil.nombre.esES or perfil.nombre.enUS
        return perfil.nombre[idioma] or traduccion or perfil.nombre.enUS or perfil.nombre.esES or perfil.id
    end
    return perfil.nombre or perfil.id
end

function Perfiles.Listar()
    local clavePersonaje = PerfilPersonaje()
    local personales, compartidos, predefinidos = {}, {}, {}
    local function Agregar(perfil, clave, personal, destino, personaje)
        if type(perfil) ~= "table" then return end
        local nombre = Nombre(perfil)
        if type(nombre) ~= "string" or nombre == "" then return end
        if personaje and nombre ~= personaje then nombre = nombre .. " (" .. personaje .. ")" end
        destino[#destino + 1] = { clave = clave, nombre = nombre, perfil = perfil, personal = personal, compartido = personaje ~= nil }
    end
    for clave, perfil in pairs(Biblioteca()) do Agregar(perfil, clave, true, personales) end
    table.sort(personales, function(a, b)
        if a.clave == clavePersonaje then return b.clave ~= clavePersonaje end
        if b.clave == clavePersonaje then return false end
        return a.nombre:lower() < b.nombre:lower()
    end)
    local propietario = Propietario()
    for clave, registro in pairs(CatalogoCompartido()) do
        if type(registro) == "table" and registro.propietario ~= propietario then
            Agregar(registro.perfil, "compartido:" .. clave, false, compartidos, registro.personaje)
        end
    end
    table.sort(compartidos, function(a, b) return a.nombre:lower() < b.nombre:lower() end)
    for _, perfil in ipairs(ns.PerfilesPredefinidos or {}) do
        if type(perfil) == "table" and type(perfil.id) == "string" then
            Agregar(perfil, "predefinido:" .. perfil.id, false, predefinidos)
        end
    end
    for _, grupo in ipairs({ compartidos, predefinidos }) do
        for _, perfil in ipairs(grupo) do personales[#personales + 1] = perfil end
    end
    return personales
end

function Perfiles.Obtener(clave)
    for _, perfil in ipairs(Perfiles.Listar()) do if perfil.clave == clave then return perfil end end
end

local function NumeroValido(valor)
    return type(valor) == "number" and valor == valor and valor > -math.huge and valor < math.huge
end

local function DatosValidos(valor, visitados, profundidad)
    local tipo = type(valor)
    if tipo == "number" then return NumeroValido(valor) end
    if tipo == "string" or tipo == "boolean" or tipo == "nil" then return true end
    if tipo ~= "table" or visitados[valor] or profundidad > 8 then return false end
    visitados[valor] = true
    for clave, dato in pairs(valor) do
        if (type(clave) ~= "string" and type(clave) ~= "number") or not DatosValidos(dato, visitados, profundidad + 1) then
            return false
        end
    end
    visitados[valor] = nil
    return true
end

local function ConfiguracionValida(configuracion)
    if type(configuracion) ~= "table" or not DatosValidos(configuracion, {}, 0) then return false end
    local actuales = ns.CapturarConfiguracion()
    for clave, valor in pairs(configuracion) do
        if actuales[clave] ~= nil and type(valor) ~= type(actuales[clave]) then return false end
    end
    for _, clave in ipairs({ "noticeCustom", "noticeHidden", "noticeFilas", "noticeAsignaciones" }) do
        if configuracion[clave] ~= nil and type(configuracion[clave]) ~= "table" then return false end
    end
    for _, entrada in ipairs(configuracion.noticeCustom or {}) do
        if type(entrada) ~= "table" or (entrada.kind ~= "spell" and entrada.kind ~= "item")
            or not NumeroValido(entrada.id) or entrada.id < 1 or entrada.id % 1 ~= 0 then return false end
    end
    local identificadores = {}
    for _, fila in ipairs(configuracion.noticeFilas or {}) do
        if type(fila) ~= "table" or not NumeroValido(fila.id) or fila.id < 1 or fila.id % 1 ~= 0
            or identificadores[fila.id] or not NumeroValido(fila.x) or not NumeroValido(fila.y)
            or (fila.orientacion ~= "horizontal" and fila.orientacion ~= "vertical")
            or (fila.orden ~= nil and type(fila.orden) ~= "table")
            or (fila.capacidad ~= nil and (not NumeroValido(fila.capacidad) or fila.capacidad < 1 or fila.capacidad % 1 ~= 0))
            or (fila.noticeSize ~= nil and (not NumeroValido(fila.noticeSize) or fila.noticeSize <= 0))
            or (fila.noticeGap ~= nil and (not NumeroValido(fila.noticeGap) or fila.noticeGap < 4)) then return false end
        identificadores[fila.id] = true
        for _, clave in ipairs(fila.orden or {}) do if clave ~= false and type(clave) ~= "string" then return false end end
        for clave, valor in pairs(fila) do
            if actuales[clave] ~= nil and type(valor) ~= type(actuales[clave]) then return false end
        end
    end
    for _, clave in ipairs({ "noticeSize", "buffSize" }) do
        if configuracion[clave] ~= nil and configuracion[clave] <= 0 then return false end
    end
    return true
end

local function AdaptarOtraClase(configuracion)
    local objetos = {}
    for indice = #(configuracion.noticeCustom or {}), 1, -1 do
        local entrada = configuracion.noticeCustom[indice]
        if entrada.kind == "spell" then table.remove(configuracion.noticeCustom, indice)
        else objetos["item:" .. entrada.id] = true end
    end
    configuracion.noticeHidden = {}
    if ns.Notice and ns.Notice.ClassList then
        for _, entrada in ipairs(ns.Notice.ClassList()) do configuracion.noticeHidden[entrada.key] = true end
    end
    for clave in pairs(configuracion.noticeAsignaciones or {}) do
        if not objetos[clave] then configuracion.noticeAsignaciones[clave] = nil end
    end
    for _, fila in ipairs(configuracion.noticeFilas or {}) do
        for indice, clave in ipairs(fila.orden or {}) do
            if not objetos[clave] then fila.orden[indice] = false end
        end
    end
end

function Perfiles.Crear(nombre)
    if type(nombre) ~= "string" then return false, L.PROFILE_INVALID_NAME end
    nombre = nombre:match("^%s*(.-)%s*$")
    local longitud = #(nombre:gsub("[\128-\191]", ""))
    if nombre == "" or longitud > 32 or nombre:find("[%c|]") then return false, L.PROFILE_INVALID_NAME end
    PerfilPersonaje()
    local biblioteca = Biblioteca()
    for _, perfil in pairs(biblioteca) do
        if type(perfil) == "table" and Nombre(perfil):lower() == nombre:lower() then return false, L.PROFILE_DUPLICATE end
    end
    local numero = math.max(0, math.floor(tonumber(ns.db.secuenciaPerfiles) or 0)) + 1
    while biblioteca["personal:" .. numero] do numero = numero + 1 end
    local clave = "personal:" .. numero
    local _, clase = UnitClass("player")
    biblioteca[clave] = { id = clave, version = 1, nombre = nombre, clase = clase, configuracion = ns.CapturarConfiguracion() }
    ns.db.secuenciaPerfiles, ns.db.perfilSeleccionado, ns.db.perfilActivo = numero, clave, clave
    PublicarPerfiles()
    return true, L.PROFILE_CREATED, clave
end

function Perfiles.Guardar(clave)
    local seleccionado = Perfiles.Obtener(clave)
    if not seleccionado or not seleccionado.personal then return false, L.PROFILE_READ_ONLY end
    seleccionado.perfil.configuracion = ns.CapturarConfiguracion()
    ns.db.perfilActivo = clave
    PublicarPerfiles()
    return true, L.PROFILE_SAVED
end

function Perfiles.Cargar(clave)
    if InCombatLockdown() then return false, L.PROFILE_COMBAT end
    local seleccionado = Perfiles.Obtener(clave)
    if not seleccionado then return false, L.PROFILE_NOT_FOUND end
    local perfil = seleccionado.perfil
    if perfil.version ~= 1 or not ConfiguracionValida(perfil.configuracion) then return false, L.PROFILE_INVALID end
    local configuracion = CopyTable(perfil.configuracion)
    local _, clase = UnitClass("player")
    local otraClase = perfil.clase and perfil.clase ~= clase
    if otraClase then AdaptarOtraClase(configuracion) end
    if perfil.soloConocidos and ns.Notice and ns.Notice.ConoceHechizo then
        for indice = #(configuracion.noticeCustom or {}), 1, -1 do
            local entrada = configuracion.noticeCustom[indice]
            if entrada.kind == "spell" and not ns.Notice.ConoceHechizo(entrada.id) then
                local identificador = "spell:" .. entrada.id
                table.remove(configuracion.noticeCustom, indice)
                if configuracion.noticeAsignaciones then configuracion.noticeAsignaciones[identificador] = nil end
                for _, fila in ipairs(configuracion.noticeFilas or {}) do
                    for slot, valor in ipairs(fila.orden or {}) do if valor == identificador then fila.orden[slot] = false end end
                end
            end
        end
    end
    if ns.db.perfilActivo == ns.db.clavePerfilPersonaje and clave ~= ns.db.clavePerfilPersonaje then Perfiles.GuardarPersonaje() end
    local correcto, mensaje = ns.AplicarConfiguracion(configuracion)
    if not correcto then return false, mensaje end
    ns.db.perfilActivo, ns.db.perfilSeleccionado = clave, clave
    return true, otraClase and L.PROFILE_LOADED_OTHER_CLASS or L.PROFILE_LOADED
end

function Perfiles.CrearPanel(padre)
    local marco = CreateFrame("Frame", nil, padre)
    marco:SetSize(520, 152)
    local ayuda = marco:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ayuda:SetPoint("TOPLEFT", 4, 0)
    ayuda:SetWidth(510)
    ayuda:SetJustifyH("LEFT")
    ayuda:SetText(L.PROFILE_HINT)
    local function Etiqueta(texto, y)
        local etiqueta = marco:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        etiqueta:SetPoint("TOPLEFT", 4, y)
        etiqueta:SetText(texto)
    end
    Etiqueta(L.PROFILE_SELECT, -34)
    Etiqueta(L.PROFILE_NAME, -70)
    marco.selector = CreateFrame("DropdownButton", nil, marco, "WowStyle1DropdownTemplate")
    marco.selector:SetPoint("TOPLEFT", 140, -26)
    marco.selector:SetWidth(280)
    marco.nombre = CreateFrame("EditBox", nil, marco, "InputBoxTemplate")
    marco.nombre:SetPoint("TOPLEFT", 146, -64)
    marco.nombre:SetSize(274, 24)
    marco.nombre:SetAutoFocus(false)
    marco.nombre:SetMaxLetters(32)
    marco.nombre:SetText(NombrePersonaje())
    marco.nombre:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    marco.estado = marco:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    marco.estado:SetPoint("TOPLEFT", 4, -132)
    marco.estado:SetWidth(510)
    marco.estado:SetJustifyH("LEFT")
    local function Ejecutar(operacion, argumento)
        local correcto, mensaje = operacion(argumento)
        marco.estado:SetText(mensaje)
        marco.estado:SetTextColor(correcto and 0.4 or 1, correcto and 1 or 0.3, correcto and 0.4 or 0.3)
        marco.refresh()
        return correcto
    end
    local function Boton(texto, x, y, ancho, accion)
        local boton = CreateFrame("Button", nil, marco, "UIPanelButtonTemplate")
        boton:SetPoint("TOPLEFT", x, y)
        boton:SetSize(ancho, 24)
        boton:SetText(texto)
        boton:SetScript("OnClick", accion)
        return boton
    end
    marco.cargar = Boton(L.PROFILE_LOAD, 430, -28, 88, function() Ejecutar(Perfiles.Cargar, ns.db.perfilSeleccionado) end)
    marco.crear = Boton(L.PROFILE_CREATE, 430, -64, 88, function()
        if Ejecutar(Perfiles.Crear, marco.nombre:GetText()) then
            marco.nombre:SetText(NombrePersonaje())
            marco.nombre:ClearFocus()
        end
    end)
    marco.nombre:SetScript("OnEnterPressed", function() marco.crear:GetScript("OnClick")() end)
    marco.guardar = Boton(L.PROFILE_SAVE, 140, -100, 190, function() Ejecutar(Perfiles.Guardar, ns.db.perfilSeleccionado) end)
    marco.selector:SetupMenu(function(_, raiz)
        if raiz.SetScrollMode then raiz:SetScrollMode(240) end
        local grupoAnterior
        for _, perfil in ipairs(Perfiles.Listar()) do
            local grupo = perfil.compartido and L.PROFILE_SHARED or (perfil.personal and L.PROFILE_PERSONAL or L.PROFILE_PREDEFINED)
            if grupo ~= grupoAnterior then if raiz.CreateTitle then raiz:CreateTitle(grupo) end grupoAnterior = grupo end
            raiz:CreateRadio(perfil.nombre, function() return ns.db.perfilSeleccionado == perfil.clave end, function()
                ns.db.perfilSeleccionado = perfil.clave
                marco.refresh()
            end)
        end
    end)
    marco.refresh = function()
        local lista = Perfiles.Listar()
        local seleccionado = Perfiles.Obtener(ns.db.perfilSeleccionado)
        if not seleccionado and lista[1] then ns.db.perfilSeleccionado = lista[1].clave seleccionado = lista[1] end
        marco.selector:SetDefaultText(seleccionado and seleccionado.nombre or NombrePersonaje())
        marco.cargar:SetEnabled(seleccionado ~= nil and not InCombatLockdown())
        marco.guardar:SetEnabled(seleccionado and seleccionado.personal and true or false)
        if marco.selector.GenerateMenu then marco.selector:GenerateMenu() end
    end
    marco:RegisterEvent("PLAYER_REGEN_ENABLED")
    marco:RegisterEvent("PLAYER_REGEN_DISABLED")
    marco:SetScript("OnEvent", marco.refresh)
    marco:SetScript("OnShow", function()
        ns.db.perfilSeleccionado = PerfilPersonaje()
        marco.nombre:SetText(NombrePersonaje())
        marco.refresh()
    end)
    marco.refresh()
    return marco
end
