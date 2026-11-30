# Buff Beacon

![WoW Forever](https://img.shields.io/badge/WoW-Forever-c79c6e)
![Interface](https://img.shields.io/badge/interface-16001-blue)
![Version](https://img.shields.io/badge/version-0.1.0-brightgreen)
[![Author](https://img.shields.io/badge/author-developer--felipe-c79c6e)](https://github.com/developer-felipe)

Buff Beacon te recuerda los buffs de clase faltantes o por vencer en WoW Forever, con iconos, cuenta regresiva y alertas sonoras opcionales. También permite seguir hechizos, raciales y objetos en filas que colocas donde quieras en la pantalla.

## Language version
- [English](README.md)
- [Español](README_ES.md)

El addon elige su idioma automáticamente según el idioma del cliente de WoW: los clientes en español (esES, esMX) lo ven en español y el resto en inglés. También puedes elegir el idioma desde las opciones; al cambiarlo se recarga la interfaz.

## Download
Descarga la [última versión](../../releases/latest) (`BuffBeacon-x.y.z.zip`) y sigue la guía de instalación de abajo.

## Install
**Requisitos:** WoW Forever (Interface 16001). La compatibilidad con otros clientes no está validada.

1. Descomprime el zip.
2. Copia la carpeta `BuffBeacon` en:

```
World of Warcraft/_forever_/Interface/AddOns/BuffBeacon/
```

3. La carpeta debe llamarse exactamente `BuffBeacon`, igual que el archivo `.toc`. Conserva las carpetas incluidas `Libs/` y `Art/`.
4. Entra al juego o escribe `/reload`.

## Features

- Sigue **buffs de clase, hechizos, raciales y objetos**.
- Avisa de buffs faltantes o por vencer y muestra cuándo las habilidades y los objetos vuelven a estar disponibles.
- Muestra la duración de los efectos activos y el progreso de reutilización.
- Organiza los registros en filas independientes mediante arrastrar y soltar.
- Permite ubicar las filas desde el modo de edición vanilla.
- Incluye alertas visuales y sonoras con visibilidad según el contexto.
- Guarda la configuración por personaje y admite perfiles personales, compartidos y predefinidos.
- Interfaz en inglés y español.

## Slash Commands

| Command | Description |
|---------|-------------|
| `/bb` or `/buffbeacon` | Abre el panel de opciones |
| `/bb test` | Activa o desactiva la vista previa de avisos |
| `/bb sound` | Prueba la alerta seleccionada |
| `/bb reset` | Restaura los ajustes del personaje actual fuera de combate |
| `/bb help` | Muestra los comandos disponibles |

El panel también está en Opciones > AddOns > Buff Beacon.

## Information

- Los avisos de buffs siguen la duración del aura; las habilidades y los objetos registrados usan su cooldown para indicar disponibilidad.
- Los perfiles de otra clase recuperan la distribución, los objetos y los ajustes, omitiendo sus hechizos y buffs de clase.
- La carga de perfiles y la restauración de valores no están disponibles en combate.
- Para reportar un problema, abre un [issue](../../issues) con los pasos para reproducirlo y el hechizo u objeto afectado.

## Contribution

Las contribuciones son bienvenidas: abre un Pull Request en GitHub.

**¿Quieres agregar tu idioma?** Mira la guía paso a paso en [CONTRIBUTING.md](CONTRIBUTING.md) (en inglés).
