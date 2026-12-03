# tab-colors.yazi

Personaliza el color de las pestanas superiores de Yatline, las carpetas madre exactas y la atenuacion de la primera columna a partir de `colores-pestanas.toml`.

## Modos (`[modos]` en `colores-pestanas.toml`)
- `por_rutas`: pinta cada pestana segun la carpeta (y opcionalmente sus subcarpetas) declarada en `[[ruta]]`. Si coinciden padre e hija, prevalece la ruta mas especifica.
- `por_degradado_pestanas`: aplica una escala fija de 9 colores (verde a rojo) segun la posicion `1..9` de cada pestana.
- Si ambos estan en `true`, prevalece `por_rutas`.

## Caracteristicas
- Un solo campo `color = "#rrggbb"` por ruta con colores puros al 100% sin opacacion (`atenuacion_inactiva = 0.0`).
- Letra uniforme negra (`letra_pestanas = "#000000"`) en todas las pestanas coloreadas y en la pestana activa por defecto.
- Toda pestana activa (con color propio o default del tema) lleva negrita, subrayado (`subrayar_activa = true`) y un pin de color cromaticamente opuesto rodeando el numero (`pin_numero_activa = true`), conservando ancho simetrico (`ancho_pestana = 12`).
- Pintado automatico del texto e icono de las carpetas madre exactas con descarte O(1) para mantener 120 FPS (`colorear_carpetas_madre = true`).
- Recarga en caliente mediante `<F5>` (`plugin tab-colors -- reload-silent`).
