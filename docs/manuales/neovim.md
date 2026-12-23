# Neovim: de cero a experto
## Manual práctico, progresivo y orientado a una workstation Linux

**Fuentes principales:** documentación oficial de Neovim (`:help`, publicada en https://neovim.io/doc/user/) y Guía Neovim en español (https://www.guia-neovim.es/).

**Enfoque:** aprender primero el editor nativo y su modelo modal; después configurar Lua, integrar LSP, depuración, búsqueda, Git y plugins; finalmente mantener una configuración reproducible, modular y portable.

> **Nota sobre versiones:** Neovim evoluciona con rapidez. Los nombres de opciones, APIs, gestores de plugins y recetas de terceros pueden cambiar. La documentación local de la versión instalada (`:help`) es la autoridad para esa instalación. Este manual prioriza APIs nativas actuales y señala los puntos en los que una receta externa debe verificarse.

---

# Índice

1. Qué es Neovim y cómo aprenderlo
2. Instalación y verificación en Linux
3. Primer inicio: `:Tutor` y `:help`
4. El modelo modal
5. Navegación y movimiento
6. Edición: operadores, objetos de texto y repetición
7. Modos Visual, Insert y Replace
8. Archivos, buffers, ventanas y pestañas
9. Búsqueda, sustitución y expresiones regulares
10. Registros, marcas, macros y portapapeles
11. Comandos Ex y línea de comandos
12. Opciones, variables y configuración
13. Lua para configurar Neovim
14. Estructura modular de `init.lua`
15. Autocomandos y funciones propias
16. Mapeos de teclado bien diseñados
17. Diagnóstico y resolución de problemas
18. Plugins: arquitectura y gestión
19. Treesitter y resaltado sintáctico
20. LSP: inteligencia de código
21. Completion, snippets y firma
22. Formateo, linting y herramientas externas
23. Git, búsqueda fuzzy y navegación del proyecto
24. Terminal, jobs y workflow
25. Depuración con DAP
26. Personalización visual y ergonomía
27. Rendimiento, lazy-loading y mantenimiento
28. Seguridad y confiabilidad
29. Configuración de referencia: base mínima en Lua
30. Recetas prácticas
31. Plan de aprendizaje de 30 días
32. Glosario
33. Referencias oficiales y recursos

---

# 1. Qué es Neovim y cómo aprenderlo

Neovim es un editor de texto modal derivado de Vim. Conserva el modelo de edición de Vim, incorpora una API moderna, soporte integrado para Lua, un cliente LSP y una arquitectura extensible mediante plugins y RPC.

No es necesario instalar una distribución ni decenas de plugins para empezar. El núcleo ya ofrece edición modal, buffers, ventanas, terminal, scripting, autocomandos, diagnósticos, cliente LSP y un sistema de ayuda.

## 1.1 La idea central: describir una operación

En un editor convencional solemos seleccionar texto y luego elegir una acción. En Vim/Neovim, muchas operaciones se expresan combinando:

- **Operador:** qué hacer (`d` borrar, `c` cambiar, `y` copiar).
- **Movimiento o texto objeto:** sobre qué actuar (`w`, `}`, `iw`, `ap`).
- **Repetición:** cuántas veces (`3`, `5`, etc.).

Ejemplos:

```text
dw      borrar hasta el inicio de la próxima palabra
ciw     cambiar la palabra bajo el cursor
yap     copiar el párrafo actual
d3j     borrar la línea actual y las tres siguientes
```

El modelo parece extraño al principio, pero permite construir operaciones consistentes y repetibles.

## 1.2 Ruta recomendada

1. Aprender Normal, Insert y Visual.
2. Dominar movimientos y operadores.
3. Trabajar con buffers y ventanas.
4. Aprender búsqueda, registros y macros.
5. Crear una configuración pequeña en Lua.
6. Añadir LSP y herramientas de proyecto.
7. Incorporar plugins solo cuando exista una necesidad concreta.

**Regla práctica:** no intentes memorizar todo. Aprendé un grupo de comandos, usalo durante varios días y recién después agregá el siguiente.

---

# 2. Instalación y verificación en Linux

En Debian Stable conviene empezar por el paquete de la distribución. Si necesitás una versión más nueva por una funcionalidad específica, evaluá backports o una distribución oficial alternativa, manteniendo claro de dónde proviene el binario.

```bash
sudo apt update
sudo apt install neovim
```

Herramientas útiles para una instalación orientada a desarrollo:

```bash
sudo apt install git curl ripgrep fd-find unzip build-essential
```

En Debian, el ejecutable de `fd` suele llamarse `fdfind`. Podés crear un alias si una herramienta espera el nombre `fd`:

```bash
mkdir -p ~/.local/bin
ln -sfn "$(command -v fdfind)" ~/.local/bin/fd
```

Comprobá que `~/.local/bin` esté en `PATH`.

```bash
nvim --version
nvim --clean
```

- `nvim --version`: versión, compilación y características.
- `nvim --clean`: inicia sin configuración del usuario ni plugins de usuario.
- `nvim -u NONE`: inicia sin cargar el archivo de configuración habitual.
- `nvim archivo.txt`: abre un archivo.
- `nvim .`: abre el directorio actual como contexto de trabajo.

## 2.1 Directorios estándar

En Linux, la configuración normalmente vive en:

```text
~/.config/nvim/
```

Neovim utiliza directorios XDG. Consultá sus rutas reales desde el editor:

```vim
:echo stdpath('config')
:echo stdpath('data')
:echo stdpath('state')
:echo stdpath('cache')
```

No hardcodees rutas si podés consultar `stdpath()`.

---

# 3. Primer inicio: `:Tutor` y `:help`

La mejor primera sesión es:

```vim
:Tutor
```

El tutorial interactivo presenta los conceptos esenciales con ejercicios. Completalo en lugar de limitarte a leer una lista de atajos.

La ayuda integrada es una parte central del editor:

```vim
:help
:help motion
:help operator
:help options
:help lua-guide
:help vim.lsp
```

Búsqueda de temas:

```vim
:helpgrep clipboard
:copen
```

Dentro de la ayuda:
- `Ctrl-]`: seguir un enlace.
- `Ctrl-o`: volver al tema anterior.
- `q`: cerrar la ventana de ayuda.

Consultar el valor efectivo de una opción:

```vim
:set number?
:verbose set number?
```

` :verbose` puede indicar dónde se modificó por última vez una opción o mapeo, algo muy útil cuando una configuración grande se comporta de forma inesperada.

---

# 4. El modelo modal

Neovim tiene varios modos. Los más importantes al comenzar son:

| Modo | Cómo entrar | Para qué sirve |
|---|---|---|
| Normal | `Esc` desde otros modos | Navegar y ejecutar operaciones |
| Insert | `i`, `a`, `o`, etc. | Insertar texto |
| Visual | `v`, `V`, `Ctrl-v` | Seleccionar texto |
| Command-line | `:` `/` `?` | Ejecutar comandos o búsquedas |
| Replace | `R` | Sobrescribir texto |
| Terminal-Job | abrir `:terminal` | Interactuar con un proceso |

La mayoría del tiempo conviene permanecer en Normal. Insert es un modo de edición puntual: entrás, escribís y volvés a Normal con `Esc`.

## 4.1 Entradas frecuentes a Insert

| Tecla | Acción |
|---|---|
| `i` | Insertar antes del cursor |
| `I` | Insertar al comienzo de la línea |
| `a` | Insertar después del cursor |
| `A` | Insertar al final de la línea |
| `o` | Abrir una línea debajo |
| `O` | Abrir una línea arriba |
| `s` | Sustituir carácter y entrar en Insert |
| `S` | Sustituir la línea |

## 4.2 Salir de Insert

- `Esc`: volver a Normal.
- `Ctrl-[`: equivalente habitual a `Esc`.
- `Ctrl-c`: interrumpe ciertas operaciones; no es idéntico a `Esc` en todos los contextos.

---

# 5. Navegación y movimiento

## 5.1 Movimientos básicos

| Tecla | Movimiento |
|---|---|
| `h` | izquierda |
| `j` | abajo |
| `k` | arriba |
| `l` | derecha |
| `w` | inicio de la siguiente palabra |
| `W` | siguiente palabra delimitada por espacios |
| `b` | inicio de palabra anterior |
| `e` | final de palabra |
| `ge` | final de palabra anterior |
| `0` | primer carácter de línea |
| `^` | primer carácter no blanco |
| `$` | final de línea |
| `gg` | primera línea |
| `G` | última línea |
| `{n}G` o `:{n}` | ir a línea n |
| `%` | pareja de delimitadores |
| `Ctrl-d` | media pantalla abajo |
| `Ctrl-u` | media pantalla arriba |
| `Ctrl-f` | pantalla completa abajo |
| `Ctrl-b` | pantalla completa arriba |

Los movimientos `w`, `b` y `e` trabajan con palabras según la definición de Vim. Las variantes en mayúscula (`W`, `B`, `E`) consideran secuencias separadas por espacios.

## 5.2 Navegación por estructura

| Tecla | Acción |
|---|---|
| `}` / `{` | siguiente / anterior párrafo |
| `)` / `(` | siguiente / anterior oración |
| `[[` / `]]` | secciones anteriores / siguientes, según el tipo de archivo |
| `gd` | ir a definición local, si está disponible |
| `gD` | ir a declaración, si está disponible |
| `*` | buscar palabra bajo cursor hacia adelante |
| `#` | buscar palabra bajo cursor hacia atrás |

## 5.3 Saltos y marcas

- `''`: volver a la posición anterior dentro de la línea.
- ````: volver a la posición exacta anterior.
- `Ctrl-o`: salto anterior en la lista de jumplist.
- `Ctrl-i`: salto siguiente.
- `ma`: crear marca local `a`.
- `` `a ``: saltar a la posición exacta de la marca.
- `'a`: saltar a la línea de la marca.

## 5.4 Conteos

Muchos movimientos aceptan un prefijo numérico:

```text
5j      bajar cinco líneas
3w      avanzar tres palabras
10G     ir a la línea diez
2dd     borrar dos líneas
```

---

# 6. Edición: operadores, objetos de texto y repetición

## 6.1 Operadores principales

| Operador | Acción |
|---|---|
| `d` | borrar (delete) |
| `c` | cambiar (change): borrar y entrar en Insert |
| `y` | copiar (yank) |
| `>` | indentar |
| `<` | desindentar |
| `=` | indentar automáticamente |
| `g~` | invertir mayúsculas/minúsculas |
| `gu` | convertir a minúsculas |
| `gU` | convertir a mayúsculas |

Un operador espera un movimiento o un objeto de texto.

```text
dw      borrar una palabra
d$      borrar hasta el final de línea
dd      borrar la línea
cc      cambiar toda la línea
yy      copiar la línea
>>      indentar la línea
gUiw    convertir la palabra a mayúsculas
```

## 6.2 Objetos de texto

Los objetos de texto permiten operar sobre unidades semánticas:

- `iw`: palabra interna.
- `aw`: palabra incluyendo espacios.
- `i"` / `a"`: contenido / cadena con comillas.
- `i'` / `a'`: contenido / cadena con comillas simples.
- `i)` / `a)`: contenido / paréntesis.
- `i]` / `a]`: contenido / corchetes.
- `i}` / `a}`: contenido / llaves.
- `it` / `at`: contenido / etiqueta XML/HTML, cuando corresponde.
- `ip` / `ap`: párrafo interno / párrafo con separación.

Ejemplos:

```text
ci"     cambiar el contenido de una cadena
di(     borrar el contenido entre paréntesis
ya}     copiar el párrafo incluyendo separación según el objeto
vit     seleccionar el contenido de una etiqueta
```

## 6.3 Repetición

| Tecla | Acción |
|---|---|
| `.` | repetir el último cambio |
| `u` | deshacer |
| `Ctrl-r` | rehacer |
| `U` | deshacer cambios de la línea (comportamiento histórico; preferí `u`) |
| `q{registro}` | comenzar macro |
| `q` | detener macro |
| `@{registro}` | ejecutar macro |
| `@@` | repetir última macro |

La repetición con `.` es una de las capacidades más productivas del editor. Si una transformación puede expresarse como un cambio, hacela una vez correctamente y repetila.

---

# 7. Modos Visual, Insert y Replace

## 7.1 Selección visual

| Tecla | Selección |
|---|---|
| `v` | por caracteres |
| `V` | por líneas |
| `Ctrl-v` | bloque rectangular |
| `gv` | recuperar la selección anterior |
| `o` | mover el cursor al otro extremo de la selección |

Después de seleccionar podés aplicar operadores:

```text
v...d      borrar selección
V...>      indentar líneas seleccionadas
Ctrl-v...I insertar al comienzo de varias líneas
```

Para insertar el mismo prefijo en varias líneas:
1. `Ctrl-v`
2. seleccionar verticalmente
3. `I`
4. escribir el prefijo
5. `Esc`

## 7.2 Reemplazo

- `rX`: reemplazar un carácter por `X`.
- `R`: entrar en modo Replace.
- `cw`: cambiar desde el cursor hasta el final de palabra.
- `ciw`: cambiar la palabra completa.

---

# 8. Archivos, buffers, ventanas y pestañas

Es importante distinguir estos conceptos:

- **Buffer:** representación en memoria de un archivo o contenido.
- **Ventana:** vista de un buffer.
- **Tabpage:** conjunto de ventanas; no equivale necesariamente a una pestaña de archivo de otros editores.

Un mismo buffer puede mostrarse en varias ventanas.

## 8.1 Abrir y guardar

```vim
:e archivo.txt
:edit archivo.txt
:w
:write
:w otro-nombre.txt
:saveas nuevo.txt
:q
:q!
:wq
:x
:wall
```

## 8.2 Buffers

```vim
:ls
:buffers
:bnext
:bprevious
:bfirst
:blast
:bdelete
:buffer 3
```

Atajos normales:
- `Ctrl-^`: alternar entre el buffer actual y el anterior.
- `:bdelete`: cerrar el buffer, no necesariamente la ventana.

## 8.3 Ventanas

```vim
:split archivo.txt
:vsplit archivo.txt
:new
:vnew
:close
:only
```

Navegación:
- `Ctrl-w h/j/k/l`: moverse entre ventanas.
- `Ctrl-w w`: siguiente ventana.
- `Ctrl-w c`: cerrar ventana.
- `Ctrl-w o`: dejar solo la ventana actual.
- `Ctrl-w =`: igualar tamaños.
- `Ctrl-w _`: maximizar altura.
- `Ctrl-w |`: maximizar ancho.

## 8.4 Pestañas

```vim
:tabnew
:tabnext
:tabprevious
:tabclose
:tabonly
:tabmove
```

Usalas para agrupar espacios de trabajo, no como sustituto automático de un gestor de buffers.

---

# 9. Búsqueda, sustitución y expresiones regulares

## 9.1 Búsqueda interactiva

- `/texto`: buscar hacia adelante.
- `?texto`: buscar hacia atrás.
- `n`: siguiente coincidencia.
- `N`: coincidencia anterior.
- `*`: buscar palabra bajo cursor hacia adelante.
- `#`: buscar palabra bajo cursor hacia atrás.

Opciones relacionadas:

```vim
:set ignorecase
:set smartcase
:set hlsearch
:set incsearch
:nohlsearch
```

`smartcase` permite búsquedas insensibles a mayúsculas salvo que se escriba alguna mayúscula.

## 9.2 Sustitución

Forma general:

```vim
:[rango]s/patrón/reemplazo/[flags]
```

Ejemplos:

```vim
:s/foo/bar/           " primera coincidencia de la línea
:s/foo/bar/g          " todas las coincidencias de la línea
:%s/foo/bar/g         " todo el buffer
:%s/foo/bar/gc        " confirmar cada reemplazo
:10,20s/foo/bar/g     " líneas 10 a 20
:'<,'>s/foo/bar/g     " selección visual
```

Flags frecuentes:
- `g`: todas las coincidencias de cada línea.
- `c`: pedir confirmación.
- `i`: ignorar mayúsculas.
- `I`: respetar mayúsculas.

Neovim usa expresiones regulares de Vim, que tienen particularidades respecto de PCRE. Consultá `:help pattern`.

## 9.3 Búsqueda literal y escapado

Para buscar caracteres especiales, escapalos según la sintaxis de patrones de Vim. No asumas que una regex de Python, JavaScript o ripgrep se comportará igual.

---

# 10. Registros, marcas, macros y portapapeles

## 10.1 Registros

Los registros almacenan texto borrado o copiado. Se accede a ellos con `"`.

```text
"ayy      copiar línea al registro a
"ap       pegar registro a después del cursor
"bdd      borrar línea al registro b
"+y       copiar al portapapeles del sistema
"+p       pegar desde el portapapeles del sistema
```

Registros útiles:
- `"`: registro sin nombre.
- `0`: último yank.
- `1` a `9`: historial de borrados.
- `a` a `z`: registros con nombre.
- `+`: portapapeles del sistema, si está disponible.
- `*`: selección primaria en entornos que la implementan.

Consultar:

```vim
:registers
:reg
```

## 10.2 Portapapeles del sistema

Verificá soporte:

```vim
:checkhealth
:echo has('clipboard')
```

En Linux, el acceso al clipboard puede depender de Wayland/X11 y de utilidades externas. Instalá el proveedor correspondiente solo si la compilación o el entorno lo requieren. No fuerces `clipboard=unnamedplus` sin verificar que el portapapeles funciona: puede degradar la experiencia en sesiones remotas o headless.

## 10.3 Macros

Ejemplo: grabar una transformación en el registro `a`:

1. `qa`: iniciar grabación.
2. Ejecutar los cambios.
3. `q`: terminar.
4. `@a`: ejecutar.
5. `10@a`: repetir diez veces.

Una macro es una secuencia de comandos reproducible. Probala primero sobre pocas líneas y guardá una copia del archivo si el cambio es destructivo.

---

# 11. Comandos Ex y línea de comandos

Los comandos Ex comienzan habitualmente con `:`. Son útiles para operaciones sobre rangos, archivos, opciones y configuración.

Ejemplos:

```vim
:write
:quit
:set number
:set nonumber
:set number?
:help :write
```

Rangos:
- `%`: todo el buffer.
- `.`: línea actual.
- `$`: última línea.
- `'<,'>`: selección visual.
- `10,20`: líneas 10 a 20.
- `.,$`: línea actual hasta el final.

Ejemplos:

```vim
:10,20delete
:%normal ==
:%!sort
```

`:!comando` ejecuta un comando externo. `:%!comando` filtra el buffer completo por ese comando; usalo con cuidado, porque reemplaza el contenido por la salida del proceso.

---

# 12. Opciones, variables y configuración

Las opciones cambian el comportamiento del editor.

Tipos:
- booleanas: activadas/desactivadas.
- numéricas: valor entero.
- string: texto.

Comandos:

```vim
:set number
:set nonumber
:set number!
:set number?
:set tabstop=4
:setlocal spell
```

- `:set`: modificar opciones globales o locales según corresponda.
- `:setlocal`: modificar la opción local del buffer o ventana.
- `:setglobal`: modificar el valor global.

## 12.1 Opciones comunes

| Opción | Propósito |
|---|---|
| `number` | numeración absoluta |
| `relativenumber` | numeración relativa |
| `cursorline` | resaltar línea actual |
| `expandtab` | convertir tabulaciones en espacios |
| `tabstop` | ancho visual de tabulación |
| `shiftwidth` | ancho de indentación |
| `softtabstop` | ancho de tab al editar |
| `smartindent` | indentación inteligente básica |
| `wrap` | ajustar líneas largas |
| `linebreak` | ajustar en límites de palabra |
| `ignorecase` | búsqueda sin distinguir mayúsculas |
| `smartcase` | búsqueda sensible si hay mayúsculas |
| `undofile` | persistir historial de undo |
| `swapfile` | archivo swap de recuperación |
| `backup` | crear backups al sobrescribir |
| `clipboard` | integración con clipboard |
| `termguicolors` | colores RGB |
| `signcolumn` | columna de signos/diagnósticos |
| `splitright` | splits verticales a la derecha |
| `splitbelow` | splits horizontales debajo |
| `scrolloff` | margen vertical alrededor del cursor |
| `updatetime` | demora de eventos periódicos |
| `timeoutlen` | espera de secuencias de mapeos |

No copies opciones de una configuración ajena sin comprender sus efectos. Por ejemplo, desactivar swap o backups puede eliminar mecanismos de recuperación.

---

# 13. Lua para configurar Neovim

Neovim incorpora Lua 5.1/LuaJIT como lenguaje de configuración y scripting. La API de Lua permite trabajar con opciones, mapeos, autocomandos, buffers, ventanas, diagnósticos y plugins.

## 13.1 Ejecutar Lua

Desde Neovim:

```vim
:lua print("Hola desde Lua")
:lua vim.print(vim.inspect(vim.api.nvim_list_bufs()))
```

Cargar un archivo:

```vim
:luafile %
```

Desde la terminal:

```bash
nvim -l script.lua
```

## 13.2 Configurar opciones

```lua
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.termguicolors = true
```

Variantes:
- `vim.opt`: interfaz cómoda para opciones.
- `vim.o`: opciones globales y locales expuestas como valores.
- `vim.bo`: opciones de buffer.
- `vim.wo`: opciones de ventana.

## 13.3 Comandos Vim desde Lua

```lua
vim.cmd("write")
vim.cmd.colorscheme("habamax")
```

Para comandos con argumentos complejos, `vim.cmd()` puede recibir una cadena multilínea.

## 13.4 API y funciones útiles

```lua
vim.notify("Configuración cargada")
vim.fn.getcwd()
vim.fn.expand("%:p")
vim.api.nvim_get_current_buf()
vim.api.nvim_get_current_win()
vim.api.nvim_buf_get_lines(0, 0, -1, false)
```

La API es extensa. Consultá `:help lua-guide` y `:help api` antes de depender de una función concreta.

---

# 14. Estructura modular de `init.lua`

Una configuración mantenible separa responsabilidades. Una estructura razonable:

```text
~/.config/nvim/
├── init.lua
├── lua/
│   └── config/
│       ├── options.lua
│       ├── keymaps.lua
│       ├── autocmds.lua
│       ├── commands.lua
│       └── lazy.lua
└── README.md
```

`init.lua`:

```lua
require("config.options")
require("config.keymaps")
require("config.autocmds")
require("config.commands")
require("config.lazy")
```

`lua/config/options.lua`:

```lua
local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.mouse = "a"
opt.clipboard = "unnamedplus"
opt.breakindent = true
opt.undofile = true
opt.ignorecase = true
opt.smartcase = true
opt.signcolumn = "yes"
opt.termguicolors = true
opt.splitright = true
opt.splitbelow = true
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.expandtab = true
opt.shiftwidth = 4
opt.tabstop = 4
opt.completeopt = { "menu", "menuone", "noselect" }
```

**Advertencia:** `clipboard = "unnamedplus"` requiere que la integración con el sistema esté disponible. Si trabajás por SSH o en un entorno sin servidor gráfico, puede ser conveniente condicionar esta opción.

## 14.1 Cargar módulos de forma segura

Para una configuración propia, `require()` es suficiente. Evitá construir un sistema de carga dinámico complejo antes de necesitarlo.

Para diagnosticar:

```vim
:lua =package.path
:messages
:checkhealth
```

---

# 15. Autocomandos y funciones propias

Los autocomandos ejecutan acciones ante eventos del editor.

Ejemplo:

```lua
local group = vim.api.nvim_create_augroup("user-config", { clear = true })

vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    callback = function()
        vim.highlight.on_yank()
    end,
    desc = "Resaltar brevemente el texto copiado",
})
```

Otros eventos frecuentes:
- `BufEnter`, `BufLeave`
- `BufReadPre`, `BufReadPost`
- `BufWritePre`, `BufWritePost`
- `FileType`
- `VimEnter`, `VimLeavePre`
- `InsertEnter`, `InsertLeave`
- `LspAttach`

Ejemplo de configuración específica por tipo de archivo:

```lua
vim.api.nvim_create_autocmd("FileType", {
    pattern = { "python", "lua" },
    callback = function()
        vim.opt_local.shiftwidth = 4
        vim.opt_local.tabstop = 4
        vim.opt_local.expandtab = true
    end,
})
```

No uses autocomandos globales para resolver algo que puede configurarse con una opción local o una detección de tipo de archivo.

---

# 16. Mapeos de teclado bien diseñados

La API moderna recomendada para crear mapeos en Lua es `vim.keymap.set()`.

```lua
vim.keymap.set("n", "<leader>w", "<cmd>write<cr>", {
    desc = "Guardar archivo",
    silent = true,
})
```

Modos:
- `n`: Normal.
- `i`: Insert.
- `v`: Visual.
- `x`: Visual solamente.
- `s`: Select.
- `o`: Operator-pending.
- `t`: Terminal.
- `c`: Command-line.

Ejemplo:

```lua
vim.g.mapleader = " "

vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<cr>", {
    desc = "Limpiar resaltado de búsqueda",
})

vim.keymap.set("n", "<leader>q", "<cmd>confirm qall<cr>", {
    desc = "Cerrar Neovim",
})
```

Definí `mapleader` antes de cargar plugins que lo utilicen.

Buenas prácticas:
1. Cada mapeo debe tener una descripción.
2. Evitá sobrescribir comandos nativos sin motivo.
3. Usá `<leader>` para acciones propias.
4. No acumules mapeos duplicados.
5. Elegí una convención coherente.
6. Documentá los atajos no obvios.

Diagnóstico:

```vim
:map
:nmap
:verbose nmap <leader>w
```

---

# 17. Diagnóstico y resolución de problemas

Neovim incluye mecanismos para inspeccionar el entorno.

```vim
:checkhealth
:checkhealth vim.lsp
:messages
:scriptnames
:version
:echo stdpath('config')
```

Comandos de diagnóstico:
- `:checkhealth`: verifica proveedores, herramientas y componentes.
- `:messages`: muestra mensajes recientes.
- `:scriptnames`: lista scripts cargados.
- `:verbose map`: ayuda a localizar quién definió un mapeo.
- `:verbose set option?`: rastrea cambios de una opción.
- `:profile`: herramientas de profiling.
- `nvim --clean`: aísla problemas de configuración.
- `nvim -u NONE`: prueba sin configuración del usuario.

## 17.1 Método de troubleshooting

1. Reproducir el problema.
2. Repetir con `nvim --clean`.
3. Revisar `:messages` y `:checkhealth`.
4. Identificar si el origen es core, configuración, plugin, LSP o herramienta externa.
5. Desactivar el componente sospechoso.
6. Corregir una sola variable por vez.
7. Registrar el cambio para poder reproducirlo.

No actualices todos los plugins y el editor al mismo tiempo cuando estés diagnosticando una regresión. Es una excelente forma de perder la pista.

---

# 18. Plugins: arquitectura y gestión

Un plugin amplía el editor. Puede aportar una interfaz, una integración con una herramienta externa, una función de edición o una biblioteca para otros plugins.

Antes de instalar:
- ¿La funcionalidad ya existe en Neovim?
- ¿El plugin está mantenido?
- ¿Qué dependencias agrega?
- ¿Cómo afecta el inicio?
- ¿Qué datos o comandos ejecuta?
- ¿Tiene documentación y licencia claras?

## 18.1 Gestor de plugins

Neovim moderno incluye `vim.pack` en versiones recientes. También existen gestores externos consolidados como `lazy.nvim`. La disponibilidad y API exacta dependen de la versión instalada: verificá `:help vim.pack` o la documentación del gestor elegido.

No mezcles gestores. Elegí uno, documentá el bootstrap y fijá versiones/commits cuando la reproducibilidad sea importante.

### Ejemplo conceptual con lazy.nvim

Este ejemplo ilustra el formato de especificación de plugins de lazy.nvim; no es una API nativa de Neovim:

```lua
{
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {},
}
```

El gestor instala el plugin, resuelve dependencias y controla cuándo cargarlo. Consultá la documentación del proyecto para la versión concreta.

## 18.2 Organización de specs

```text
lua/
└── plugins/
    ├── colorscheme.lua
    ├── treesitter.lua
    ├── lsp.lua
    ├── completion.lua
    ├── telescope.lua
    └── git.lua
```

Una especificación por plugin o grupo funcional facilita revisar, actualizar y depurar.

---

# 19. Treesitter y resaltado sintáctico

Tree-sitter analiza el código en un árbol sintáctico incremental. Neovim puede usarlo para resaltado y otras funcionalidades estructurales, y plugins pueden ampliar su uso con selección de nodos, text objects o plegado.

No confundas:
- **Syntax highlighting tradicional:** reglas de sintaxis del editor.
- **Tree-sitter:** análisis sintáctico incremental.
- **LSP semantic tokens:** información semántica suministrada por un servidor de lenguaje.

La integración y los parsers disponibles dependen de la versión y configuración. Consultá `:help treesitter` y la documentación del plugin que uses. No asumas que todos los lenguajes requieren el mismo parser ni que un plugin externo sea imprescindible para tener resaltado básico.

---

# 20. LSP: inteligencia de código

LSP significa Language Server Protocol. Neovim actúa como cliente; los servidores de lenguaje son procesos externos que entienden un lenguaje o ecosistema.

Funciones habituales:
- ir a definición y declaración;
- encontrar referencias;
- hover/documentación;
- renombrado semántico;
- diagnósticos;
- acciones de código;
- formateo, si el servidor lo ofrece;
- completion, si se integra con un sistema de completion.

Neovim incluye un cliente LSP nativo. Los servidores se instalan por separado mediante el gestor del sistema, herramientas del lenguaje o un gestor especializado.

## 20.1 Conceptos esenciales

| Concepto | Función |
|---|---|
| LSP client | cliente integrado en Neovim |
| Language server | proceso externo por lenguaje |
| Capabilities | capacidades que cliente y servidor negocian |
| Diagnostics | errores, warnings e información |
| Code action | corrección/refactorización sugerida |
| Workspace | proyecto o ámbito analizado |
| Root directory | raíz desde la que el servidor interpreta el proyecto |

## 20.2 Configuración nativa

La API de configuración LSP ha evolucionado. En versiones actuales se recomienda consultar `:help lsp` y `:help vim.lsp.config`; ejemplos antiguos basados exclusivamente en `require('lspconfig').servidor.setup()` pueden no representar el enfoque más reciente.

Patrón de configuración nativo en versiones que incluyen `vim.lsp.config`:

```lua
-- Ejemplo ilustrativo: requiere el servidor instalado y
-- una versión de Neovim que incluya vim.lsp.config.
vim.lsp.config("lua_ls", {
    cmd = { "lua-language-server" },
    filetypes = { "lua" },
    root_markers = { ".luarc.json", ".luarc.jsonc", ".git" },
})

vim.lsp.enable("lua_ls")
```

Para adjuntar mapeos al buffer cuando se conecta un servidor:

```lua
vim.api.nvim_create_autocmd("LspAttach", {
    callback = function(args)
        local opts = { buffer = args.buf, silent = true }

        vim.keymap.set("n", "gd", vim.lsp.buf.definition,
            vim.tbl_extend("force", opts, { desc = "Ir a definición" }))

        vim.keymap.set("n", "gr", vim.lsp.buf.references,
            vim.tbl_extend("force", opts, { desc = "Ver referencias" }))

        vim.keymap.set("n", "K", vim.lsp.buf.hover,
            vim.tbl_extend("force", opts, { desc = "Documentación" }))

        vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename,
            vim.tbl_extend("force", opts, { desc = "Renombrar símbolo" }))

        vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action,
            vim.tbl_extend("force", opts, { desc = "Acción de código" }))
    end,
})
```

Verificación:

```vim
:checkhealth vim.lsp
:LspInfo
```

` :LspInfo` puede provenir de herramientas/plugins y no debe asumirse como comando universal del core. En caso de duda, usá `:checkhealth vim.lsp` y las APIs de `vim.lsp`.

## 20.3 Servidores frecuentes

Ejemplos de servidores por ecosistema:
- Lua: `lua-language-server`.
- Python: `basedpyright` o `pyright`.
- TypeScript/JavaScript: `typescript-language-server`.
- Go: `gopls`.
- Rust: `rust-analyzer`.
- Bash: `bash-language-server`.
- JSON: `vscode-json-language-server`.
- YAML: `yaml-language-server`.

La instalación y el nombre del ejecutable dependen del paquete elegido. Para Python, por ejemplo, el entorno del proyecto y sus dependencias importan tanto como el servidor.

---

# 21. Completion, snippets y firma

El autocompletado puede combinar varias fuentes:
- LSP;
- palabras del buffer;
- rutas;
- snippets;
- APIs de plugins.

Neovim cuenta con mecanismos nativos de completion. Plugins como `nvim-cmp` o alternativas modernas pueden ofrecer una interfaz más completa, pero no son equivalentes al cliente LSP: se integran con él.

Conceptos:
- **Completion item:** sugerencia.
- **Snippet:** plantilla con campos editables.
- **Signature help:** firma de función y parámetros.
- **Completion source:** origen de sugerencias.

Elegí una única arquitectura de completion. Evitá instalar dos motores que compitan por el mismo comportamiento.

---

# 22. Formateo, linting y herramientas externas

Son responsabilidades diferentes:

- **Formatter:** reescribe el formato del código.
- **Linter:** detecta patrones problemáticos.
- **Type checker:** verifica tipos.
- **LSP:** expone capacidades semánticas y diagnósticos.
- **Compiler/test runner:** ejecuta el proceso de compilación o pruebas.

Ejemplos:
- Python: Ruff, Black, basedpyright/pyright.
- JavaScript/TypeScript: Prettier, ESLint, TypeScript.
- Go: `gofmt`, `goimports`, `golangci-lint`.
- Rust: `rustfmt`, Clippy.
- Lua: `stylua`, `luacheck`.

No ejecutes automáticamente dos formatters sobre el mismo archivo sin definir cuál tiene autoridad. Definí reglas en el repositorio (`pyproject.toml`, `.editorconfig`, `package.json`, etc.) para que el editor no sea la única fuente de verdad.

---

# 23. Git, búsqueda fuzzy y navegación del proyecto

Neovim puede integrarse con Git mediante comandos externos, plugins o herramientas de búsqueda.

Herramientas CLI útiles:
- `git`: control de versiones.
- `ripgrep` (`rg`): búsqueda recursiva.
- `fd`/`fdfind`: búsqueda de archivos.
- `fzf`: selección fuzzy.
- `lazygit`: interfaz TUI para Git.

Ejemplos desde Neovim:

```vim
:!git status --short
:terminal git log --oneline --decorate -10
:vimgrep /TODO/ **/*.lua
:copen
```

Un plugin como Telescope puede proveer buscador fuzzy de archivos, buffers, símbolos y referencias. Otra alternativa es usar herramientas CLI y mantener el editor más liviano.

Flujo recomendado:
1. Abrir Neovim desde la raíz del repositorio.
2. Confirmar el directorio actual con `:pwd`.
3. Buscar archivos y símbolos.
4. Usar LSP para navegación semántica.
5. Usar Git para revisar cambios y contexto.
6. Ejecutar tests desde terminal integrada o externa.

---

# 24. Terminal, jobs y workflow

Neovim incluye un emulador de terminal:

```vim
:terminal
:split | terminal
:vsplit | terminal
```

En modo Terminal-Job, el teclado se entrega al proceso. Para volver a Normal:

```text
Ctrl-\ Ctrl-n
```

Desde Normal:
- `i` vuelve a interactuar con el proceso.
- `:q` cierra la ventana cuando corresponde.
- `:bdelete!` puede cerrar el buffer de terminal, pero verificá que no estés interrumpiendo un proceso importante.

Los comandos `:!` ejecutan procesos externos sin convertir necesariamente la ventana actual en una terminal interactiva.

---

# 25. Depuración con DAP

DAP (Debug Adapter Protocol) es un protocolo para integrar depuradores. Neovim no incluye por sí solo todos los adaptadores de depuración de cada lenguaje.

Una arquitectura típica:
- cliente DAP dentro de Neovim;
- adaptador específico del lenguaje;
- runtime o debugger correspondiente;
- configuración de lanzamiento del proyecto.

Antes de incorporar DAP:
1. Confirmá que el lenguaje y su debugger funcionan fuera del editor.
2. Identificá el adaptador compatible.
3. Definí launch/attach y rutas de ejecutables.
4. Versioná la configuración del proyecto cuando sea portable.
5. Evitá rutas absolutas propias de una sola workstation.

---

# 26. Personalización visual y ergonomía

Neovim permite configurar:
- colores;
- números de línea;
- columnas de signos;
- statusline;
- folds;
- ventanas;
- cursor;
- fuentes y glifos según terminal.

Ejemplo básico:

```lua
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.signcolumn = "yes"
vim.opt.colorcolumn = "100"
vim.opt.wrap = false
vim.opt.scrolloff = 8
```

Para temas:

```vim
:colorscheme habamax
:colorscheme default
```

Los temas externos pueden requerir `termguicolors` y una terminal compatible. No confundas los iconos del editor con capacidades del terminal: los glifos dependen de la fuente instalada.

---

# 27. Rendimiento, lazy-loading y mantenimiento

El rendimiento se gestiona midiendo, no acumulando opciones preventivas.

## 27.1 Principios

- Mantener pocos plugins.
- Cargar bajo demanda cuando tenga sentido.
- Evitar trabajo pesado en autocomandos frecuentes.
- No ejecutar procesos externos innecesarios en cada pulsación.
- Evitar escanear directorios enormes sin exclusiones.
- Revisar el costo de parsers, LSP y formatters.
- Medir el tiempo de inicio antes y después de cambios.

## 27.2 Medición

```bash
nvim --startuptime /tmp/nvim-startup.log
```

Después revisá el log:

```bash
less /tmp/nvim-startup.log
```

Otras técnicas:
- `:profile start /tmp/nvim-profile.log`
- `:profile func *`
- `:profile file *`
- `:profile stop`

No optimices prematuramente. Primero obtené una medición reproducible.

## 27.3 Actualizaciones reproducibles

Una configuración de workstation debería documentar:
- versión mínima de Neovim;
- gestor de plugins elegido;
- lockfile o commits fijados;
- herramientas externas requeridas;
- servidores LSP y formatters;
- pasos de bootstrap;
- procedimiento de backup y rollback.

Un gestor de plugins con lockfile mejora la reproducibilidad, pero no fija automáticamente versiones de servidores LSP, binarios del sistema ni runtimes. Esas dependencias también deben declararse.

---

# 28. Seguridad y confiabilidad

Neovim puede ejecutar Lua, Vimscript, comandos del sistema y plugins de terceros. Una configuración no es un archivo de preferencias inocuo: es código ejecutable.

Buenas prácticas:
1. Instalá plugins desde repositorios confiables.
2. Revisá scripts de bootstrap antes de ejecutarlos.
3. No ejecutes archivos de configuración de proyectos desconocidos sin inspeccionarlos.
4. No guardes tokens ni contraseñas en `init.lua`.
5. Evitá plugins abandonados o con permisos excesivos.
6. Usá Git para versionar la configuración.
7. Conservá un backup antes de una migración.
8. Probá cambios con `nvim --clean` o una configuración aislada.
9. No desactives mecanismos de recuperación sin una razón concreta.

Para probar una configuración alternativa:

```bash
NVIM_APPNAME=nvim-test nvim
```

Esto usa un directorio de configuración alternativo basado en el nombre de aplicación, útil para experimentar sin romper la configuración principal.

---

# 29. Configuración de referencia: base mínima en Lua

La siguiente base prioriza legibilidad y pocas dependencias. No instala plugins ni servidores LSP.

Estructura:

```text
~/.config/nvim/
├── init.lua
└── lua/
    └── config/
        ├── options.lua
        ├── keymaps.lua
        └── autocmds.lua
```

`init.lua`:

```lua
require("config.options")
require("config.keymaps")
require("config.autocmds")
```

`lua/config/options.lua`:

```lua
local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.mouse = "a"
opt.breakindent = true
opt.undofile = true
opt.ignorecase = true
opt.smartcase = true
opt.signcolumn = "yes"
opt.termguicolors = true
opt.splitright = true
opt.splitbelow = true
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.expandtab = true
opt.shiftwidth = 4
opt.tabstop = 4
opt.completeopt = { "menu", "menuone", "noselect" }

-- Activar solo si el entorno dispone de clipboard funcional:
-- opt.clipboard = "unnamedplus"
```

`lua/config/keymaps.lua`:

```lua
vim.g.mapleader = " "

local map = vim.keymap.set

map("n", "<Esc>", "<cmd>nohlsearch<cr>", {
    desc = "Limpiar búsqueda",
})

map("n", "<leader>w", "<cmd>write<cr>", {
    desc = "Guardar archivo",
})

map("n", "<leader>q", "<cmd>confirm qall<cr>", {
    desc = "Salir de Neovim",
})

map("n", "<leader>h", "<C-w>h", { desc = "Ventana izquierda" })
map("n", "<leader>j", "<C-w>j", { desc = "Ventana inferior" })
map("n", "<leader>k", "<C-w>k", { desc = "Ventana superior" })
map("n", "<leader>l", "<C-w>l", { desc = "Ventana derecha" })
```

`lua/config/autocmds.lua`:

```lua
local group = vim.api.nvim_create_augroup("user-config", {
    clear = true,
})

vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    callback = function()
        vim.highlight.on_yank()
    end,
    desc = "Resaltar texto copiado",
})

vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "lua", "python" },
    callback = function()
        vim.opt_local.expandtab = true
        vim.opt_local.shiftwidth = 4
        vim.opt_local.tabstop = 4
    end,
    desc = "Indentación para Lua y Python",
})
```

Validá la configuración:

```bash
nvim --headless \
  +'lua assert(type(vim.opt.number) == "table")' \
  +'quit'
```

Y revisá:

```vim
:checkhealth
:messages
```

---

# 30. Recetas prácticas

## 30.1 Editar varios archivos

```bash
nvim archivo1.lua archivo2.lua archivo3.lua
```

Después:

```vim
:next
:previous
:all
```

## 30.2 Abrir en una línea específica

```bash
nvim +42 archivo.py
```

O:

```bash
nvim +/TODO archivo.py
```

## 30.3 Comparar archivos

```bash
nvim -d archivo-a.conf archivo-b.conf
```

## 30.4 Abrir desde stdin

```bash
comando | nvim -
```

## 30.5 Editar como root de forma segura

Preferí editar archivos del sistema mediante herramientas de privilegios y mecanismos de escritura controlados. No abras una sesión completa como root por comodidad. Si usás `sudoedit`, respetá el editor configurado:

```bash
sudoedit /etc/hosts
```

## 30.6 Crear un backup rápido

```bash
cp archivo.conf "archivo.conf.$(date +%Y%m%d-%H%M%S).bak"
```

## 30.7 Ejecutar una prueba desde Neovim

```vim
:!pytest -q
```

Para procesos interactivos o largos, usá `:terminal` o una terminal externa.

---

# 31. Plan de aprendizaje de 30 días

| Período | Objetivo | Práctica |
|---|---|---|
| Días 1–3 | Modos y navegación | `:Tutor`, movimientos, Insert |
| Días 4–6 | Operadores y objetos | `d`, `c`, `y`, `iw`, `ap` |
| Días 7–9 | Buffers y ventanas | splits, buffers, tabs |
| Días 10–12 | Búsqueda y sustitución | `/`, `?`, `:s`, regex |
| Días 13–15 | Registros y macros | yank, registros nombrados, `.` |
| Días 16–18 | Configuración | opciones y mapeos Lua |
| Días 19–21 | Modularización | `init.lua`, módulos, autocmds |
| Días 22–24 | Herramientas de desarrollo | LSP, formatter, terminal |
| Días 25–27 | Plugins | instalar solo lo necesario |
| Días 28–30 | Mantenimiento | diagnóstico, profiling, Git |

Criterio para avanzar: poder editar un archivo real sin depender constantemente de una chuleta. No hace falta memorizar todos los comandos.

---

# 32. Glosario

| Término | Definición |
|---|---|
| Modal editing | edición basada en modos |
| Normal mode | modo de navegación y operaciones |
| Operator | acción que espera un movimiento/objeto |
| Motion | movimiento del cursor |
| Text object | unidad estructural de texto |
| Buffer | contenido en memoria |
| Window | vista de un buffer |
| Tabpage | conjunto de ventanas |
| Register | almacenamiento temporal de texto |
| Mark | posición nombrada |
| Jumplist | historial de saltos |
| Quickfix | lista de ubicaciones/errores |
| Location list | lista asociada a una ventana |
| Autocmd | acción disparada por un evento |
| Mapping | asociación entre teclas y acciones |
| Leader | prefijo para mapeos personalizados |
| LSP | protocolo de servidor de lenguaje |
| DAP | protocolo de depuración |
| Tree-sitter | parser incremental |
| Formatter | herramienta que reescribe formato |
| Linter | analizador de problemas potenciales |
| Plugin spec | declaración de un plugin y su configuración |
| Lazy-loading | carga diferida de componentes |

---

# 33. Referencias oficiales y recursos

## Documentación oficial

- Manual de usuario: https://neovim.io/doc/user/
- Introducción a Neovim: https://neovim.io/doc/user/nvim.html
- Guía de Lua: https://neovim.io/doc/user/lua-guide.html
- Referencia de Lua: https://neovim.io/doc/user/lua.html
- API: https://neovim.io/doc/user/api.html
- Opciones: https://neovim.io/doc/user/options.html
- LSP: https://neovim.io/doc/user/lsp.html
- Tree-sitter: https://neovim.io/doc/user/treesitter.html
- Plugins incluidos: https://neovim.io/doc/user/plugins.html

## Guía en castellano

- Inicio: https://www.guia-neovim.es/
- Configuración: https://www.guia-neovim.es/configuracion/
- Plugins: https://www.guia-neovim.es/plugins/
- LSP: https://www.guia-neovim.es/plugins/lsp/
- Configuraciones de Neovim: https://www.guia-neovim.es/configuraciones-neovim/

## Proyectos para estudiar

- Kickstart.nvim: https://github.com/nvim-lua/kickstart.nvim
- lazy.nvim: https://github.com/folke/lazy.nvim
- Neovim: https://github.com/neovim/neovim

---

# Criterio final

La forma más sólida de dominar Neovim no es instalar una distribución que oculte sus mecanismos. Es aprender el editor nativo, mantener una configuración pequeña y explícita, y sumar herramientas cuando resuelvan una necesidad concreta.

Para una workstation Linux administrada mediante dotfiles, tratá `~/.config/nvim` como código de infraestructura:
- versionado en Git;
- bootstrap idempotente;
- dependencias declaradas;
- cambios revisables;
- lockfile cuando el gestor lo permita;
- pruebas en una instancia aislada;
- recuperación sencilla ante una actualización problemática.

Una configuración excelente no es la que tiene más plugins. Es la que permite trabajar con previsibilidad y que podés reconstruir, entender y reparar.
