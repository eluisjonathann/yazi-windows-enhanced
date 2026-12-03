# Yazi Enhanced (Windows 10/11)

[![Platform: Windows 10/11](https://img.shields.io/badge/Platform-Windows%2010%2F11-0078D4?style=flat-square&logo=windows)](https://github.com/eluisjonathann/yazi-windows-enhanced)
[![Yazi](https://img.shields.io/badge/Yazi-%3E%3D%2026.x-blue?style=flat-square)](https://github.com/sxyazi/yazi)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat-square)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/eluisjonathann/yazi-windows-enhanced?style=flat-square)](https://github.com/eluisjonathann/yazi-windows-enhanced/stargazers)

**English** | [Espanol](README.es.md)

A complete, portable, and modular [Yazi File Manager](https://github.com/sxyazi/yazi) setup engineered specifically for **Windows 10 and Windows 11**. It bundles 19 custom Lua plugins, 4 Windows-patched community plugins, 4 adaptive light/dark themes, and native C# Win32 helpers for clipboard (`CF_HDROP`), long paths (`>260` chars), `.lnk`/`.url` navigation, recursive directory metrics, and content search.

<!-- Add assets/demo.gif and screenshots here -->
<!--
![Demo](assets/demo.gif)
-->

---

## Why This Exists (Windows Pain Points Solved)

Most Yazi setups target Linux/macOS. This repository focuses on real Windows workflows:
- **Native Win32 Clipboard (`y`/`x`/`p`/`P`):** Writes `CF_HDROP` + `Preferred DropEffect` directly via Win32 APIs so Copy/Cut/Paste works seamlessly with Windows Explorer, Discord, Telegram, and VS Code, including an interactive conflict modal.
- **Long Paths (`>260` chars):** Automatic 8.3 short-path resolution (`yazi-clip.exe short-path` / `open-file`) so PDF previews and GUI app launches never fail on deep directory trees.
- **FreeCommander-style Pinned Tabs (`t p` / `Ctrl+Space`):** Lock tab roots, block accidental closes (`Ctrl+c`/`Ctrl+w`), prevent leaving the pinned root with `h`/`Left`, and jump back to the pinned root in one keystroke.
- **Native `.lnk` & Local `.url` Navigation:** Create Windows shortcuts (`+`) or NTFS Junctions (`-`), follow them inside Yazi, and return to the exact origin folder with `h`/`Left`.
- **Zero Prebuilt `.exe` Binaries in Git:** Only readable C# source code is shipped; `install.ps1` compiles `yazi-clip.exe` and `yazi-opener.exe` locally on your machine using Windows' built-in `csc.exe` (.NET Framework 4.x).

---

## Repository Structure

```text
.
├── config/                 # Core config (init.lua, yazi.toml, keymap.toml, theme.toml, etc.)
├── plugins/                # 23 plugins (19 custom + 4 Windows-patched)
├── temas/                  # 4 custom flavors (Tokyo Hacker & Cyber Matrix, dark/light)
├── tools/
│   ├── yazi-clip/          # C# source for Win32 clipboard, .lnk, dir-stats, and search
│   └── yazi-opener/        # C# source for yazi:// URI protocol handler
├── install.ps1             # Automated Windows installer (PowerShell)
├── LICENSE
├── README.md
└── README.es.md
```

---

## Quick Start (Full Setup)

1. Clone this repository:
   ```powershell
   git clone https://github.com/eluisjonathann/yazi-windows-enhanced.git
   cd yazi-windows-enhanced
   ```
2. Run the installer in PowerShell:
   ```powershell
   .\install.ps1
   ```
   The installer will:
   - Back up your existing `%APPDATA%\yazi\config` folder (if present).
   - Copy `config/`, `plugins/`, and `temas/` (to `flavors/`).
   - Compile `tools/yazi-clip/yazi-clip.cs` and `tools/yazi-opener/yazi-opener.cs` locally with Windows' built-in `csc.exe`.
   - Run `ya pkg install` to fetch upstream plugins and flavors listed in `config/package.toml`.
   - Check which optional CLI tools are available in your `PATH`.

Installer options:
- `-TargetDir "C:\custom\path"`: install to a custom config directory (defaults to `$env:YAZI_CONFIG_HOME` or `%APPDATA%\yazi\config`).
- `-RegisterProtocol`: register the `yazi://` URI protocol under `HKCU`.
- `-SkipPkgInstall`: skip `ya pkg install`.
- `-NoBackup`: skip backing up the existing config directory.

---

## Install Individual Plugins Only

Prefer to keep your own config and cherry-pick plugins?

1. Copy any folder from `plugins/` into `%APPDATA%\yazi\config\plugins\`.
2. Standalone plugins (no `yazi-clip.exe` required):
   - `pin-tabs.yazi` (FreeCommander-style pinned tabs)
   - `theme-picker.yazi` (interactive theme switcher synced with `theme.toml` & Windows Light/Dark mode)
   - `proportional-jump.yazi` (33% smart list jump with folder/file boundary stop)
   - `smart-create.yazi` (centered live modal: folder if no extension, file if extension)
   - `smart-filter.yazi` (bottom-centered live filter that never covers the file list)
   - `tab-colors.yazi` (theme-matched or path/gradient-colored tabs)
   - `toggle-pane.yazi` (maximize/hide preview pane)
   - `auto-refresh.yazi`, `code-preview.yazi`, `full-info.yazi`, `open-explorer.yazi`, `open-tab-req.yazi`
3. Plugins that use `yazi-clip.exe` (`clipboard`, `command-palette`, `content-search`, `dir-stats`, `doc-preview`, `eza-preview`, `lnk`, `open-with`, `pdf-preview`):
   Compile `tools/yazi-clip/yazi-clip.cs` into `%APPDATA%\yazi\config\yazi-clip\yazi-clip.exe`:
   ```powershell
   C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /nologo /optimize+ /r:Microsoft.VisualBasic.dll /target:exe /out:"$env:APPDATA\yazi\config\yazi-clip\yazi-clip.exe" .\tools\yazi-clip\yazi-clip.cs
   ```

---

## Plugin Catalog

### 1. Custom Plugins (19)

| Plugin | Purpose |
| :--- | :--- |
| `auto-refresh.yazi` | Event-driven refresh (no stuck `1 left` tasks) and full `<F5>` hard reload. |
| `code-preview.yazi` | Code/text previewer with empty-file detection. |
| `command-palette.yazi` | Interactive command palette (`<F1>`) live-synced with `keymap.toml`, category filters, and direct execution. |
| `content-search.yazi` | Progressive file & content search (`fd`, `rg`, `rga` + `fzf`) with strict cloud/network drive protection. |
| `dir-stats.yazi` | Async recursive directory/file/size counter with cache and Win32 `FindFirstFileExW` backend. |
| `doc-preview.yazi` | Preview `.docx`, `.odt`, `.epub`, and `.rtf` via `pandoc` with scroll cache. |
| `full-info.yazi` | Custom linemode displaying item counts/sizes and formatted timestamps. |
| `lnk.yazi` | Create and navigate Windows `.lnk` shortcuts and local `.url` files with origin return stack. |
| `open-explorer.yazi` | Open current folder in Windows Explorer (`o k`, optional AutoHotkey hook via `YAZI_EXPLORER_AHK`). |
| `open-tab-req.yazi` | Open or focus externally requested tabs (`<F12>`). |
| `open-with.yazi` | Categorized "Open with..." modal (`O`) driven by `programas-abrir.toml`. |
| `pdf-preview.yazi` | PDF previewer with Windows long-path (`>260` chars) 8.3 fallback. |
| `pin-tabs.yazi` | FreeCommander-style pinned tabs (`t p` pin/unpin, `<C-Space>` return to pinned root, close lock). |
| `proportional-jump.yazi` | Smart 33% jump (`Ctrl+Down`/`Up` or `Ctrl+j`/`k`) stopping at folder/file boundaries. |
| `smart-create.yazi` | Centered live creation prompt (`a`): creates folder without extension, file with extension. |
| `smart-filter.yazi` | Bottom-centered live filter (`f`) that keeps file results visible. |
| `tab-colors.yazi` | Adaptive theme-matched tabs or path/gradient coloring via `colores-pestanas.toml`. |
| `theme-picker.yazi` | Interactive flavor picker (`T`) bidirectionally synced with `theme.toml` and Windows Light/Dark mode. |
| `toggle-pane.yazi` | Maximize or hide the preview column (`M` / `Alt+p`). |

### 2. Windows-Patched Community Plugins (4)

Original `LICENSE` files are preserved inside each plugin directory:
- `clipboard.yazi`: Win32 native clipboard (`y`/`x`/`p`/`P`), instant rename-move, and conflict modal.
- `eza-preview.yazi`: local `.lnk`/`.url` support and theme-synced ANSI palette.
- `git.yazi`: Windows compatibility and right-edge alignment tweaks.
- `glow.yazi`: CP1252/UTF-8 normalization, scroll cache, and auto light/dark mode.

### 3. Upstream Dependencies (`config/package.toml`)

Installed automatically via `ya pkg install`: `what-size`, `mediainfo`, `duckdb`, `projects`, `full-border`, `yatline`, `smart-enter`, `jump-to-char`, `hexyl`, plus 7 upstream flavors (`catppuccin-*`, `dracula`, `gruvbox-dark`, `kanagawa-paper`).

---

## Custom Themes (`temas/`)

- `tokyo-hacker-dark.yazi` / `tokyo-hacker-light.yazi` (Electric blue, enabled by default)
- `cyber-matrix-dark.yazi` / `cyber-matrix-light.yazi` (Terminal green & cyan)

---

## Keybindings

| Key | Action |
| :--- | :--- |
| `<F1>` | Open interactive Command Palette & keybinding directory |
| `<F5>` | Hard refresh (directory, stats, tabs, and preview pane) |
| `T` | Interactive Theme Picker (flavors) |
| `O` | Open file with... (`programas-abrir.toml`) |
| `a` | Smart create (file with extension / folder without extension) |
| `y` / `x` / `p` / `P` | Copy, cut, paste (with conflict modal), and jump to clipboard path |
| `+` / `-` | Create `.lnk` shortcut / Create NTFS Junction |
| `t p` / `<C-Space>` / `t t` | Pin/unpin tab, return to pinned root, open new tab at end |
| `f` / `s` / `S` | Live filter, file search (`fd`), content search (`rg`) |
| `F` / `<C-g>` | Deep search inside PDFs/Office (`rga`) and text/code (`rg`) |
| `M` / `<A-p>` | Maximize / hide preview pane |
| `D` | Move to Recycle Bin (prevents permanent delete) |

---

## Requirements & Optional CLI Tools

- **Required:** [Yazi](https://github.com/sxyazi/yazi/releases) (`>= 26.x`) and a **Nerd Font** configured in your terminal (e.g., Windows Terminal).
- **Optional CLI tools (for enhanced previews & search):**
  - Search & tree: `fd`, `ripgrep` (`rg`), `ripgrep-all` (`rga`), `fzf`, `eza`
  - Previews: `glow` (Markdown), `bat` (code), `pandoc` (Word/EPUB), `poppler` (`pdftoppm` for PDF), `resvg` (SVG), `ImageMagick` (`magick`), `7-Zip` (`7z`), `duckdb` (CSV/Excel/Parquet), `mediainfo` (audio/video), `hexyl` (binary)
  - Terminal editor: `micro`

If you store portable CLI binaries in a dedicated folder outside your global `PATH`, set `YAZI_TOOLS_BIN` to that `bin\` folder; `yazi-clip.exe` and `doc-preview.yazi` will pick it up automatically.

---

## Post-Install Customization

- `keymap.toml`: edit the `g ...` section for your own frequent folders.
- `programas-abrir.toml`: adjust application paths for the `O` menu.
- `orden-carpetas.toml`: configure per-folder auto-sorting (e.g., `~/Downloads` sorted by `mtime` descending).
- `colores-pestanas.toml`: enable `por_rutas = true` or `por_degradado_pestanas = true` if you prefer fixed tab colors.
- `pestanas-fijas.toml`: automatically managed by `pin-tabs.yazi` when pressing `t p`.
