# pdf-preview.yazi

Previsualizador de archivos PDF en Yazi compatible con rutas largas (`>260` caracteres) en Windows.

## Funcionamiento
- Para rutas normales (`<240` caracteres), delega directamente en el previsualizador nativo `pdf` de Yazi (`pdftoppm` / Poppler).
- Para rutas largas, resuelve el nombre corto 8.3 mediante `yazi-clip.exe short-path` antes de invocar al previsualizador nativo, evitando errores de acceso en Windows.

## Requisitos
- `pdftoppm` (Poppler) en `PATH`.
- `yazi-clip.exe` compilado en `%APPDATA%\yazi\config\yazi-clip\yazi-clip.exe` (solo necesario para rutas mayores a 240 caracteres).
