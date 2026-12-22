# 02. Manual de usuario de Yazi
## Gestor de archivos TUI, configuración e integración con Debian, Hyprland y Wayland

**Edición:** guía de aprendizaje y operación  
**Versión de referencia de Yazi:** 26.9.1  
**Entorno documentado:** Debian Testing, Hyprland/Wayland, Kitty  
**Configuración de referencia:** `~/.dotfiles/shell/yazi/`  
**Idioma:** castellano

> Este manual combina la documentación oficial de Yazi con la configuración concreta de la estación de trabajo descrita en `MANUAL-Yazi.md`. No todas las funciones que aparecen aquí pertenecen al programa base: las personalizaciones, plugins, scripts y dependencias externas están identificados expresamente.

---

# Índice

1. [Objetivo y alcance](#1-objetivo-y-alcance)
2. [Qué es Yazi](#2-qué-es-yazi)
3. [Conceptos esenciales](#3-conceptos-esenciales)
4. [Instalación y verificación](#4-instalación-y-verificación)
5. [Primera ejecución](#5-primera-ejecución)
6. [Interfaz y navegación](#6-interfaz-y-navegación)
7. [Selección y operaciones con archivos](#7-selección-y-operaciones-con-archivos)
8. [Búsqueda, filtros y navegación rápida](#8-búsqueda-filtros-y-navegación-rápida)
9. [Pestañas, tareas y productividad](#9-pestañas-tareas-y-productividad)
10. [Apertura de archivos y openers](#10-apertura-de-archivos-y-openers)
11. [Previsualización de contenido](#11-previsualización-de-contenido)
12. [Configuración de Yazi](#12-configuración-de-yazi)
13. [Personalización de atajos](#13-personalización-de-atajos)
14. [Temas y flavors](#14-temas-y-flavors)
15. [Plugins y gestor de paquetes `ya`](#15-plugins-y-gestor-de-paquetes-ya)
16. [Integración con Git](#16-integración-con-git)
17. [Acciones avanzadas de esta estación](#17-acciones-avanzadas-de-esta-estación)
18. [Integración con Hyprland, Kitty y el escritorio](#18-integración-con-hyprland-kitty-y-el-escritorio)
19. [Integración con la terminal y scripts](#19-integración-con-la-terminal-y-scripts)
20. [Administración de la configuración versionada](#20-administración-de-la-configuración-versionada)
21. [Diagnóstico y resolución de problemas](#21-diagnóstico-y-resolución-de-problemas)
22. [Seguridad, integridad y buenas prácticas](#22-seguridad-integridad-y-buenas-prácticas)
23. [Flujos de trabajo completos](#23-flujos-de-trabajo-completos)
24. [Plan de aprendizaje: de cero a experto](#24-plan-de-aprendizaje-de-cero-a-experto)
25. [Referencia rápida de atajos](#25-referencia-rápida-de-atajos)
26. [Glosario](#26-glosario)
27. [Documentación y referencias](#27-documentación-y-referencias)

---

# 1. Objetivo y alcance

Yazi es un gestor de archivos para terminal. Su interfaz es textual, pero sus capacidades van bastante más allá de listar directorios: puede navegar, seleccionar, copiar, mover, renombrar, borrar, previsualizar, buscar, abrir archivos con aplicaciones externas y extenderse mediante plugins.

El objetivo de esta guía es que una persona sin experiencia previa pueda:

- Instalar y ejecutar Yazi.
- Entender su interfaz y su modelo de navegación.
- Administrar archivos y directorios con seguridad.
- Encontrar archivos por nombre o contenido.
- Utilizar previews para inspeccionar documentos, imágenes, videos y archivos comprimidos.
- Configurar atajos, openers, reglas MIME y temas.
- Instalar y mantener plugins.
- Integrar Yazi con Git, Hyprland, Kitty y aplicaciones gráficas.
- Automatizar tareas mediante scripts.
- Diagnosticar fallas y mantener una configuración reproducible.

## 1.1. Cómo leer este manual

Se utilizan tres etiquetas conceptuales:

- **[Yazi estándar]:** funcionalidad incluida en Yazi, con independencia de esta configuración particular.
- **[Estación]:** comportamiento documentado para la configuración de esta workstation.
- **[Dependencia externa]:** requiere un programa, plugin, script o integración adicional.

La configuración de referencia está versionada en:

```text
~/.dotfiles/shell/yazi/
```

y se enlaza hacia:

```text
~/.config/yazi/
```

El aprovisionamiento se realiza mediante los objetivos `make shell`, `make hyprland` o `devctl refresh`, según el flujo de trabajo del repositorio.

**Importante:** el manual de la estación describe los nombres y el comportamiento esperado de sus atajos, scripts y componentes. Para modificar su implementación exacta hay que inspeccionar los archivos reales del repositorio; no conviene reconstruirlos de memoria.

---

# 2. Qué es Yazi

Yazi es un gestor de archivos TUI (*Text User Interface*) escrito en Rust. Está diseñado para ofrecer navegación rápida, operaciones asíncronas y previsualización de archivos desde una terminal.

No es un shell ni un explorador gráfico tradicional. Es una aplicación interactiva que se ejecuta dentro de un emulador de terminal.

## 2.1. Yazi, un gestor TUI y un explorador gráfico

| Herramienta | Tipo | Uso típico |
|---|---|---|
| Yazi | TUI | Gestión de archivos desde terminal |
| Nautilus | GUI | Exploración gráfica integrada con GNOME |
| Dolphin | GUI | Exploración gráfica integrada con KDE |
| Ranger | TUI | Gestor de archivos basado en Python |
| lf | TUI | Gestor de archivos ligero |
| Midnight Commander | TUI | Gestor de archivos de doble panel |
| `find` / `fd` | CLI | Búsqueda de archivos |
| `cp` / `mv` / `rm` | CLI | Operaciones directas desde shell |

Yazi no reemplaza todas las herramientas anteriores. Las complementa y, mediante openers y scripts, puede integrarse con aplicaciones gráficas.

## 2.2. Arquitectura funcional

```mermaid
flowchart TD
    U[Usuario] --> T[Terminal: Kitty]
    T --> Y[Yazi]
    Y --> FS[Sistema de archivos]
    Y --> P[Plugins Lua]
    Y --> O[Openers]
    Y --> V[Previewers y preloaders]
    Y --> C[Clipboard y servicios del escritorio]
    O --> A[Aplicaciones externas]
    V --> D[Herramientas: ffmpeg, poppler, 7z, etc.]
    P --> X[Acciones y extensiones]
    C --> W[Wayland / Hyprland]
```

Yazi coordina la interfaz y las operaciones. Algunas tareas dependen de programas externos: por ejemplo, `ffmpeg` para video, `pdftoppm` para PDF o `7z` para archivos comprimidos.

## 2.3. Ventajas principales

- Navegación rápida por teclado.
- Operaciones de archivos concurrentes.
- Previsualización de múltiples formatos.
- Búsqueda mediante herramientas externas.
- Integración con Git.
- Configuración declarativa mediante TOML.
- Extensibilidad mediante plugins Lua.
- Integración con el escritorio y el portapapeles.
- Posibilidad de mantener toda la configuración bajo control de versiones.

## 2.4. Qué no hace Yazi por sí solo

Yazi no es:

- Un editor de texto completo.
- Un gestor de discos ni un reemplazo de `udisksctl`.
- Un gestor de versiones Git completo.
- Un sistema de backup.
- Un antivirus.
- Un administrador de permisos centralizado.
- Un reemplazo universal de los diálogos GTK/Qt.

Estas tareas se delegan a aplicaciones, comandos, plugins o servicios especializados.

---

# 3. Conceptos esenciales

## 3.1. TUI

Una TUI es una interfaz interactiva dibujada con caracteres y secuencias de control dentro de una terminal.

La terminal proporciona:

- Entrada de teclado.
- Eventos de mouse cuando están soportados.
- Colores y estilos.
- Renderizado de texto.
- Protocolos de imagen, si el emulador los implementa.

Por eso la experiencia de Yazi depende en parte del emulador de terminal.

## 3.2. Directorio actual, padre y preview

La interfaz habitual de Yazi utiliza tres paneles:

1. **Padre:** muestra el directorio que contiene al directorio actual.
2. **Actual:** muestra los elementos del directorio donde se está navegando.
3. **Preview:** intenta mostrar una vista previa del elemento bajo el cursor.

En esta estación la proporción está configurada como `[2, 3, 5]`.

```mermaid
flowchart LR
    A[Panel padre<br/>20%] --- B[Panel actual<br/>30%] --- C[Preview<br/>50%]
```

La proporción es una configuración de esta estación, no un requisito universal de Yazi.

## 3.3. Cursor y selección

- **Cursor:** elemento sobre el que está posicionado el foco.
- **Selección:** conjunto de elementos marcados para una operación.
- **Yank:** registro interno de elementos copiados o cortados.
- **Hovered:** elemento actualmente bajo el cursor.
- **CWD:** directorio de trabajo actual (*Current Working Directory*).

El cursor y la selección no son lo mismo. Un elemento puede estar bajo el cursor sin estar seleccionado.

## 3.4. Operaciones asíncronas

Las copias, movimientos, borrados y otras operaciones pueden ejecutarse como tareas en segundo plano. El administrador de tareas permite observar su progreso y errores.

Esto evita bloquear innecesariamente la navegación mientras se realizan operaciones largas.

## 3.5. Preview, opener, fetcher y preloader

Son conceptos diferentes:

| Componente | Responsabilidad |
|---|---|
| Previewer | Genera el contenido mostrado en el panel de vista previa |
| Preloader | Prepara o almacena en caché contenido antes de necesitarlo |
| Fetcher | Obtiene metadatos para mostrar información adicional |
| Opener | Ejecuta una aplicación o comando para abrir un elemento |
| Plugin funcional | Ejecuta una acción invocada mediante un atajo |

No hay que confundir previsualizar un PDF con abrirlo en un lector PDF. Son operaciones distintas.

---

# 4. Instalación y verificación

## 4.1. Instalación en Debian

En Debian, la disponibilidad y el nombre exacto de los paquetes dependen de la suite y de los repositorios habilitados. La configuración de esta estación incorpora Yazi mediante su proceso de aprovisionamiento.

Antes de instalar manualmente, comprobar:

```bash
apt policy yazi
```

Si el paquete está disponible en los repositorios configurados:

```bash
sudo apt update
sudo apt install yazi
```

Si se utiliza otra vía de instalación, mantener alineadas las versiones de `yazi` y `ya`.

## 4.2. Verificar binarios y versiones

```bash
yazi --version
ya --version
```

Comprobar ubicación:

```bash
command -v yazi
command -v ya
```

La versión de referencia de este manual es **26.9.1**, que es la versión consignada en la configuración de la estación. Si se actualiza Yazi, revisar la documentación correspondiente a esa versión.

## 4.3. Verificar dependencias de la estación

La configuración utiliza herramientas complementarias para previews y acciones.

| Función | Herramienta | Paquete indicado en la configuración |
|---|---|---|
| Preview PDF | `pdftoppm` | `poppler-utils` |
| Preview SVG | `resvg` | `resvg` |
| AVIF, HEIC, JXL y zoom | `magick` | `imagemagick` |
| Video y audio | `ffmpeg`, `ffprobe` | `ffmpeg` |
| Archivos comprimidos | `7z` | `7zip` |
| Markdown | `glow`, `batcat` / `bat` | `glow`, `bat` |
| CSV | `batcat` / `bat` | `bat` |
| Metadatos multimedia | `mediainfo` | `mediainfo` |
| Metadatos de imágenes | `exiftool` | `libimage-exiftool-perl` |
| Espacio en disco | `duf` | `duf` |
| Git TUI | `lazygit` | `lazygit` |
| Búsqueda por contenido | `rga` | `ripgrep-all` |
| Saltos por frecuencia | `zoxide` | `zoxide` |
| Búsqueda difusa | `fzf` | `fzf` |

Comprobar dependencias:

```bash
for bin in yazi ya ffmpeg ffprobe pdftoppm magick 7z \
           glow bat batcat mediainfo exiftool duf lazygit \
           rga zoxide fzf; do
    if command -v "$bin" >/dev/null 2>&1; then
        printf 'OK      %s -> %s\n' "$bin" "$(command -v "$bin")"
    else
        printf 'FALTA   %s\n' "$bin"
    fi
done
```

No todas las herramientas son obligatorias para arrancar Yazi. La ausencia de una dependencia suele afectar una capacidad concreta, como el preview de un formato o una acción personalizada.

## 4.4. Permisos y contexto de usuario

Yazi debe ejecutarse normalmente como usuario sin privilegios. No se recomienda iniciarlo con `sudo` para administrar archivos del usuario.

Si hay que modificar archivos del sistema, es preferible invocar una herramienta específica con autorización controlada, en lugar de ejecutar todo el gestor como root.

---

# 5. Primera ejecución

## 5.1. Iniciar Yazi

```bash
yazi
```

Para salir:

- `q`: salir conservando el comportamiento habitual del wrapper.
- `Q`: salir sin conservar el cambio de directorio del shell wrapper, cuando se utiliza ese mecanismo.

La ayuda integrada se abre con:

```text
F1
~
```

## 5.2. Ejecutarlo desde un directorio concreto

```bash
yazi ~/Documentos
```

También se puede iniciar desde el directorio actual:

```bash
cd ~/Proyectos
yazi
```

## 5.3. El wrapper de shell `y`

La documentación oficial recomienda una función de shell que ejecuta Yazi y recupera el directorio en el que se terminó navegando.

La idea es:

1. Crear un archivo temporal.
2. Ejecutar Yazi pasándole `--cwd-file`.
3. Leer el directorio final.
4. Cambiar el directorio del shell.
5. Eliminar el archivo temporal.

Ejemplo para Bash/Zsh:

```bash
function y() {
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")"

    command yazi "$@" --cwd-file="$tmp"

    IFS= read -r -d '' cwd < "$tmp"

    if [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && [ -d "$cwd" ]; then
        builtin cd -- "$cwd"
    fi

    command rm -f -- "$tmp"
}
```

Después de cargar la configuración del shell:

```bash
y
```

**Diferencia importante:** `yazi` es el ejecutable; `y` es una función del shell. Si el wrapper no está configurado, salir de Yazi no cambia el directorio de la terminal desde la que se lo lanzó.

En esta estación, el comportamiento de salida también depende del wrapper utilizado por la configuración de shell.

---

# 6. Interfaz y navegación

## 6.1. Navegación básica

Atajos estándar:

| Tecla | Acción |
|---|---|
| `h` / `←` | Subir al directorio padre |
| `j` / `↓` | Mover cursor hacia abajo |
| `k` / `↑` | Mover cursor hacia arriba |
| `l` / `→` | Entrar en el directorio bajo el cursor |
| `Enter` | Abrir el elemento |
| `g g` | Ir al primer elemento |
| `G` | Ir al último elemento |
| `K` | Desplazar preview hacia arriba |
| `J` | Desplazar preview hacia abajo |

En esta estación, `l` está reasignada a `smart-enter`: entra en directorios o abre archivos según el tipo de elemento. Por eso no debe asumirse que se comporta exactamente como el atajo estándar en todas las instalaciones.

## 6.2. Mouse

La configuración de la estación incorpora:

- Click simple: seleccionar o posicionar el cursor.
- Doble click izquierdo: entrar en carpetas o abrir archivos desde el panel actual.
- Rueda: desplazar la lista.

El doble click está implementado en `shell/yazi/init.lua`; no debe confundirse con una garantía del comportamiento estándar en todas las versiones.

## 6.3. Ordenamiento

Yazi permite ordenar por:

- Nombre.
- Nombre natural.
- Extensión.
- Fecha de modificación.
- Fecha de creación, si está disponible.
- Tamaño.
- Orden aleatorio.

Atajos estándar:

| Secuencia | Acción |
|---|---|
| `, a` | Alfabético |
| `, A` | Alfabético inverso |
| `, n` | Natural |
| `, e` | Extensión |
| `, m` | Fecha de modificación |
| `, s` | Tamaño |
| `, r` | Aleatorio |

En la estación, el orden predeterminado es alfabético, insensible a mayúsculas, con directorios primero. Se utiliza `sort_translit = false` y `sort_fallback = "alphabetical"` según el archivo de configuración documentado.

## 6.4. Linemode: información junto al nombre

La linemode agrega información a la derecha de cada elemento.

Atajos de esta estación:

| Secuencia | Acción |
|---|---|
| `m m` | Mostrar fecha |
| `m n` | Sin información adicional |
| `m s` | Mostrar tamaño |

La configuración inicial utiliza `linemode = "size"`.

Las opciones estándar incluyen `none`, `size`, `btime`, `mtime`, `permissions` y `owner`, además de linemodes personalizados implementables con Lua.

## 6.5. Mostrar archivos ocultos

Atajos:

- Estándar: `.`
- Estación: `Ctrl+h`

Los archivos ocultos en Unix suelen comenzar con punto: `.config`, `.ssh`, `.local`.

Mostrar archivos ocultos es útil para administración, pero aumenta el ruido visual en directorios de uso cotidiano.

---

# 7. Selección y operaciones con archivos

## 7.1. Seleccionar elementos

| Tecla | Acción |
|---|---|
| `Space` | Alternar selección del elemento bajo el cursor |
| `v` | Entrar en modo visual |
| `V` | Modo visual para deseleccionar |
| `Ctrl+a` | Seleccionar todo |
| `Ctrl+r` | Invertir selección |
| `Esc` | Cancelar selección |

La selección permite operar sobre varios elementos en una sola acción.

## 7.2. Copiar

Método estándar:

1. Posicionarse sobre un archivo o seleccionar varios.
2. Pulsar `y`.
3. Navegar al destino.
4. Pulsar `p`.

En esta estación:

- `F5`: copiar.
- `p`: pegar inteligente.

La acción `smart-paste` puede entrar en una carpeta si el cursor está sobre ella; esto evita tener que abrir el directorio antes de pegar.

## 7.3. Cortar y mover

Método estándar:

1. Seleccionar elementos.
2. Pulsar `x`.
3. Navegar al destino.
4. Pulsar `p`.

En esta estación:

- `F6`: cortar.
- `p`: pegar inteligente.

Cortar y pegar mueve los elementos. No es lo mismo que copiar.

## 7.4. Renombrar

Método estándar:

```text
r
```

En esta estación:

```text
F2
```

El atajo personalizado posiciona el cursor antes de la extensión, lo que facilita cambiar `informe.pdf` sin modificar accidentalmente `.pdf`.

Antes de confirmar, revisar:

- Nombre completo.
- Extensión.
- Directorio de destino.
- Posibles colisiones con otros nombres.

## 7.5. Crear archivos y carpetas

Método estándar:

```text
a
```

El nombre terminado en `/` crea un directorio.

Ejemplos:

```text
notas.md
proyecto/
```

En esta estación:

- `Ctrl+n`: crear archivo.
- `F7`: nueva carpeta.

## 7.6. Papelera y borrado permanente

Hay dos operaciones diferentes:

- **Enviar a papelera:** permite recuperar el elemento si la papelera está disponible.
- **Eliminar permanentemente:** elimina sin pasar por la papelera.

Atajos de esta estación:

| Atajo | Acción |
|---|---|
| `F8` | Mover a papelera |
| `Delete` | Mover a papelera |
| `Shift+Delete` | Eliminar permanentemente |

Atajos estándar:

| Atajo | Acción |
|---|---|
| `d` | Mover a papelera |
| `D` | Eliminar permanentemente |

No confundir la papelera integrada de Yazi con `rm`. La recuperación depende de que la operación haya sido enviada efectivamente a la papelera y de que el backend correspondiente siga disponible.

## 7.7. Copiar rutas y nombres

| Secuencia | Acción |
|---|---|
| `c c` | Copiar ruta completa |
| `c d` | Copiar ruta del directorio |
| `c f` | Copiar nombre |
| `c n` | Copiar nombre sin extensión |

Estas acciones son útiles al trabajar con terminales, editores, scripts y documentación.

## 7.8. Enlaces simbólicos y duros

Yazi estándar contempla acciones para crear enlaces a partir de los elementos copiados:

| Tecla | Acción |
|---|---|
| `-` | Enlace simbólico absoluto |
| `_` | Enlace simbólico relativo |
| `Ctrl+-` | Enlace duro |

Un enlace simbólico referencia una ruta. Un enlace duro crea otra entrada al mismo inode, dentro de las restricciones del sistema de archivos.

Antes de crear enlaces, entender si el destino es relativo o absoluto y qué sucede si se mueve el directorio que contiene el enlace.

---

# 8. Búsqueda, filtros y navegación rápida

## 8.1. Filtro de la vista actual

```text
f
```

Reduce la lista visible según el texto introducido. No equivale a una búsqueda recursiva de todo el árbol.

En esta estación, `F` ejecuta `smart-filter`: si el filtro deja una única carpeta posible, puede entrar automáticamente en ella.

## 8.2. Encontrar dentro de la lista

| Tecla | Acción |
|---|---|
| `/` | Buscar hacia adelante |
| `?` | Buscar hacia atrás |
| `n` | Siguiente coincidencia |
| `N` | Coincidencia anterior |

Esto sirve para recorrer coincidencias en el listado actual.

## 8.3. Buscar archivos por nombre

Yazi utiliza `fd` para la búsqueda estándar por nombre cuando está disponible.

```text
s
```

En esta estación:

```text
z
Ctrl+p
```

invoca el flujo de búsqueda con `fzf`.

## 8.4. Buscar por contenido

La búsqueda estándar:

```text
S
```

utiliza `ripgrep` para buscar contenido.

En esta estación:

```text
Ctrl+f
```

utiliza `rga` (*ripgrep-all*) para buscar dentro de documentos y formatos compatibles, incluidos PDFs cuando las herramientas auxiliares están disponibles.

La búsqueda por contenido puede ser más costosa que la búsqueda por nombre. Es conveniente acotar el directorio antes de ejecutarla.

## 8.5. Saltar a directorios frecuentes con zoxide

En esta estación:

```text
Z
Ctrl+g
```

invoca el plugin integrado de navegación mediante `zoxide`.

`zoxide` aprende de los directorios visitados y permite saltar a ubicaciones frecuentes sin recorrer manualmente el árbol.

## 8.6. Ir a una ruta

En esta estación:

```text
Ctrl+l
```

abre la entrada interactiva para escribir una ruta.

Es útil para saltar directamente a:

```text
/etc
/var/log
~/Proyectos
~/.config
/mnt
```

## 8.7. Marcadores

Atajos de esta estación:

| Atajo | Acción |
|---|---|
| `g B` | Guardar carpeta actual como marcador |
| `g b` | Ir a un marcador |

Los marcadores se almacenan en:

```text
~/.config/yazi/bookmarks
```

Son apropiados para rutas estables de trabajo: repositorios, documentación, backups, montajes o directorios administrativos.

## 8.8. Recientes

```text
g r
```

Navega los elementos registrados en:

```text
~/.local/share/recently-used.xbel
```

La lista depende de que las aplicaciones y el entorno de escritorio registren correctamente los archivos recientes.

## 8.9. Ubicaciones especiales

Atajos personalizados:

| Atajo | Destino |
|---|---|
| `g m` | Unidades y USB montados |
| `g v` | Recursos de red / MTP mediante GVFS |
| `g D` | Descargas |
| `g t` | Papelera integrada |

---

# 9. Pestañas, tareas y productividad

## 9.1. Pestañas

Yazi permite mantener varias ubicaciones abiertas.

Atajos estándar:

| Secuencia | Acción |
|---|---|
| `t t` | Nueva pestaña en el directorio actual |
| `1`–`9` | Ir a una pestaña |
| `[` | Pestaña anterior |
| `]` | Pestaña siguiente |
| `{` | Intercambiar con pestaña anterior |
| `}` | Intercambiar con pestaña siguiente |
| `Ctrl+c` | Cerrar pestaña |

En esta estación:

| Atajo | Acción |
|---|---|
| `Ctrl+t` | Nueva pestaña |
| `Ctrl+w` | Cerrar pestaña |

Las pestañas permiten trabajar, por ejemplo, con origen y destino de una copia sin perder contexto.

## 9.2. Administrador de tareas

```text
w
```

Muestra tareas en curso o fallidas, como:

- Copias.
- Movimientos.
- Borrados.
- Descargas.
- Procesamiento de plugins.

Si una operación parece no terminar, revisar el administrador antes de iniciar otra operación equivalente.

## 9.3. Historial de navegación

En esta estación:

- `Alt+Left`: atrás.
- `Alt+Right`: adelante.
- `Alt+Up`: subir al directorio padre.

Es especialmente útil al recorrer árboles profundos y volver a ubicaciones anteriores.

---

# 10. Apertura de archivos y openers

## 10.1. Qué es un opener

Un opener es una regla que indica qué comando o aplicación debe abrir un archivo.

Por ejemplo:

- PDF → Zathura.
- Imagen → imv.
- Texto → editor.
- Video → reproductor.
- Directorio → editor o terminal, según la acción.

Los openers se definen en `yazi.toml`, bajo `[opener]`, y se seleccionan mediante reglas de apertura.

## 10.2. Abrir y abrir con…

Atajos estándar:

- `o`: abrir.
- `O`: abrir de forma interactiva.
- `Enter`: abrir.
- `Shift+Enter`: apertura interactiva, si el terminal soporta la combinación.

En esta estación:

| Atajo | Acción |
|---|---|
| `F3` | Abrir o previsualizar el elemento |
| `F4` | Abrir con… selector interactivo |
| `l` | Entrar en carpeta o abrir archivo |

## 10.3. Openers de esta estación

La configuración documentada define:

| Tipo de elemento | Comportamiento |
|---|---|
| Carpetas (`folder/*`) | Zed como primer opener de `edit` |
| Carpetas con `F4` | Neovim, VS Code, nano, Dev (tmux: nvim + agy), Kitty y `xdg-open` |
| PDF | Zathura o aplicación del sistema |
| Imágenes | imv para Wayland, Swappy para anotar o aplicación del sistema |
| Otros | `xdg-open` y opción de revelar carpeta contenedora |

La selección exacta depende de las reglas y de los binarios instalados.

## 10.4. Ejemplo conceptual de configuración

```toml
[opener]
edit = [
    { run = "$EDITOR %s", block = true, for = "unix" },
]

open = [
    { run = "xdg-open %s1", orphan = true },
]

[open]
prepend_rules = [
    { mime = "text/*", use = "edit" },
    { mime = "application/pdf", use = "open" },
]
```

Este fragmento es ilustrativo; no reemplaza la configuración real de la estación.

Parámetros importantes:

- `%s`: rutas de todos los elementos seleccionados.
- `%s1`: ruta del primer elemento.
- `%S`: URL de los elementos.
- `%d`: directorios contenedores.
- `block = true`: Yazi espera a que termine el proceso interactivo.
- `orphan = true`: el proceso puede continuar aunque Yazi finalice.
- `desc`: descripción mostrada en selectores.

## 10.5. Diagnóstico de apertura

Si un archivo no se abre:

1. Identificar el MIME con `file --mime-type archivo`.
2. Comprobar el binario con `command -v`.
3. Revisar la regla correspondiente en `yazi.toml`.
4. Probar el comando manualmente desde una terminal.
5. Revisar si el opener requiere `block` u `orphan`.
6. Revisar la ayuda integrada y los logs disponibles.

---

# 11. Previsualización de contenido

## 11.1. Cómo funciona

El panel de preview intenta representar el contenido del elemento bajo el cursor. Para ello puede utilizar disectores y herramientas externas.

No todos los formatos se renderizan directamente. Algunos requieren conversión o extracción.

## 11.2. Herramientas de esta estación

| Tipo | Herramienta | Dependencia |
|---|---|---|
| PDF | `pdftoppm` | `poppler-utils` |
| SVG | `resvg` | `resvg` |
| AVIF / HEIC / JXL | `magick` | `imagemagick` |
| Zoom de imágenes | `magick` | `imagemagick` |
| Video / audio | `ffmpeg`, `ffprobe` | `ffmpeg` |
| Archivos comprimidos | `7z` | `7zip` |
| Markdown | `glow`, `batcat` / `bat` | herramientas instaladas |
| CSV | `batcat` / `bat` | herramientas instaladas |
| Metadatos | `mediainfo`, `exiftool` | paquetes correspondientes |

## 11.3. Preview de imágenes y terminal

La visualización de imágenes depende del protocolo soportado por el emulador de terminal.

La documentación oficial contempla, entre otros:

- Kitty.
- iTerm2.
- WezTerm.
- Konsole.
- foot.
- Ghostty.

Esta estación utiliza Kitty, que soporta el protocolo de imágenes utilizado por Yazi.

Una imagen que no aparece puede deberse a:

- Terminal incompatible.
- Herramienta de conversión ausente.
- Formato no soportado por el previewer disponible.
- Problemas de dimensiones o memoria.
- Caché desactualizada.
- Configuración de Wayland / escalado.

## 11.4. Zoom

En esta estación:

| Atajo | Acción |
|---|---|
| `+` | Ampliar |
| `-` | Reducir |

Requiere ImageMagick (`magick`).

## 11.5. Mostrar u ocultar preview

En esta estación:

```text
T
```

alterna el panel de preview mediante el plugin `toggle-pane`.

## 11.6. Caché de imágenes

Yazi puede almacenar previews en caché. La configuración permite controlar dimensiones, calidad y directorio de caché.

Si se modifica `max_width` o `max_height`, la documentación oficial indica limpiar la caché:

```bash
ya cache clear
```

No conviene limpiar cachés rutinariamente si no hay un problema concreto: puede obligar a regenerar previews y consumir CPU.

---

# 12. Configuración de Yazi

## 12.1. Directorio de configuración

En sistemas Unix-like:

```text
~/.config/yazi/
```

En esta estación, la configuración fuente está versionada en:

```text
~/.dotfiles/shell/yazi/
```

y se enlaza hacia `~/.config/yazi/`.

## 12.2. Archivos principales

La documentación oficial define tres archivos principales:

| Archivo | Responsabilidad |
|---|---|
| `yazi.toml` | Configuración general, openers, reglas y previewers |
| `keymap.toml` | Atajos |
| `theme.toml` | Tema propio del usuario |

Además, esta estación utiliza:

| Archivo / directorio | Responsabilidad |
|---|---|
| `init.lua` | Inicialización y personalizaciones Lua |
| `package.toml` | Plugins y revisiones fijadas |
| `flavors/` | Paletas visuales |
| `yazi-actions.sh` | Acciones externas |
| `yazi-drag.py` | Ventana GTK4 para arrastrar archivos |
| `yazi.desktop` | Integración con el escritorio |
| `bookmarks` | Marcadores |

## 12.3. Configuración por sobrescritura

Yazi ya incluye valores predeterminados. No es necesario copiar todo el preset para modificar una opción.

Ejemplo:

```toml
# ~/.config/yazi/yazi.toml

[mgr]
show_hidden = true
```

La configuración del usuario sobrescribe el valor predeterminado correspondiente.

## 12.4. Mezcla de configuraciones

Para reglas de apertura, iconos, previewers y keymaps, Yazi ofrece mecanismos para anteponer o agregar reglas.

En keymaps:

- `prepend_keymap`: mayor prioridad que los atajos predeterminados.
- `append_keymap`: menor prioridad que los atajos predeterminados.

Yazi ejecuta la primera coincidencia. Por eso el orden importa.

## 12.5. Configuración alternativa

Se puede iniciar Yazi con otro directorio:

```bash
YAZI_CONFIG_HOME="$HOME/.config/yazi-lab" yazi
```

Esto permite probar cambios sin tocar la configuración principal.

Es una práctica recomendable antes de modificar una instalación de uso diario.

## 12.6. Configuración TOML

TOML utiliza secciones y pares clave/valor.

Ejemplo:

```toml
[mgr]
show_hidden = false
sort_by = "alphabetical"
sort_dir_first = true
linemode = "size"
```

Errores frecuentes:

- Comillas faltantes.
- Tipos incorrectos (`true` no es `"true"`).
- Comas o corchetes mal ubicados.
- Claves duplicadas.
- Secuencias de teclas mal expresadas.

Después de modificar configuración, reiniciar Yazi para comprobar el resultado.

---

# 13. Personalización de atajos

## 13.1. Capas de keymap

El archivo `keymap.toml` contiene capas para diferentes componentes:

| Capa | Uso |
|---|---|
| `[mgr]` | Lista de archivos |
| `[tasks]` | Administrador de tareas |
| `[spot]` | Información del archivo |
| `[pick]` | Selector, por ejemplo Abrir con |
| `[input]` | Campos de entrada |
| `[confirm]` | Diálogos de confirmación |
| `[cmp]` | Autocompletado |
| `[help]` | Ayuda |

Un atajo puede funcionar en una capa y no en otra.

## 13.2. Sintaxis de un atajo

Ejemplo:

```toml
[[mgr.prepend_keymap]]
on = "<C-a>"
run = "select_all"
desc = "Seleccionar todos los elementos"
```

Para una secuencia de dos teclas:

```toml
[[mgr.prepend_keymap]]
on = [ "g", "b" ]
run = "plugin bookmarks"
desc = "Ir a un marcador"
```

La acción `run` debe existir en Yazi o corresponder a un plugin instalado.

## 13.3. Reglas de diseño de atajos

Buenas prácticas:

- Elegir combinaciones fáciles de recordar.
- Mantener consistencia semántica.
- Evitar sobrescribir atajos nativos sin motivo.
- Usar `desc` en castellano.
- Reservar prefijos para familias de acciones.
- Documentar cualquier reasignación.
- Comprobar conflictos con el terminal y el compositor.

## 13.4. Convenciones de esta estación

La configuración documentada establece:

- Atajos personalizados con `desc` en castellano.
- Prefijos compuestos principalmente con `g` o `c`.
- Evitar secuencias que comiencen con teclas individuales ya ocupadas (`d`, `f`, etc.).
- No pisar `g g`, que conserva la navegación al primer elemento.
- `l`, `z` y `Z` se reasignan con descripciones en castellano.

## 13.5. Ayuda integrada

Pulsar:

```text
~
```

o:

```text
F1
```

La ayuda permite consultar los atajos activos y sus descripciones. Es la primera referencia para verificar qué está cargado realmente.

---

# 14. Temas y flavors

## 14.1. Diferencia entre theme y flavor

En Yazi:

- **Flavor:** tema predefinido distribuido como paquete.
- **Theme:** personalización propia del usuario, normalmente `theme.toml`.

Yazi combina ambos. La configuración del usuario tiene prioridad sobre el flavor.

Esto permite actualizar un flavor sin perder ajustes propios.

## 14.2. Flavors de esta estación

La estación dispone de dos variantes:

- `init-hud`
- `init-hud-light`

El script `theme-switch.sh` sincroniza el flavor de Yazi con el tema activo del escritorio.

Los colores del estado Git también están definidos para ambas variantes.

## 14.3. Estructura de un flavor

```text
~/.config/yazi/
├── theme.toml
└── flavors/
    └── nombre.yazi/
        └── flavor.toml
```

## 14.4. Colores y estilos

Los colores pueden especificarse en hexadecimal:

```toml
"#484D66"
```

o mediante nombres predefinidos.

Los estilos permiten controlar:

- `fg`: primer plano.
- `bg`: fondo.
- `bold`.
- `dim`.
- `italic`.
- `underline`.
- `reversed`.
- `crossed`.

## 14.5. Recomendaciones

- No editar directamente un flavor externo si se desea facilitar su actualización.
- Mantener las personalizaciones en `theme.toml`.
- Versionar los flavors propios.
- Probar tema oscuro y claro.
- Verificar contraste y legibilidad en Kitty.

---

# 15. Plugins y gestor de paquetes `ya`

## 15.1. Qué es un plugin

Los plugins amplían las capacidades de Yazi. Se implementan en Lua y se ubican en el directorio `plugins` de la configuración.

Estructura típica:

```text
~/.config/yazi/
├── init.lua
├── yazi.toml
└── plugins/
    └── ejemplo.yazi/
        ├── main.lua
        ├── README.md
        └── LICENSE
```

Un plugin puede ser:

- **Funcional:** se ejecuta mediante un atajo.
- **Previewer:** genera vistas previas.
- **Preloader:** prepara contenido anticipadamente.
- **Fetcher:** obtiene metadatos para la interfaz.

## 15.2. Gestor `ya`

`ya` es la herramienta auxiliar de Yazi. Se utiliza para gestionar plugins y flavors, limpiar cachés y realizar otras tareas.

Comprobar:

```bash
ya --help
ya pkg --help
```

Instalar un plugin:

```bash
ya pkg add yazi-rs/plugins:git
```

Actualizar o sincronizar los paquetes según la modalidad utilizada por el proyecto:

```bash
ya pkg install
```

En esta estación, el manifiesto `package.toml` fija revisiones y hashes para hacer reproducible la instalación.

## 15.3. Plugins de esta estación

El manifiesto documentado incluye:

| Plugin | Función |
|---|---|
| `mount` | Montar y desmontar discos, USB e ISOs |
| `chmod` | Cambiar permisos |
| `smart-paste` | Pegado inteligente |
| `full-border` | Bordes completos |
| `smart-filter` | Filtro con entrada inteligente |
| `toggle-pane` | Alternar paneles |
| `git` | Estado Git |
| `diff` | Comparar archivos |
| `vcs-files` | Listar archivos modificados / untracked |
| `mime-ext` | Información y asociación MIME |
| `piper` | Previews mediante comandos externos |
| `zoom` | Zoom de imágenes |
| `smart-enter` | Entrar en carpetas o abrir archivos |

El documento de la estación también indica que Yazi 26.9.1 incorpora plugins integrados como `fzf`, `zoxide` y `trash`. Estos no se declaran como plugins externos en `package.toml`.

## 15.4. Plugins opcionales y compatibilidad

La configuración no instala `compress` ni `rclone` porque el entorno documentado utiliza la rama estable 26.9.1 y esos plugins requieren nightly según el inventario de la estación.

No instalar plugins sin verificar:

1. Compatibilidad con la versión de Yazi.
2. Dependencias externas.
3. Procedencia y licencia.
4. Revisiones disponibles.
5. Riesgo de ejecutar código Lua de terceros.

## 15.5. Carga defensiva desde `init.lua`

En esta estación algunos plugins se cargan mediante `pcall(require, ...)`.

Ejemplo conceptual:

```lua
local ok, plugin = pcall(require, "full-border")
if ok then
    -- Inicializar el plugin si corresponde.
end
```

`pcall` permite capturar un error de carga sin abortar toda la inicialización.

No debe usarse para ocultar errores indefinidamente: conviene registrar o diagnosticar la causa cuando un plugin esperado no está disponible.

## 15.6. Escribir un plugin propio: visión general

Un plugin mínimo tiene una estructura similar a:

```text
plugins/
└── mi-accion.yazi/
    ├── main.lua
    ├── README.md
    └── LICENSE
```

Ejemplo conceptual de plugin funcional:

```lua
-- plugins/mi-accion.yazi/main.lua
return {
    entry = function()
        ya.notify {
            title = "Mi acción",
            content = "Plugin ejecutado",
            timeout = 3,
        }
    end,
}
```

La API exacta debe contrastarse con la documentación de plugins de la versión instalada. Los plugins se ejecutan en contextos asíncronos salvo que declaren explícitamente una operación síncrona.

Para aprender desarrollo de plugins, estudiar en este orden:

1. Estructura del plugin.
2. Método `entry`.
3. Estado del plugin.
4. Contexto y selección actual.
5. API `ya`.
6. Eventos y acciones.
7. Sincronización entre contextos.
8. Manejo de errores y compatibilidad.

---

# 16. Integración con Git

## 16.1. Estado visual

El plugin `git` muestra signos de estado en el panel actual. Los colores se adaptan a los flavors de la estación.

Esto permite reconocer cambios sin salir del gestor.

## 16.2. Listar archivos modificados

```text
g s
```

Invoca `vcs-files` y muestra archivos modificados o no rastreados del repositorio.

## 16.3. Comparar dos archivos

En esta estación:

1. Marcar un archivo con `Space`.
2. Posicionarse sobre el segundo archivo.
3. Pulsar `Alt+d`.
4. El diff `-Naur` se copia al portapapeles.

La acción se documenta como una comparación entre el archivo seleccionado y el elemento bajo el cursor.

## 16.4. Abrir lazygit

```text
g l
```

Abre `lazygit` en el directorio actual.

Desde allí se pueden gestionar operaciones Git más completas, como staging, commits, ramas y revisión de cambios.

## 16.5. Qué aporta cada herramienta

| Herramienta | Responsabilidad |
|---|---|
| Yazi + plugin Git | Estado visual y navegación por archivos |
| `vcs-files` | Listado de archivos modificados / untracked |
| `diff` | Comparación puntual |
| lazygit | Gestión interactiva de Git |
| Git CLI | Operaciones completas y automatización |

Yazi no sustituye a Git ni a lazygit.

---

# 17. Acciones avanzadas de esta estación

Las siguientes acciones pertenecen a la configuración personalizada, a plugins o a scripts externos. No deben asumirse disponibles en una instalación limpia de Yazi.

## 17.1. Montar y desmontar dispositivos

```text
M
```

Invoca el plugin `mount`.

Permite trabajar con discos, USB e ISOs. El montaje real depende de permisos, dispositivos disponibles y herramientas del sistema.

Precauciones:

- Verificar el dispositivo antes de montar.
- No desmontar un volumen que esté en uso.
- Confirmar que las escrituras terminaron antes de retirar un USB.
- No confundir desmontar con expulsar físicamente.

## 17.2. Cambiar permisos

```text
c m
```

Invoca el plugin `chmod`.

En Linux, los permisos habituales incluyen:

- Lectura (`r`).
- Escritura (`w`).
- Ejecución (`x`).

Antes de modificar permisos recursivamente, comprobar el alcance. Un `chmod -R` incorrecto puede romper permisos de aplicaciones o servicios.

## 17.3. Calcular SHA-256

```text
c h
```

Calcula SHA-256 de la selección, copia el resultado al portapapeles y muestra una notificación.

SHA-256 permite comparar integridad:

```bash
sha256sum archivo.iso
```

Dos archivos con el mismo hash tienen el mismo contenido con una probabilidad criptográficamente despreciable de colisión accidental. El hash no demuestra por sí solo la autenticidad del archivo: para eso hace falta compararlo con una fuente confiable.

## 17.4. Drag & Drop GTK4

```text
Ctrl+d
```

Invoca `yazi-drag.py`, que abre una pequeña ventana GTK4 para arrastrar elementos a aplicaciones gráficas.

Requiere:

- Python y bindings GTK4 correspondientes.
- Sesión gráfica funcional.
- Integración correcta con Wayland.
- Acceso a los archivos seleccionados.

## 17.5. Copiar como URI list

```text
Ctrl+y
```

Copia los elementos como `text/uri-list`, para pegarlos con `Ctrl+V` en otras aplicaciones.

Es diferente de copiar texto con una ruta. El formato URI permite que aplicaciones gráficas interpreten los elementos como archivos.

## 17.6. Comprimir

```text
Ctrl+e
```

La acción personalizada permite seleccionar formatos como:

- ZIP.
- TAR.GZ.
- TAR.XZ.
- TAR.ZST.
- TAR.BZ2.
- 7Z.

La implementación pertenece a `yazi-actions.sh`.

Antes de comprimir, revisar:

- Selección efectiva.
- Directorio de salida.
- Nombre del archivo.
- Formato elegido.
- Espacio libre.

## 17.7. Extraer

```text
E
```

Extrae el archivo comprimido en una carpeta propia.

No extraer archivos desconocidos directamente en directorios sensibles. Los archivos comprimidos pueden contener rutas inesperadas, enlaces o nombres diseñados para sobrescribir contenido.

## 17.8. Propiedades

```text
Alt+Enter
```

Muestra información como:

- MIME.
- Tamaño.
- Permisos.
- Propietario.
- Fecha.
- Metadatos multimedia, si están disponibles mediante `mediainfo` o `exiftool`.

## 17.9. Abrir terminal en la carpeta actual

```text
Alt+t
```

Abre una nueva terminal Kitty en el directorio actual.

Es útil para pasar de navegación a operaciones de shell sin tener que escribir manualmente la ruta.

## 17.10. Establecer fondo de pantalla

```text
Alt+w
```

Invoca la acción personalizada para establecer la imagen como fondo de pantalla.

Depende de la integración con Hyprland y del mecanismo de wallpaper configurado en la estación.

## 17.11. Papelera integrada

| Atajo | Acción |
|---|---|
| `g t` | Abrir papelera |
| `g T` | Vaciar papelera con confirmación |

La papelera permite revisar el origen de los elementos y restaurarlos cuando el backend lo soporta.

Vaciarla es una operación destructiva. Confirmar su contenido antes de proceder.

---

# 18. Integración con Hyprland, Kitty y el escritorio

## 18.1. Atajos globales

La configuración de Hyprland documenta:

| Atajo global | Acción |
|---|---|
| `Super+y` | Abrir Yazi en Kitty |
| `Super+e` | Abrir Nautilus |
| `Super+Shift+f` | Abrir Nautilus |

La ventana de Yazi se lanza con clase `yazi` y título `Yazi`, lo que permite aplicar reglas específicas de ventana.

## 18.2. Aplicación predeterminada de directorios

La estación registra `yazi.desktop` para los tipos MIME:

```text
inode/directory
x-directory/normal
```

y utiliza `%f` como argumento.

Esto permite que determinadas acciones del escritorio abran directorios con Yazi.

La asociación efectiva depende de la base MIME del usuario y de la sesión gráfica.

Comprobar asociaciones:

```bash
xdg-mime query default inode/directory
```

## 18.3. Nautilus como respaldo

Yazi es el gestor principal, pero Nautilus permanece disponible como alternativa gráfica.

Esto es útil cuando una aplicación requiere interacciones gráficas que no se integran bien con la TUI, por ejemplo ciertas operaciones de arrastrar y soltar o flujos específicos del escritorio.

## 18.4. Portal de archivos

La estación documenta una integración opcional con `xdg-desktop-portal-termfilechooser`.

Se activa mediante:

```bash
make yazi-portal
```

El objetivo es utilizar Yazi como selector de archivos en diálogos Abrir/Guardar compatibles con el portal.

No todas las aplicaciones usan el mismo portal ni todas las implementaciones se comportan igual. Hay que probar la integración con las aplicaciones que realmente se utilizan.

## 18.5. Sincronización de temas

`theme-switch.sh` sincroniza los flavors `init-hud` e `init-hud-light` con el tema activo del escritorio.

Si el tema de Yazi no cambia:

1. Verificar que el script se ejecutó.
2. Comprobar el flavor seleccionado.
3. Revisar permisos y enlaces.
4. Reiniciar Yazi.
5. Verificar que los directorios de flavors estén completos.

---

# 19. Integración con la terminal y scripts

## 19.1. Ejecutar comandos desde Yazi

Yazi estándar ofrece acciones de shell. En la configuración de referencia, las acciones personalizadas se concentran en `yazi-actions.sh`.

La documentación oficial contempla:

- `;`: ejecutar comando.
- `:`: ejecutar comando y bloquear hasta que termine.

La diferencia entre ejecución bloqueante y no bloqueante importa cuando se llama a un programa interactivo.

## 19.2. Shell en el directorio actual

La configuración personalizada utiliza `Alt+t` para abrir Kitty en el directorio actual.

Esto crea un flujo natural:

```mermaid
flowchart LR
    A[Yazi] --> B[Seleccionar carpeta o archivo]
    B --> C[Alt+t]
    C --> D[Kitty en el CWD actual]
    D --> E[Comandos de shell]
    E --> F[Volver a Yazi]
```

## 19.3. Scripts externos

La estación incluye:

```text
shell/yazi/yazi-actions.sh
shell/yazi/yazi-drag.py
```

El primero agrupa acciones como URI, compresión, extracción, propiedades, checksum, bookmarks, recientes, papelera y navegación.

El segundo implementa la ventana GTK4 de Drag & Drop.

Para modificar estas acciones:

1. Leer el script completo.
2. Identificar cómo recibe los argumentos.
3. Verificar cómo obtiene la selección.
4. Revisar el manejo de errores.
5. Probar con archivos temporales.
6. Comprobar espacios, caracteres especiales y rutas Unicode.
7. Evitar interpolar rutas directamente en comandos shell sin escapado adecuado.

## 19.4. Recomendaciones de scripting

- Usar `set -euo pipefail` cuando corresponda.
- Citar variables: `"$variable"`.
- Validar argumentos.
- Comprobar dependencias con `command -v`.
- Evitar `eval`.
- No asumir que una selección contiene un solo archivo.
- Manejar rutas con espacios y saltos de línea.
- No ejecutar scripts con privilegios elevados sin necesidad.
- Informar errores de forma visible.

---

# 20. Administración de la configuración versionada

## 20.1. Fuente de verdad

En esta estación, la fuente de verdad no es `~/.config/yazi/`, sino el repositorio:

```text
~/.dotfiles/shell/yazi/
```

El directorio de configuración del usuario es el destino de los enlaces.

Esto permite reconstruir la estación y mantener la configuración bajo Git.

## 20.2. Archivos clave

| Archivo | Responsabilidad |
|---|---|
| `shell/yazi/yazi.toml` | General, openers, MIME, fetchers y previewers |
| `shell/yazi/keymap.toml` | Atajos personalizados |
| `shell/yazi/init.lua` | Doble click y carga defensiva |
| `shell/yazi/package.toml` | Plugins con `rev` / `hash` |
| `shell/yazi/yazi-actions.sh` | Acciones externas |
| `shell/yazi/yazi-drag.py` | Drag & Drop GTK4 |
| `shell/yazi/yazi.desktop` | Entrada de escritorio y MIME |
| `shell/yazi/flavors/init-hud*.yazi/` | Paletas visuales |
| `scripts/lib/yazi.sh` | Enlaces y sincronización de plugins |

## 20.3. Comandos de mantenimiento de la estación

```bash
devctl yazi
```

Diagnóstico específico de Yazi: versión, plugins, previews, opcionales, MIME, portal y flavors.

```bash
devctl doctor
```

Diagnóstico integral de la workstation, incluyendo plugins, previews y MIME de carpetas.

```bash
devctl refresh
```

Reenlaza configuraciones de Yazi/Hyprland y sincroniza plugins.

```bash
ya pkg install
```

Restaura los plugins según las revisiones fijadas en `package.toml`.

## 20.4. Flujo recomendado para cambiar configuración

```mermaid
flowchart TD
    A[Modificar archivo en dotfiles] --> B[Revisar diff de Git]
    B --> C[Validar TOML o Lua]
    C --> D[devctl refresh]
    D --> E[Reiniciar Yazi]
    E --> F[Probar atajos y operaciones]
    F --> G{¿Funciona?}
    G -- Sí --> H[Commit]
    G -- No --> I[Revertir o corregir]
    I --> B
```

No editar el enlace de `~/.config/yazi/` sin comprobar primero a qué archivo apunta. De lo contrario, se puede terminar modificando un destino distinto de la fuente versionada.

Comprobar:

```bash
readlink -f ~/.config/yazi
ls -la ~/.config/yazi
```

---

# 21. Diagnóstico y resolución de problemas

## 21.1. Yazi no inicia

Comprobar:

```bash
yazi --version
ya --version
command -v yazi
command -v ya
```

Luego:

- Revisar si existe `~/.config/yazi/`.
- Comprobar enlaces simbólicos.
- Revisar errores de sintaxis en TOML.
- Probar con configuración alternativa:

```bash
YAZI_CONFIG_HOME="$HOME/.config/yazi-clean" yazi
```

Si la configuración limpia funciona, el problema probablemente está en los archivos personalizados o sus dependencias.

## 21.2. No aparecen previews

Comprobar primero el tipo de archivo y el binario requerido.

```bash
file --mime-type archivo
command -v pdftoppm
command -v ffmpeg
command -v magick
command -v 7z
```

Después revisar:

- Regla de previewer.
- Plugin `piper`.
- Formato MIME.
- Soporte del terminal.
- Caché.
- Permisos de lectura.

## 21.3. No se ven imágenes en Kitty

Comprobar:

```bash
kitty --version
```

Verificar que Yazi se está ejecutando dentro de Kitty y que no hay una capa intermedia que impida el protocolo de imágenes.

Si se utiliza tmux u otro multiplexor, revisar la compatibilidad y configuración correspondiente.

## 21.4. Falla un plugin

Comprobar:

```bash
ya pkg --help
ya pkg install
```

Luego revisar:

- Que el plugin esté en `package.toml`.
- Que su directorio exista.
- Que la revisión fijada esté disponible.
- Que la versión sea compatible.
- Que el atajo invoque el nombre correcto.
- Que `init.lua` no esté omitiendo el error por un `pcall`.

## 21.5. Falla `F4` Abrir con…

Comprobar los binarios:

```bash
command -v zed
command -v nvim
command -v code
command -v nano
command -v kitty
command -v xdg-open
command -v zathura
command -v imv
```

Después revisar las secciones `[opener]` y `[open]` de `yazi.toml`.

## 21.6. No funciona el portapapeles

Comprobar la sesión:

```bash
printf '%s\n' "$WAYLAND_DISPLAY"
printf '%s\n' "$XDG_SESSION_TYPE"
```

Comprobar herramientas disponibles:

```bash
command -v wl-copy
command -v wl-paste
```

El mecanismo concreto depende de la integración de clipboard configurada por Yazi y de las herramientas disponibles.

## 21.7. No funciona Drag & Drop

Comprobar:

- Que `yazi-drag.py` exista y sea ejecutable.
- Que Python pueda importar los módulos GTK4 requeridos.
- Que la sesión Wayland esté activa.
- Que la ventana GTK4 pueda abrirse.
- Que la selección se transmita correctamente.

No asumir que todos los destinos aceptan Drag & Drop desde una ventana auxiliar.

## 21.8. Los atajos no coinciden con el manual

1. Pulsar `F1` o `~`.
2. Verificar que la configuración personalizada esté enlazada.
3. Revisar `keymap.toml`.
4. Comprobar conflictos y prioridad `prepend` / `append`.
5. Revisar la capa en la que se espera el atajo.
6. Reiniciar Yazi.

## 21.9. Problemas de rendimiento

Si Yazi consume demasiados recursos:

- Reducir el número de previews pesados.
- Revisar `preloaders`.
- Evitar previews de directorios enormes si no son necesarios.
- Ajustar dimensiones y calidad de imágenes.
- Limpiar caché solo cuando corresponda.
- Revisar procesos externos.
- Comprobar tareas en `w`.

---

# 22. Seguridad, integridad y buenas prácticas

## 22.1. Eliminar permanentemente

`Shift+Delete` y `D` son acciones destructivas en esta configuración y en Yazi estándar respectivamente.

No utilizarlas como atajo habitual si la papelera satisface la necesidad.

## 22.2. Archivos comprimidos no confiables

Antes de extraer:

- Verificar origen.
- Revisar el contenido cuando sea posible.
- Extraer en un directorio aislado.
- No ejecutar binarios extraídos automáticamente.
- Tener cuidado con enlaces simbólicos y rutas relativas.

## 22.3. Scripts de terceros

Los plugins Lua y scripts externos ejecutan código con los permisos del usuario.

Antes de instalarlos:

- Revisar el repositorio.
- Leer el código.
- Verificar licencia.
- Fijar versiones o hashes.
- Evitar ejecutar scripts remotos sin inspección.

## 22.4. Permisos

No ejecutar Yazi como root para evitar errores de permisos. Resolver cada necesidad de privilegios de forma puntual.

## 22.5. Integridad de archivos

Para comprobar un archivo:

```bash
sha256sum archivo
```

Comparar el resultado con una referencia confiable.

Un checksum calculado localmente no valida autenticidad si no existe un hash de referencia confiable.

## 22.6. Backups

Yazi facilita operaciones de archivos, pero no es un sistema de backup. Antes de operaciones masivas:

- Confirmar origen y destino.
- Revisar la selección.
- Comprobar espacio libre.
- Tener una copia de seguridad.
- Verificar el resultado.

---

# 23. Flujos de trabajo completos

## 23.1. Revisar un repositorio Git

1. Abrir Yazi con `Super+y`.
2. Navegar al repositorio o saltar con `z` / `Ctrl+g`.
3. Revisar los indicadores Git en las filas.
4. Pulsar `g s` para listar modificados y untracked.
5. Seleccionar un archivo con `Space`.
6. Posicionarse sobre otro y pulsar `Alt+d` para comparar.
7. Pulsar `g l` para abrir lazygit.

## 23.2. Compartir archivos con una aplicación gráfica

1. Seleccionar los archivos.
2. Pulsar `Ctrl+y` para copiar como `text/uri-list`.
3. Cambiar a la aplicación gráfica.
4. Pegar con `Ctrl+v`.

Alternativamente:

1. Seleccionar elementos.
2. Pulsar `Ctrl+d`.
3. Arrastrar desde la ventana GTK4 hacia el destino.

## 23.3. Comprimir varios archivos

1. Marcar los elementos con `Space`.
2. Pulsar `Ctrl+e`.
3. Elegir formato.
4. Especificar nombre y destino.
5. Esperar la operación.
6. Revisar el archivo generado.

## 23.4. Recuperar un archivo de la papelera

1. Pulsar `g t`.
2. Localizar el elemento.
3. Revisar la ruta original.
4. Utilizar la acción de restauración.
5. Verificar el destino.

Para vaciarla:

```text
g T
```

Confirmar cuidadosamente la operación.

## 23.5. Navegar entre directorios frecuentes

1. Ir a la carpeta.
2. Pulsar `g B` para guardarla.
3. En otra ubicación, pulsar `g b`.
4. Seleccionar el marcador.

Para ubicaciones visitadas con frecuencia pero no marcadas manualmente, utilizar `Z` o `Ctrl+g` mediante zoxide.

## 23.6. Buscar dentro de documentación

1. Ubicarse en el directorio que contiene los documentos.
2. Pulsar `Ctrl+f`.
3. Introducir términos de búsqueda.
4. Revisar los resultados.
5. Abrir el documento con `F3` o el opener correspondiente.

La búsqueda depende de `rga` y de las herramientas auxiliares para extraer texto de formatos específicos.

## 23.7. Administrar un USB o una ISO

1. Abrir Yazi.
2. Pulsar `g m` para ir a unidades montadas.
3. Utilizar `M` para abrir el plugin de montaje.
4. Seleccionar el dispositivo o imagen.
5. Montar.
6. Navegar y copiar los archivos.
7. Desmontar antes de retirar el dispositivo.

No retirar físicamente una unidad mientras haya escrituras pendientes.

---

# 24. Plan de aprendizaje: de cero a experto

## Nivel 1 — Usuario inicial

Objetivo: navegar y realizar operaciones simples.

Dominar:

- `h`, `j`, `k`, `l`.
- `Enter`, `q`, `F1`.
- `Space`.
- Copiar, cortar y pegar.
- Crear y renombrar.
- Papelera.
- Mostrar archivos ocultos.

Práctica: organizar una carpeta de documentos de prueba.

## Nivel 2 — Usuario habitual

Objetivo: encontrar archivos y trabajar con múltiples ubicaciones.

Dominar:

- Búsqueda por nombre.
- Filtros.
- Búsqueda por contenido.
- Pestañas.
- Historial.
- Marcadores.
- Recientes.
- Linemode y ordenamiento.

Práctica: gestionar un árbol de proyectos con varias carpetas y documentos.

## Nivel 3 — Usuario avanzado

Objetivo: aprovechar previews e integración con el escritorio.

Dominar:

- Openers.
- Reglas MIME.
- Previews.
- Herramientas externas.
- Portapapeles.
- Drag & Drop.
- Compresión y extracción.
- Propiedades y checksums.
- Montaje de dispositivos.

Práctica: preparar un conjunto de archivos, verificar hashes, comprimirlo y compartirlo con una aplicación gráfica.

## Nivel 4 — Usuario técnico

Objetivo: mantener y adaptar la configuración.

Dominar:

- `yazi.toml`.
- `keymap.toml`.
- `theme.toml`.
- TOML.
- Reglas `prepend` y `append`.
- Plugins.
- `package.toml`.
- `init.lua`.
- Diagnóstico de dependencias.

Práctica: crear un atajo personalizado y una regla MIME en una configuración alternativa.

## Nivel 5 — Experto / integrador

Objetivo: extender Yazi y mantenerlo como parte de una workstation reproducible.

Dominar:

- API de plugins Lua.
- Contexto síncrono y asíncrono.
- Previewers y preloaders.
- Scripts externos robustos.
- Integración con Wayland.
- Portales de escritorio.
- Git y dotfiles.
- Versionado de dependencias.
- Diagnóstico y observabilidad.

Práctica:

1. Crear un plugin funcional propio.
2. Integrarlo mediante un keymap.
3. Añadir pruebas con archivos temporales.
4. Fijar su versión.
5. Documentarlo.
6. Incorporarlo al repositorio de dotfiles.
7. Validar el aprovisionamiento desde una instalación limpia.

---

# 25. Referencia rápida de atajos

## 25.1. Atajos personalizados de esta estación

### Estilo gestor gráfico

| Atajo | Acción |
|---|---|
| `F2` | Renombrar |
| `F3` | Abrir / previsualizar |
| `F4` | Abrir con… |
| `F5` | Copiar |
| `F6` | Cortar |
| `F7` | Nueva carpeta |
| `F8` | Mover a papelera |
| `Delete` | Mover a papelera |
| `Shift+Delete` | Eliminar permanentemente |
| `Backspace` | Subir al padre |
| `p` | Pegado inteligente |
| `Ctrl+t` | Nueva pestaña |
| `Ctrl+w` | Cerrar pestaña |
| `Ctrl+n` | Nuevo archivo |
| `Ctrl+h` | Mostrar / ocultar ocultos |
| `Ctrl+l` | Ir a ruta |
| `Alt+Left` | Atrás |
| `Alt+Right` | Adelante |
| `Alt+Up` | Directorio padre |
| `l` | Entrar / abrir |

### Búsqueda y filtros

| Atajo | Acción |
|---|---|
| `z` / `Ctrl+p` | Buscar con fzf |
| `Z` / `Ctrl+g` | Saltar con zoxide |
| `Ctrl+f` | Buscar contenido con rga |
| `F` | Filtro inteligente |

### Preview

| Atajo | Acción |
|---|---|
| `T` | Mostrar / ocultar preview |
| `+` | Ampliar imagen |
| `-` | Reducir imagen |

### Git y desarrollo

| Atajo | Acción |
|---|---|
| `g s` | Archivos modificados / untracked |
| `Alt+d` | Diff entre seleccionado y hovered |
| `g l` | Abrir lazygit |

### Acciones avanzadas

| Atajo | Acción |
|---|---|
| `M` | Montar / desmontar |
| `c m` | Cambiar permisos |
| `c h` | SHA-256 |
| `Ctrl+d` | Drag & Drop GTK4 |
| `Ctrl+y` | Copiar URI list |
| `Ctrl+e` | Comprimir |
| `E` | Extraer |
| `Alt+Enter` | Propiedades |
| `Alt+t` | Kitty en directorio actual |
| `Alt+w` | Establecer fondo |

### Navegación rápida y papelera

| Atajo | Acción |
|---|---|
| `g t` | Abrir papelera |
| `g T` | Vaciar papelera |
| `g b` | Ir a marcador |
| `g B` | Guardar marcador |
| `g r` | Recientes |
| `g m` | Unidades montadas |
| `g v` | Recursos de red / MTP |
| `g D` | Descargas |

## 25.2. Atajos nativos conservados

| Atajo | Acción |
|---|---|
| `h` / `j` / `k` / flechas | Navegar |
| `g g` / `G` | Primero / último |
| `Space` / `v` / `V` | Selección |
| `o` / `O` / `Enter` | Abrir / abrir interactivo |
| `s` / `S` | Buscar por nombre / contenido |
| `f` | Filtrar |
| `d` / `D` | Papelera / borrar permanente |
| `r` / `a` | Renombrar / crear |
| `y` / `x` / `P` | Copiar / cortar / pegar |
| `c c` / `c d` / `c f` / `c n` | Copiar rutas y nombres |
| `m s` / `m m` / `m n` | Linemode |
| `, a` / `, s` / `, m` / `, e` | Ordenar |
| `1`–`9` / `[` / `]` | Pestañas |
| `w` | Tareas |
| `.` | Archivos ocultos |
| `~` / `F1` | Ayuda |
| `q` / `Q` | Salir |

> La lista personalizada describe la configuración documentada de la estación. La ayuda integrada de la instancia en ejecución es la autoridad final si un atajo cambió o no se cargó.

---

# 26. Glosario

| Término | Definición |
|---|---|
| TUI | Interfaz de usuario basada en texto |
| CWD | Directorio de trabajo actual |
| Cursor | Elemento que tiene el foco |
| Hovered | Elemento bajo el cursor |
| Selection | Conjunto de elementos seleccionados |
| Yank | Registro de elementos copiados o cortados |
| Opener | Comando o aplicación que abre un elemento |
| Previewer | Componente que genera una vista previa |
| Preloader | Componente que prepara contenido anticipadamente |
| Fetcher | Componente que obtiene metadatos |
| Plugin | Extensión de Yazi |
| Flavor | Tema predefinido |
| Theme | Personalización visual del usuario |
| Keymap | Asociación entre teclas y acciones |
| MIME | Identificador del tipo de contenido |
| TOML | Formato de configuración |
| Lua | Lenguaje utilizado para plugins y personalización |
| Wayland | Protocolo de comunicación del servidor gráfico |
| Hyprland | Compositor Wayland |
| Kitty | Emulador de terminal |
| GVFS | Sistema virtual de archivos de GNOME |
| URI list | Formato de intercambio de referencias a archivos |
| Dotfiles | Archivos de configuración personal versionados |
| Symlink | Enlace simbólico |
| SHA-256 | Función hash criptográfica |

---

# 27. Documentación y referencias

## Documentación oficial utilizada

1. **Yazi — Quick Start**  
   https://yazi-rs.github.io/docs/quick-start/  
   Inicio, wrapper de shell, navegación, selección, operaciones, pestañas y ayuda.

2. **Yazi — Configuration Overview**  
   https://yazi-rs.github.io/docs/configuration/overview/  
   Archivos de configuración, sobrescritura de defaults y mezcla de keymaps.

3. **Yazi — `yazi.toml`**  
   https://yazi-rs.github.io/docs/configuration/yazi/  
   Opciones generales, openers, reglas, tareas, previewers y preloaders.

4. **Yazi — `keymap.toml`**  
   https://yazi-rs.github.io/docs/configuration/keymap/  
   Capas, acciones, prioridades y sintaxis de atajos.

5. **Yazi — `theme.toml`**  
   https://yazi-rs.github.io/docs/configuration/theme/  
   Colores, estilos y personalización visual.

6. **Yazi — Image Preview**  
   https://yazi-rs.github.io/docs/image-preview/  
   Protocolos de imagen y compatibilidad con terminales.

7. **Yazi — Plugins**  
   https://yazi-rs.github.io/docs/plugins/overview/  
   Estructura, tipos, ejecución y API de plugins.

8. **Yazi — Flavors**  
   https://yazi-rs.github.io/docs/flavors/overview/  
   Temas predefinidos y combinación con `theme.toml`.

9. **Yazi — CLI**  
   https://yazi-rs.github.io/docs/cli/  
   Herramienta `ya` y administración de paquetes.

10. **Yazi — DDS**  
    https://yazi-rs.github.io/docs/dds/  
    Comunicación y sincronización entre instancias.

11. **Yazi — Tips**  
    https://yazi-rs.github.io/docs/tips/  
    Consejos y patrones de configuración.

## Configuración local de referencia

El inventario de personalizaciones de la estación se documenta en `MANUAL-Yazi.md` y apunta a estos archivos del repositorio:

- `shell/yazi/yazi.toml`
- `shell/yazi/keymap.toml`
- `shell/yazi/init.lua`
- `shell/yazi/package.toml`
- `shell/yazi/yazi-actions.sh`
- `shell/yazi/yazi-drag.py`
- `shell/yazi/yazi.desktop`
- `shell/yazi/flavors/`
- `scripts/lib/yazi.sh`

---

# Conclusión

Yazi puede comenzar siendo un navegador de archivos de terminal y convertirse en una pieza central del flujo de trabajo de una workstation Linux.

Para aprovecharlo correctamente, conviene avanzar por capas:

1. Aprender navegación y operaciones básicas.
2. Dominar selección, búsqueda, pestañas y tareas.
3. Incorporar previews y openers.
4. Entender TOML, keymaps y flavors.
5. Utilizar plugins y herramientas externas.
6. Integrarlo con el escritorio y Git.
7. Mantenerlo versionado y reproducible.
8. Extenderlo mediante Lua y scripts propios.

La configuración de esta estación ya cubre buena parte de ese recorrido: combina Yazi, Kitty, Hyprland, Git, previews, papelera, portapapeles, acciones externas y aprovisionamiento idempotente.

**Criterio operativo:** mantener separadas las funciones nativas, las extensiones y los scripts propios. Esa separación facilita diagnosticar fallas, actualizar Yazi y reconstruir la workstation sin convertir el gestor de archivos en una colección opaca de atajos.
