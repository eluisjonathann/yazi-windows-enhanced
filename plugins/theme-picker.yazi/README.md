# theme-picker.yazi

Selector visual interactivo de temas (`flavors/*.yazi`) sincronizado bidireccionalmente con `[flavor]` en `theme.toml` y con el modo Claro/Oscuro actual de Windows 11.

## Comportamiento
- Detecta automaticamente si Windows esta en modo `CLARO` (`light`) u `OSCURO` (`dark`) mediante `AppsUseLightTheme`.
- Lista primero los pares adaptativos completos (`tokyo-hacker`, `cyber-matrix`), que actualizan ambos campos (`dark` y `light`), seguidos de todos los temas individuales, que actualizan **unicamente el slot del modo activo de Windows** conservando el tema configurado para el modo opuesto.
- Editar `dark` / `light` manualmente en `theme.toml` o usar `T` mantiene ambos lados sincronizados; `init.lua` lee el campo correspondiente al modo real de Windows al iniciar.

## Atajo (`keymap.toml`)
- `T`: `plugin theme-picker`
