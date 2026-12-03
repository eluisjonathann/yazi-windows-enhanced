# dir-stats.yazi

Calculo asincrono de metricas recursivas (numero de subcarpetas, archivos y tamano total) y deteccion de elementos ocultos en la carpeta activa.

## Comportamiento
- Alimenta los componentes de Yatline `hovered_summary` (barra inferior derecha) y `sort_and_status` (alerta de archivos ocultos arriba).
- Usa debounce, cache en memoria con TTL de 60 s y resolucion cacheada de accesos directos `.lnk` via `yazi-clip.exe`.
- Omite calculos recursivos pesados en unidades de nube y red (`G:`, `H:`, `\\`).

## Recarga
- En `init.lua`: `require("dir-stats"):setup()`.
- Con `<F5>` en `keymap.toml`: `plugin dir-stats -- refresh`.
