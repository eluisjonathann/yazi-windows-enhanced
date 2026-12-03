# content-search.yazi

Buscador interactivo de contenido dentro de PDFs, Word (`.docx`), Excel (`.xlsx`), PowerPoint (`.pptx`), EPUB, archivos comprimidos y texto/código mediante `rga` / `rg` + `fzf` + vista previa (`pdftotext` por página, `bat` con resaltado de sintaxis y `rga-preproc`).

## Características
- **Búsqueda progresiva por niveles (BFS):** delega a `yazi-clip.exe smart-search`, que escanea primero el nivel actual (instantáneo), luego subcarpetas inmediatas (nivel 2) y finalmente el resto en multi-hilo, ignorando `.git`, `node_modules`, `.venv`, `__pycache__` y `.backups`.
- **Búsqueda multi-palabra (lógica AND):** al escribir varias palabras separadas por espacio (ej. `corre manzana`), encuentra únicamente archivos que contengan **todas** las palabras en cualquier parte del documento o PDF; si deseas buscar una frase exacta literal, enciérrala entre comillas simples `'corre manzana'` o dobles `"corre manzana"`.
- **Bloqueo estricto en nube/streaming:** deshabilitado por completo en `G:\`, `H:\` y rutas UNC (`\\`).
- **Atajos configurados en `keymap.toml`:**
  - `F` (Shift+F): Búsqueda completa (`rga`: PDFs, Office, EPUB y texto).
  - `Ctrl+G`: Búsqueda ultra-rápida solo texto/código (`rg`).
- **Atajos dentro de `fzf`:** `F1` (nivel actual), `F2` (progresivo), `F3` (todo recursivo), `Ctrl-t` (solo texto `rg`), `Ctrl-r` (todo `rga`), `Ctrl-/` (mostrar/ocultar vista previa), `Enter` (saltar directo al archivo en Yazi).
