# command-palette.yazi

Paleta de comandos y directorio interactivo de atajos, herramientas y archivos de configuración en `<F1>` (impulsado por `fzf` + `yazi-clip.exe`).

## Características

- **Auto-sincronizado con `keymap.toml`:** lee tus atajos personalizados y rutas `g ...` en vivo cada vez que se abre.
- **Catálogo completo:** combina tus atajos propios, combos nativos útiles de Yazi (pestañas, selección visual, ordenamiento, vista previa `J`/`K`), sub-atajos internos de plugins (`content-search`, `smart-create`, `smart-filter`, `lnk`) y acceso directo a tus archivos `.toml`.
- **Filtros por categoría:** `F1` Todo · `F2` Navegación · `F3` Archivos · `F4` Búsqueda/Vistas · `F5` Herramientas/Config.
- **Ejecución directa:** pulsa `Enter` para ejecutar la acción, saltar a la carpeta o ubicar el archivo `.toml` en Yazi; pulsa `Esc` si solo querías consultar.
- **Ayuda nativa intacta:** `~` sigue abriendo la lista nativa completa de Yazi.
