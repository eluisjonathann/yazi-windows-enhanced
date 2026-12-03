# lnk.yazi 🔗
> **Plugin de Integración de Accesos Directos de Windows `.lnk` para Yazi File Manager**

`lnk.yazi` es un plugin diseñado específicamente para el administrador de archivos **Yazi** en **Windows**, que resuelve los problemas de incompatibilidad entre la navegación rápida en terminales, los enlaces simbólicos de NTFS y la sincronización de carpetas en **Google Drive**.

---

## 📌 ¿Por qué se creó este plugin? (El Problema y la Solución)

### El Problema
1. **Error en Google Drive con Symlinks**: Al crear enlaces simbólicos de NTFS (`link` o `mklink`) dentro de carpetas sincronizadas con Google Drive para Escritorio, la aplicación de Google emite un error bloqueante: *"No se pueden subir algunos archivos"*, rechazando la subida para evitar bucles en la nube.
2. **Deficiencia de Yazi con accesos `.lnk`**: El Explorador de Windows y Google Drive aceptan archivos de acceso directo tradicionales `.lnk` sin ningún error. Sin embargo, por defecto, Yazi interpreta los archivos `.lnk` como archivos binarios planos, por lo que al presionar `Enter` o `l` intentaba abrirlos con editores externos (como Notepad++) en lugar de ingresar a la carpeta destino.

### La Solución (`lnk.yazi`)
Este plugin permite:
1. **Crear accesos `.lnk` nativos de Windows** directamente dentro de Yazi al copiar (`y`) y presionar el guion simple (`-`). Google Drive los sube y sincroniza **al 100% sin ningún error**.
2. **Navegar archivos `.lnk` fluidamente en Yazi** con las teclas `➔`, `l` o `Enter` como si fueras navegando por carpetas nativas.
3. **Navegación Simétrica de Retorno**: Al presionar la flecha izquierda (`⬅` / `h`) estando dentro del destino de un `.lnk`, el plugin **recuerda de dónde venías y te regresa a la carpeta de origen**, emulando perfectamente el comportamiento de un Symlink pero sin sus problemas en la nube.

---

## 📂 Estructura y Ubicación de Archivos

Todos los componentes de la solución están guardados en tu directorio de configuración de Yazi:

| Componente | Ubicación Relativa | Descripción |
| :--- | :--- | :--- |
| **Plugin Lua** | `plugins/lnk.yazi/main.lua` | Script de lógica interna para Yazi (intercepta acciones `open`, `open_tab`, `leave`, `create`). |
| **Documentación** | `plugins/lnk.yazi/README.md` | Este documento con todos los detalles técnicos y guías de uso. |
| **Motor Backend (C#)** | `tools/yazi-clip/yazi-clip.cs` | Código fuente en C# con las llamadas nativas a COM de Windows. |
| **Ejecutable Compilado** | `yazi-clip/yazi-clip.exe` | Binario ejecutable de alto rendimiento (<2 ms) compilado por `install.ps1`. |
| **Mapeos de Teclado** | `keymap.toml` | Configuración de atajos de teclado de Yazi (`-`, `+`, `➔`, `⬅`, etc.). |

---

## ⚙️ Arquitectura Técnica y Funcionamiento Interno

El sistema funciona combinando el frontend de eventos en **Lua (Yazi)** con un motor ultra rápido compilado en **C# (.NET)**:

```
┌─────────────────────────┐               ┌──────────────────────────┐               ┌─────────────────────────┐
│     Yazi Keymap         │  Llamada Lua  │    lnk.yazi (main.lua)   │  Proceso Spawn  │     yazi-clip.exe       │
│  (-, ➔, ⬅, t, Enter)    ├──────────────►│   (Estado y Navegación) │──────────────►│ (Windows COM APIs)      │
└─────────────────────────┘               └────────────┬─────────────┘               └────────────┬────────────┘
                                                       │                                          │
                                                       ▼                                          ▼
                                           Pila de Orígenes (Memoria)                    Operaciones .lnk (<2ms)
                                         state.origins[destino] = origen                  create-lnk / resolve-lnk
```

### 1. Backend Nativo en C# (`yazi-clip.exe`)
Para evitar el retraso de ejecutar scripts en PowerShell (~1.5 segundos por llamada), se extendió el ejecutable nativo en C# de `yazi-clip.cs` añadiendo dos métodos de bajo nivel utilizando el objeto COM `WScript.Shell` (CLSID `72C24DD5-D70A-438B-8A42-98424B88AFB8`):
* `create-lnk <archivo_o_lista> <carpeta_destino>`: Crea accesos directos `.lnk` formateados con la ruta objetivo y directorio de trabajo (*working directory*) configurados.
* `resolve-lnk <ruta_acceso.lnk>`: Lee la cabecera binaria del `.lnk` y devuelve en tiempo de ejecución (`STDOUT`) la ruta destino limpia en menos de 2 milisegundos.

### 2. Frontend en Lua (`lnk.yazi/main.lua`)
* **Acción `create`**: Obtiene las rutas copiadas (*yanked*) en Yazi y las envía a `yazi-clip.exe create-lnk` para crear el archivo `.lnk`.
* **Acción `open`**: 
  * Si el elemento seleccionado finaliza en `.lnk`, resuelve su destino con `yazi-clip.exe resolve-lnk`.
  * Si el destino es un directorio, **guarda en la pila de estado (`state.origins`) la carpeta actual de origen** y emite la orden de navegación `cd` al destino.
  * Si no es un `.lnk`, mantiene el comportamiento estándar de `smart-enter`.
* **Acción `open_tab`**: Similar a `open`, pero abre la carpeta de destino en una **nueva pestaña** de Yazi (`tab_create`).
* **Acción `leave`**: 
  * Revisa si existe un origen guardado para el directorio actual.
  * Si existe, emite `cd` de regreso a la carpeta de donde venías y limpia el registro.
  * Si no proviene de un enlace `.lnk`, ejecuta la acción nativa de Yazi `leave` (sube un nivel `..`).

---

## Guía de Atajos de Teclado Mapeados (`keymap.toml`)

| Tecla / Atajo | Acción Interna | Descripción |
| :--- | :--- | :--- |
| **`-`** (Guion simple) | `plugin lnk -- --action=create` | Crea un acceso directo `.lnk` nativo de los elementos copiados (`y`). |
| **`➔`** (Flecha Derecha) | `plugin lnk -- --action=open` | Navega al destino del `.lnk` o abre en terminal con `micro` / app por defecto. |
| **`l`** / **`<Enter>`** | `plugin lnk -- --action=open` | Mismo comportamiento de apertura fluida en terminal / sistema. |
| **`⬅`** (Flecha Izquierda) | `plugin lnk -- --action=leave` | **Regresa a la carpeta de origen exacta** desde donde abriste el `.lnk`. |
| **`h`** | `plugin lnk -- --action=leave` | Mismo comportamiento de retorno fluido (Vim keybinding). |
| **`<Ctrl+Right>`** / **`<Ctrl+Left>`** / **`<Ctrl+L>`** | `plugin lnk -- --action=open_gui` | **Apertura Inteligente GUI**: Abre archivos Markdown y texto/apuntes en **Mowl**; archivos de código y configuraciones en **Notepad++**; multimedia, PDFs, imágenes y Office en su app por defecto; y en carpetas **navega al interior**. |

---

## 🧪 Ejemplo de Flujo Práctico

1. Estás en `C:\Users\TuUsuario\Documents\Material` y la copias con la tecla **`y`**.
2. Te desplazas a `C:\Users\TuUsuario\Projects\Curso` y presionas **`-`**.
3. Se crea el archivo `Material.lnk`.
4. Presionas la **Flecha Derecha (`➔`)** sobre `Material.lnk` -> Entras a `C:\Users\TuUsuario\Documents\Material`.
5. Presionas la **Flecha Izquierda (`⬅`)** -> **Vuelves inmediatamente a `C:\Users\TuUsuario\Projects\Curso`**.

---

*Documentación creada en Agosto de 2026.*
