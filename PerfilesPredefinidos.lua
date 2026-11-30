local _, ns = ...

-- Archivo de selecciones predefinidas. Cada id debe ser único y estable.
-- clase es opcional; usa el identificador de WoW, por ejemplo WARLOCK o MAGE.
-- Los perfiles creados dentro del juego se guardan por personaje, sin modificar este archivo.
ns.PerfilesPredefinidos = {
    {
        id = "brujo-raciales-consumibles", version = 1, clase = "WARLOCK", soloConocidos = true,
        personajeActual = true,
        configuracion = {
            noticeAdvanced = true, noticeX = -106, noticeY = -28,
            noticeCustom = {
                { kind = "spell", id = 20589, category = "racials" },
                { kind = "spell", id = 1259821, category = "racials" },
                { kind = "item", id = 3771 },
                { kind = "item", id = 1708 },
            },
            noticeAsignaciones = { ["spell:20589"] = 1, ["spell:1259821"] = 1, ["item:3771"] = 2, ["item:1708"] = 2 },
            noticeFilas = {
                { id = 1, x = -106, y = -28, orientacion = "vertical", capacidad = 3,
                    orden = { "armor", "spell:20589", "spell:1259821" } },
                { id = 2, x = -300, y = -245, orientacion = "vertical", capacidad = 2,
                    noticeSize = 22, noticeGap = 4, orden = { "item:3771", "item:1708" } },
            },
        },
    },
}
