# open-tab-req.yazi

Puente inverso desde el Explorador de Windows hacia Yazi para abrir o enfocar una ruta sin duplicar pestanas.

## Comportamiento
- Lee la ruta solicitada desde `%TEMP%\yazi_open_tab_req.txt` y elimina el archivo temporal.
- Recorre todas las pestanas abiertas (`cx.tabs`): si alguna ya esta en esa carpeta, cambia a ella (`tab_switch`); si no, crea una pestana nueva (`tab_create`).

## Atajo (`keymap.toml`)
- `<F12>`: `plugin open-tab-req` (invocado por el script de AutoHotkey).
