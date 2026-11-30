// Comprueba los avisos por fila y la prueba de sonido con el código real del addon.
// Ejecutar con Node y las dependencias luaparse y fengari disponibles.
const archivos = require("fs");
const rutas = require("path");
const analizador = require("luaparse");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");
const raiz = rutas.resolve(__dirname, "..");
const principal = archivos.readFileSync(process.argv[2] || rutas.join(raiz, "BuffBeacon.lua"), "utf8");
const interfaz = archivos.readFileSync(rutas.join(raiz, "UI.lua"), "utf8");
const arbol = analizador.parse(principal, { luaVersion: "5.1", ranges: true });

function extraer(nombre) {
    let nodo;
    function recorrer(elemento) {
        if (!elemento || typeof elemento !== "object" || nodo) return;
        if (elemento.type === "FunctionDeclaration" && elemento.identifier?.name === nombre) {
            nodo = elemento;
            return;
        }
        for (const valor of Object.values(elemento)) {
            if (Array.isArray(valor)) valor.forEach(recorrer);
            else if (valor && typeof valor === "object") recorrer(valor);
        }
    }
    recorrer(arbol);
    if (!nodo) throw new Error(`No se encontró la función ${nombre}`);
    return principal.slice(...nodo.range);
}

function comprobar(nombre, codigo) {
    const estado = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(estado);
    try {
        if (lauxlib.luaL_dostring(estado, to_luastring(codigo)) !== lua.LUA_OK) {
            throw new Error(to_jsstring(lua.lua_tostring(estado, -1)));
        }
        console.log(`Correcto: ${nombre}`);
    } finally {
        lua.lua_close(estado);
    }
}

comprobar("Una vez a 6 s, cambios de intervalo, silencio por fila y ciudades", `
local db={expireSound=false,expireRepeat=0}
local fila={expireSound=true,expireRepeat=0,expireSoundChoice=4,noticeHideRested=true}
local ciudad,combate,muerto=false,false,false
local ahora,sonidos=100,{}
local estado={exp=0}
local Notice={Opcion=function(_,clave)
    if fila[clave]~=nil then return fila[clave] end
    return db[clave]
end}
local ns={PlayAlert=function(_,seleccion)
    assert(seleccion==4)
    sonidos[#sonidos+1]=ahora
end}
function IsResting() return ciudad end
function InCombatLockdown() return combate end
function UnitIsDeadOrGhost() return muerto end
${extraer("QuietHere")}
${extraer("ActualizarAvisoBuff")}
local function Revisar(tiempo,tipo)
    ahora=tiempo
    ActualizarAvisoBuff('armor',estado,ahora,tipo or 'missing')
end
Revisar(100); Revisar(101)
assert(#sonidos==1,'Una vez repite sin estar configurado')
fila.expireRepeat=6
Revisar(102); Revisar(105.5)
assert(#sonidos==1,'Avisó antes del intervalo')
Revisar(106)
assert(#sonidos==2,'Cambiar Una vez a 6 s dejó el aviso bloqueado')
Revisar(112); assert(#sonidos==3,'No se repitió a los 6 s')
fila.expireRepeat=2
Revisar(113); assert(#sonidos==3)
Revisar(114); assert(#sonidos==4,'No se actualizó el intervalo')
fila.expireRepeat=0
Revisar(200); assert(#sonidos==4,'Una vez no detuvo la repetición')
fila.expireSound=false
Revisar(210); assert(#sonidos==4)
fila.expireSound=true; fila.expireRepeat=6
Revisar(211); assert(#sonidos==5,'La fila no prevalece sobre el valor general apagado')
ciudad=true; Revisar(240)
assert(#sonidos==5,'Sonó en una ciudad')
ciudad=false; Revisar(241); assert(#sonidos==6)
fila.habilitada=false; Revisar(260); assert(#sonidos==6)
fila.habilitada=true; fila.ocultarEn=2; combate=true
Revisar(270); assert(#sonidos==6)
fila.ocultarEn=1; Revisar(271); assert(#sonidos==7)
ActualizarAvisoBuff('armor',estado,280,nil)
estado.exp=330; ahora=300
ActualizarAvisoBuff('armor',estado,ahora,'expiring')
assert(#sonidos==8,'No avisa por el buff que vence')
ahora=306; ActualizarAvisoBuff('armor',estado,ahora,'expiring')
assert(#sonidos==9,'No repite durante el vencimiento')
muerto=true; Revisar(400); assert(#sonidos==9)
`);

const inicio = principal.indexOf("local function PlayAlertSound");
const fin = principal.indexOf("---------------------------------------------------------------- option widgets", inicio);
const navegacion = interfaz.match(/    local seleccionarPagina = win.SelectPage[\s\S]*?(?=    ns.UIPush)/);
if (!navegacion) throw new Error("Falta detener la prueba al navegar");
comprobar("prueba única, pausa y navegación sin reproducción de fondo", `
local db={soundVolume=10}
local volumen,emitidos,detenidos='0.8',0,0
local temporizadores={}
local ns={}
function GetTime() return 100 end
function GetCVar(clave) return clave=='Sound_EnableDialog' and '1' or volumen end
function SetCVar(_,valor) volumen=tostring(valor) end
function AlertSoundID(seleccion) return seleccion,true end
function PlaySoundFile() emitidos=emitidos+1; return true,emitidos end
function StopSound() detenidos=detenidos+1 end
local function Temporizador(intervalo,accion)
    local temporizador={intervalo=intervalo,accion=accion,Cancel=function(self) self.cancelado=true end}
    temporizadores[#temporizadores+1]=temporizador
    return temporizador
end
C_Timer={After=function() end,NewTicker=Temporizador,NewTimer=Temporizador}
VPBUI={Button=function(_,_,_,_,accion)
    return {accion=accion,SetSize=function() end,
        SetIcon=function(self,icono) self.icono=icono end,
        HookScript=function(self,_,funcion) self.ocultar=funcion end}
end}
${principal.slice(inicio, fin)}
local boton=ns.CrearBotonPruebaSonido({},function() return 4,0 end)
boton.accion(); assert(emitidos==1 and boton.icono=='Pause')
temporizadores[1].accion()
assert(emitidos==1 and boton.icono=='Play' and volumen=='0.8','Una vez repite la prueba indefinidamente')
local repetido=ns.CrearBotonPruebaSonido({},function() return 4,6 end)
repetido.accion(); assert(emitidos==2 and repetido.icono=='Pause')
assert(temporizadores[2].intervalo==6)
local win={SelectPage=function(self,pagina) self.pagina=pagina; return pagina end}
${navegacion[0]}
assert(win:SelectPage('profiles')=='profiles')
assert(temporizadores[2].cancelado and repetido.icono=='Play' and volumen=='0.8')
assert(emitidos==2 and detenidos>=2,'La navegación dejó un sonido activo')
repetido.accion(); repetido.accion()
assert(temporizadores[3].cancelado and repetido.icono=='Play')
`);
if (interfaz.includes("onChange = function(v) ns.PlayAlert(true, v) end")) {
    throw new Error("El selector general sigue reproduciendo sonidos automáticamente");
}
console.log("Correcto: el selector usa el botón explícito de prueba");
