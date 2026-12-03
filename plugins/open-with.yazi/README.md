# open-with.yazi

Selector interactivo "Abrir con..." por categorias de archivo configurado externamente en `programas-abrir.toml`.

## Comportamiento
- Solo aplica a archivos: si se invoca sobre una carpeta, muestra aviso y evita aperturas erroneas con editores de texto.
- Muestra siempre `Aplicacion predeterminada (Windows)` como opcion `[1]`, seguida de los programas instalados definidos para la categoria de la extension (video, audio, pdf, word, excel, powerpoint, imagen, texto_codigo, comprimido, otros).
- Navegacion con flechas (`Up`/`Down` o `j`/`k`) + `Enter`, teclas numericas `1..9`, o `Esc`/`q` para cancelar.

## Atajo (`keymap.toml`)
- `O`: `plugin open-with`
