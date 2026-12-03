# Yazi Clipboard & File Helper (`yazi-clip.exe`)

`yazi-clip.exe` es un ejecutable nativo ultra-rápido en C# que utiliza la **API C Nativa del Kernel de Windows (`user32.dll` / `shell32.dll`)** para realizar la transferencia instantánea de archivos entre Yazi y el portapapeles global de Windows 11 (`CF_HDROP`, `FileNameW`, `Preferred DropEffect`).

---

## Caracteristicas Clave

1. **API Nativa Win32 (`OpenClipboard` / `SetClipboardData`)**:
   No depende de WinForms ni de COM STA thread marshalling. Al escribir directamente en la memoria del Kernel con `GlobalAlloc(GHND, ...)`, la transferencia es instantánea y no se pierde al cerrar el proceso.

2. **Copiar vs Cortar (`Preferred DropEffect`)**:
   Soporta la diferenciación nativa entre **Copiar (`1`)** y **Cortar/Mover (`2`)**. Al presionar `x` en Yazi, Windows 11 reconoce el evento de corte.

3. **Soporte UTF-8 Completo**:
   Maneja perfectamente **tildes (`á, é, í, ó, ú`)**, **eñes (`ñ, Ñ`)**, espacios, símbolos (`# $ % & ( )`), caracteres BOM (`\uFEFF`) y esquemas URI (`file:///`, `%20`).

4. **Integración con Telegram, Discord, Explorador de Windows y VS Code**:
   Al presionar `y` o `x` en Yazi, presionar `Ctrl + V` en cualquier otra aplicación abre la ventana nativa de adjuntar archivo o pegar.

---

## Comandos Disponibles

* **Copiar archivos**:
  `yazi-clip.exe copy-file <ruta_a_lista_utf8.txt>`
* **Cortar archivos**:
  `yazi-clip.exe cut-file <ruta_a_lista_utf8.txt>`
* **Pegar desde el portapapeles**:
  `yazi-clip.exe paste`
  *(Imprime `MODE:COPY` o `MODE:MOVE` en la primera línea, seguido de las rutas absolutas).*
* **Obtener ruta limpia del portapapeles**:
  `yazi-clip.exe get-path`
  *(Lee texto o archivos HDROP del portapapeles, limpia comillas, URIs y markdown, y devuelve la ruta canónica).*
* **Vaciar portapapeles**:
  `yazi-clip.exe clear`
* **Mover archivo o carpeta (Win32 instantáneo)**:
  `yazi-clip.exe move-file "<origen>" "<destino>"`
* **Mover a la Papelera de Reciclaje**:
  `yazi-clip.exe delete-file "<ruta_del_archivo_o_carpeta>"`
* **Resolver ruta corta 8.3 (soporte >260 chars)**:
  `yazi-clip.exe short-path "<ruta>"`
* **Abrir archivo con aplicación o predeterminada (soporte >260 chars)**:
  `yazi-clip.exe open-file [--app "<exe>" [--app-arg "<arg>"]] <archivos...>`
* **Conteo recursivo Win32 (`FindFirstFileExW`, salida `dirs|files|bytes`)**:
  `yazi-clip.exe dir-stats "<ruta>"`
* **Búsqueda progresiva de contenido (BFS + multi-palabra AND, bloqueado en `G:`/`H:`/`\\`)**:
  `yazi-clip.exe smart-search <rga|rg|auto> <smart|local|all|auto> "<cwd>" "<consulta>"`
* **Vista previa de coincidencia para `fzf` (`pdftotext`/`bat`/`rga-preproc`)**:
  `yazi-clip.exe search-preview "<cwd>" "<linea_resultado>"`

---

## Compilacion

Para recompilar manualmente usando el compilador nativo de .NET:

```powershell
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /r:Microsoft.VisualBasic.dll /target:exe /out:yazi-clip.exe yazi-clip.cs
```
