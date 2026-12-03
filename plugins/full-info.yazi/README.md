# full-info.yazi

Linemode personalizado (`full_info`) que muestra en la lista principal el tamano o conteo de elementos junto a la fecha de modificacion.

## Comportamiento
- En carpetas: muestra el conteo de elementos (`N items`) si la carpeta ya fue visitada en el historial de Yazi, o `-`.
- En archivos: formatea el tamano en `KB`, `MB` o `GB`.
- Agrega la fecha `DD/MM/AA HH:MM` con cache por minuto en memoria para evitar llamadas repetidas a `os.date` en cada fotograma.

## Activacion
- En `init.lua`: `require("full-info"):setup()`.
- En `yazi.toml`: `linemode = "full-info"`.
