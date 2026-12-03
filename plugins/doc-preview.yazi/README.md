# doc-preview.yazi

Previsualizador de documentos de oficina y lectura (`.docx`, `.odt`, `.epub`, `.rtf`) en la 3ra columna de Yazi mediante `pandoc` (desde `PATH` o `YAZI_TOOLS_BIN`).

## Características

- **Scroll fluido sin recargas:** cachea en memoria las líneas renderizadas por `(ruta, mtime, tamaño, ancho, época)`.
- **Protección Cloud (`G:` / `H:` / `\\`):** omite archivos mayores a 5 MB en unidades de streaming (25 MB en disco local) para no disparar descargas innecesarias.
- **Rutas largas (>260 caracteres):** resuelve ruta corta 8.3 mediante `yazi-clip.exe short-path`.
- **Recarga en caliente:** al pulsar `<F5>`, `auto-refresh.yazi` invalida la caché y regenera la vista previa al instante.
