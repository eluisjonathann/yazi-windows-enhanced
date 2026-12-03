# open-explorer.yazi

Abre la carpeta actual de Yazi (`cx.active.current.cwd`) en el Explorador de Windows.

## Funcionamiento
- Por defecto ejecuta `explorer.exe <cwd>`.
- Opcionalmente, si la variable de entorno `YAZI_EXPLORER_AHK` apunta a un script de AutoHotkey v2 existente y `AutoHotkey64.exe` esta instalado, delega la apertura/enfoque de pestana a ese script.

## Atajo predeterminado
- `o k`
