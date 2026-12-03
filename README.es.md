# Yazi Enhanced (Windows 10/11)

[English](README.md) | **Espanol**

Configuracion completa, portable y modular de [Yazi File Manager](https://github.com/sxyazi/yazi) disenada especificamente para **Windows 10 y Windows 11**. Incluye 19 plugins propios, 4 plugins comunitarios parcheados para Windows, 4 temas propios adaptativos (claro/oscuro) y utilidades nativas en C# para portapapeles, rutas largas (>260 caracteres), metricas recursivas y busqueda de contenido.

---

## Estructura del Repositorio

```text
.
├── config/                 # Configuracion base (init.lua, yazi.toml, keymap.toml, theme.toml, etc.)
├── plugins/                # 23 plugins (19 propios + 4 adaptados para Windows)
├── temas/                  # 4 flavors propios (Tokyo Hacker & Cyber Matrix en modo oscuro/claro)
├── tools/
│   ├── yazi-clip/          # Codigo fuente C# para portapapeles Win32, .lnk, dir-stats y busqueda
│   └── yazi-opener/        # Codigo fuente C# para protocolo URI yazi://
├── install.ps1             # Instalador automatico para Windows (PowerShell)
├── LICENSE
├── README.md               # Documentacion principal (Ingles)
└── README.es.md            # Documentacion en Espanol
```

---

## Instalacion Rapida (Recomendada)

1. Clona este repositorio:
   ```powershell
   git clone https://github.com/eluisjonathann/yazi-windows-enhanced.git
   cd yazi-windows-enhanced
   ```
2. Ejecuta el instalador en PowerShell:
   ```powershell
   .\install.ps1
   ```
   El script realizara automaticamente lo siguiente:
   - Respalda tu carpeta `%APPDATA%\yazi\config` si ya existe.
   - Copia `config/`, `plugins/` y `temas/` (hacia `flavors/`).
   - Compila `tools/yazi-clip/yazi-clip.cs` y `tools/yazi-opener/yazi-opener.cs` usando el compilador `csc.exe` incluido en Windows (.NET Framework 4.x), sin subir ni descargar binarios precompilados.
   - Ejecuta `ya pkg install` para instalar los plugins y temas comunitarios declarados en `config/package.toml`.
   - Verifica que herramientas CLI recomendadas estan disponibles en tu `PATH`.

Opciones utiles de `install.ps1`:
- `-TargetDir "C:\otra\ruta"`: instala en una carpeta personalizada (por defecto usa `$env:YAZI_CONFIG_HOME` o `%APPDATA%\yazi\config`).
- `-RegisterProtocol`: registra el protocolo URI `yazi://` en `HKCU` para abrir carpetas directo en Yazi.
- `-SkipPkgInstall`: omite `ya pkg install`.
- `-NoBackup`: omite el respaldo preventivo.

### Instalacion Manual Selectiva

- **Solo plugins:** copia las carpetas deseadas de `plugins/` a `%APPDATA%\yazi\config\plugins\`. Ten en cuenta que `clipboard`, `command-palette`, `content-search`, `dir-stats`, `doc-preview`, `eza-preview`, `lnk`, `open-with` y `pdf-preview` usan `yazi-clip.exe` (compilalo desde `tools/yazi-clip/yazi-clip.cs`).
- **Solo temas:** copia las carpetas de `temas/` a `%APPDATA%\yazi\config\flavors\` y selecciona el tema en `theme.toml`.

---

## Catalogo de Plugins

### 1. Plugins Propios (19)

| Plugin | Funcion Principal |
| :--- | :--- |
| `auto-refresh.yazi` | Refresco automatico por eventos (sin tareas colgadas `1 left`) y recarga total con `<F5>`. |
| `code-preview.yazi` | Vista previa de codigo/texto con deteccion de archivos vacios. |
| `command-palette.yazi` | Paleta interactiva (`<F1>`) sincronizada en vivo con `keymap.toml`, filtros y ejecucion directa. |
| `content-search.yazi` | Buscador progresivo de archivos y contenido (`fd`, `rg`, `rga` + `fzf`) con bloqueo estricto en unidades de red/nube. |
| `dir-stats.yazi` | Conteo asincrono de carpetas/archivos/tamano con cache y motor Win32 (`FindFirstFileExW`). |
| `doc-preview.yazi` | Vista previa de `.docx`, `.odt`, `.epub` y `.rtf` mediante `pandoc` con cache de scroll. |
| `full-info.yazi` | Linemode enriquecido con tamano/conteo, fecha y formato legible. |
| `lnk.yazi` | Creacion y navegacion inteligente de accesos directos `.lnk` y `.url` locales con retorno al origen. |
| `open-explorer.yazi` | Abre la carpeta activa en el Explorador de Windows (`o k`, con soporte opcional para AutoHotkey via `YAZI_EXPLORER_AHK`). |
| `open-tab-req.yazi` | Abre o enfoca pestanas solicitadas externamente (`<F12>`). |
| `open-with.yazi` | Selector interactivo "Abrir con..." (`O`) categorizado desde `programas-abrir.toml`. |
| `pdf-preview.yazi` | Vista previa de PDF compatible con rutas largas (>260 caracteres) en Windows. |
| `pin-tabs.yazi` | Pestanas fijadas estilo FreeCommander (`t p` fijar/desfijar, `<C-Space>` volver a raiz fijada, bloqueo de cierre). |
| `proportional-jump.yazi` | Salto proporcional del 33% (`Ctrl+Down`/`Up` o `Ctrl+j`/`k`) respetando frontera carpetas/archivos. |
| `smart-create.yazi` | Creacion inteligente centrada (`a`): carpeta si no tiene extension, archivo si tiene extension. |
| `smart-filter.yazi` | Filtro interactivo inferior en tiempo real (`f`) que no tapa la lista de archivos. |
| `tab-colors.yazi` | Pestanas mimetizadas con el tema activo o coloreables por ruta/degradado desde `colores-pestanas.toml`. |
| `theme-picker.yazi` | Selector interactivo de temas (`T`) con sincronizacion bidireccional con `theme.toml` y modo Claro/Oscuro de Windows. |
| `toggle-pane.yazi` | Maximiza/oculta la columna de vista previa (`M` / `Alt+p`). |

### 2. Plugins Comunitarios Parcheados para Windows (4)

Conservan sus archivos `LICENSE` originales dentro de cada carpeta:

- `clipboard.yazi`: portapapeles nativo Win32 (`y`/`x`/`p`/`P`), movimiento instantaneo y modal de conflictos.
- `eza-preview.yazi`: soporte para `.lnk`/`.url` locales y paleta ANSI sincronizada.
- `git.yazi`: ajustes de compatibilidad y alineacion en Windows.
- `glow.yazi`: normalizacion CP1252/UTF-8, cache de scroll y modo claro/oscuro automatico.

### 3. Plugins y Temas Comunitarios (`config/package.toml`)

Se instalan automaticamente via `ya pkg install`: `what-size`, `mediainfo`, `duckdb`, `projects`, `full-border`, `yatline`, `smart-enter`, `jump-to-char`, `hexyl`, y 7 flavors base (`catppuccin-*`, `dracula`, `gruvbox-dark`, `kanagawa-paper`).

---

## Temas Propios (`temas/`)

- `tokyo-hacker-dark.yazi` / `tokyo-hacker-light.yazi` (Azul electrico, activo por defecto)
- `cyber-matrix-dark.yazi` / `cyber-matrix-light.yazi` (Verde terminal y cian)

---

## Atajos Clave

| Atajo | Accion |
| :--- | :--- |
| `<F1>` | Abrir Paleta de Comandos y directorio interactivo de atajos |
| `<F5>` | Recarga total (carpeta, metricas, pestanas y vista previa) |
| `T` | Selector interactivo de temas (flavors) |
| `O` | Abrir archivo con... (`programas-abrir.toml`) |
| `a` | Creacion inteligente (archivo con extension / carpeta sin extension) |
| `y` / `x` / `p` / `P` | Copiar, cortar, pegar (con modal de conflictos) e ir a ruta del portapapeles |
| `+` / `-` | Crear acceso directo `.lnk` / Crear Junction NTFS |
| `t p` / `<C-Space>` / `t t` | Fijar pestana, volver a raiz fijada, abrir pestana al final |
| `f` / `s` / `S` | Filtro en vivo, busqueda de archivos (`fd`), busqueda de contenido (`rg`) |
| `F` / `<C-g>` | Busqueda profunda dentro de PDFs/Office (`rga`) y texto/codigo (`rg`) |
| `M` / `<A-p>` | Maximizar / ocultar panel de vista previa |
| `D` | Enviar a Papelera de Reciclaje (sin borrado permanente) |

---

## Requisitos y Dependencias CLI Recomendadas

- **Obligatorio:** [Yazi](https://github.com/sxyazi/yazi/releases) (>= 26.x) y una **Nerd Font** configurada en tu terminal (por ejemplo Windows Terminal).
- **Opcionales segun funcionalidades:**
  - Navegacion y busqueda: `fd`, `ripgrep` (`rg`), `ripgrep-all` (`rga`), `fzf`, `eza`
  - Vistas previas: `glow` (Markdown), `bat` (codigo), `pandoc` (Word/EPUB), `poppler` (`pdftoppm` para PDF), `resvg` (SVG), `ImageMagick` (`magick`), `7-Zip` (`7z`), `duckdb` (CSV/Excel/Parquet), `mediainfo` (audio/video), `hexyl` (binarios)
  - Editor en terminal: `micro`

Si guardas tus binarios portables en una carpeta dedicada (sin modificar el `PATH` global), puedes definir la variable de entorno `YAZI_TOOLS_BIN` apuntando a esa carpeta `bin\`: `yazi-clip.exe` y `doc-preview.yazi` la detectaran automaticamente.

---

## Personalizacion Post-Instalacion

- `keymap.toml`: edita la seccion `g ...` con tus carpetas frecuentes.
- `programas-abrir.toml`: ajusta las rutas de tus programas para el menu `O`.
- `orden-carpetas.toml`: define orden automatico por carpeta (por ejemplo `~/Downloads` por `mtime` descendente).
- `colores-pestanas.toml`: activa `por_rutas = true` o `por_degradado_pestanas = true` si prefieres pestanas con colores fijos.
- `pestanas-fijas.toml`: gestionado automaticamente por `pin-tabs.yazi` al presionar `t p`.
