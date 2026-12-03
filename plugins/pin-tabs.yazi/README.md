# pin-tabs.yazi

Fija pestañas importantes con `t p`, las protege contra cierre accidental (`Ctrl+c` / `Ctrl+w`), conserva libremente su navegación en subcarpetas y las restaura automáticamente al volver a abrir Yazi desde `pestanas-fijas.toml`.

## Atajos

- `t p`: Fijar o desfijar la pestaña activa.
- `Ctrl+c` / `Ctrl+w`: Bloqueados en pestañas fijadas; funcionan normalmente en pestañas no fijadas.

## Integración visual

- Se integra directamente con `tab-colors.yazi` mostrando un puntito sutil (`icono_fijada = "•"`, `color_fijada = "#ff1744"` en `colores-pestanas.toml`).
- Conserva el estado exacto de la carpeta actual al cambiar entre pestañas y al cerrar/reabrir Yazi (incluso con `Alt+Q`).
