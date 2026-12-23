# Manual de uso de Neovim

Guía práctica de **Neovim (`v0.13+`)** configurado como IDE liviano para
reemplazar la capa de **Zed** en el flujo **`agy` + terminal threads** sobre
Hyprland/Wayland, manteniendo arranque rápido, recarga automática desde disco,
integración Git completa (`diffview` + `neogit` + `gitsigns`) y tema
sincronizado (`init-hud` / `init-hud-light`).

---

## 1. Mapa rápido: de Zed a Neovim

| En Zed | En esta configuración de Neovim |
| :--- | :--- |
| Abrir archivo (`Ctrl+P`) | `Ctrl+P` o `<Space>ff` (Telescope) |
| Buscar texto en proyecto | `<Space>fg` (Telescope `live_grep`) |
| Árbol lateral (`Ctrl+B`) | `Ctrl+B` o `<Space>e` (Neo-tree) |
| Outline / símbolos del archivo | `<Space>fs` (Telescope) o `<Space>xs` (Trouble) |
| Símbolos del proyecto | `<Space>fS` (Telescope) |
| Panel *Problems* / errores | `<Space>xx` (proyecto) / `<Space>xX` (buffer) |
| Panel Git + diff visual | `<Space>gd` (Diffview lado a lado) / `<Space>gg` (Neogit) |
| Guardar (`Ctrl+S`) | `Ctrl+S` (en Normal, Insert o Visual) o `<Space>w` |
| Ir a definición / referencias | `gd` / `gr` / `gI` / `K` (hover) |
| Renombrar símbolo / code action | `<Space>rn` / `<Space>ca` |
| Formatear archivo / selección | `<Space>cf` (`conform.nvim`) |
| Ver atajos disponibles | Pulsá `<Space>` y esperá 300 ms (`which-key`) |

La tecla líder (`<leader>`) es **`<Space>`**. Todos los archivos están
versionados en `shell/nvim/` y enlazados en `~/.config/nvim/`.

---

## 2. Comportamiento base y tema

- **Numeración:** `number` + `relativenumber` (saltos precisos tipo `5j`/`12k`).
- **Indentación:** 2 espacios (`expandtab`, `tabstop=2`, `shiftwidth=2`).
- **Búsqueda:** insensible a mayúsculas salvo que escribas una (`ignorecase` + `smartcase`), `<Esc>` limpia el resaltado.
- **Portapapeles y deshacer:** `clipboard = "unnamedplus"` (Wayland vía `wl-clipboard`), `undofile = true` (deshacer persistente entre sesiones, sin `swapfile` ni `backup`).
- **Recarga automática (`AutoReload`):** `autoread = true` + `checktime` en eventos de foco/buffer y un timer cada **1,5 s** en modo Normal (incluso sin foco), ideal cuando `agy` u `opencode` editan archivos en paralelo.
- **Tema sincronizado:** `shell/nvim/lua/plugins/colorscheme.lua` detecta `hypr/themes/active` y aplica la paleta `init-hud` (oscuro) o `init-hud-light` (claro) sobre `tokyonight`, actualizándose al recuperar el foco tras cambiar con `Super+Shift+T`.
- **Mouse habilitado:** `mouse = "a"` (podés hacer click, redimensionar splits y cerrar pestañas con click derecho).

---

## 3. Atajos completos

Los grupos en `which-key` aparecen al presionar `<Space>`:
`a` Agente · `b` Buffers · `c` Código · `f` Buscar · `g` Git · `h` Hunks · `s` Splits · `x` Diagnósticos.

### Edición, guardado y salida

| Atajo | Modo | Acción |
| :--- | :---: | :--- |
| `<C-s>` | N/I/V | Guardar archivo y volver a Normal |
| `<Space>w` / `<Space>q` / `<Space>Q` | N | Guardar / cerrar ventana / forzar salida (`qa!`) |
| `<Esc>` | N | Limpiar resaltado de búsqueda |
| `J` / `K` | V | Mover el bloque seleccionado abajo / arriba |
| `<` / `>` | V | Sangrar manteniendo la selección |
| `p` | X | Pegar sobre selección sin sobrescribir el registro |
| `gcc` / `gc` | N / V | Comentar/descomentar línea o selección *(nativo Neovim)* |

### Splits y buffers (pestañas)

| Atajo | Acción |
| :--- | :--- |
| `<C-h>` / `<C-j>` / `<C-k>` / `<C-l>` | Mover foco entre splits |
| `<Space>sv` / `<Space>sh` | Dividir vertical / horizontalmente |
| `<Space>se` / `<Space>sx` | Igualar tamaño / cerrar split actual |
| `<S-h>` / `<S-l>` o `[b` / `]b` | Pestaña (buffer) anterior / siguiente |
| `<Space>bd` | Cerrar buffer actual |
| `<Space>bo` | Cerrar todos los otros buffers |
| `<Space>bp` / `<Space>bP` | Fijar pestaña / cerrar las no fijadas |

### Explorador de archivos (`neo-tree.nvim`)

Al abrir una carpeta (`nvim .` o modo **Dev** desde Yazi), el árbol lateral se
abre automáticamente junto al área de edición, con pestañas en la barra superior
(**Archivos** · **Buffers** · **Git**) clicables o navegables con `<` / `>`.

| Atajo | Acción |
| :--- | :--- |
| `<C-b>` / `<Space>e` | Abrir/cerrar árbol lateral de archivos |
| `<Space>ag` | Abrir/cerrar panel `git_status` en Neo-tree |
| `<` / `>` (en el árbol) | Cambiar entre pestañas Archivos, Buffers y Git |
| `D` (en el árbol) | Abrir diff lado a lado (`DiffviewOpen`) del archivo o repo |
| Dentro del árbol: `a`, `d`, `r`, `c`, `x`, `p`, `H` | Crear, borrar, renombrar, copiar, cortar, pegar, alternar ocultos |

### Búsqueda y navegación (`telescope.nvim`)

| Atajo | Acción |
| :--- | :--- |
| `<C-p>` / `<Space>ff` | Buscar archivos por nombre |
| `<Space>fg` | Buscar texto en todo el proyecto (`live_grep`) |
| `<Space>fb` | Listar buffers abiertos |
| `<Space>fr` | Archivos recientes |
| `<Space>fh` | Buscar en la ayuda de Neovim |
| `<Space>fs` / `<Space>fS` | Símbolos del archivo / del proyecto (requiere LSP) |
| `<Space>as` | Vista previa de `git status` (cambios del agente) |

### LSP, autocompletado y código

| Atajo | Acción |
| :--- | :--- |
| `gd` / `gI` / `gr` | Ir a definición / implementación / referencias |
| `K` | Documentación flotante (hover) |
| `gl` / `<Space>cd` | Mostrar diagnóstico flotante de la línea |
| `[d` / `]d` | Diagnóstico anterior / siguiente |
| `<Space>rn` | Renombrar símbolo en todo el proyecto |
| `<Space>ca` | Acción de código (quickfix, imports, etc.) |
| `<Space>cf` | Formatear buffer o selección (`conform.nvim`) |
| En Insert: `<Tab>` / `<S-Tab>` / `<C-n>` / `<C-p>` | Navegar menú de completado y snippets (`LuaSnip`) |
| En Insert: `<C-Space>` / `<CR>` | Invocar completado / confirmar |
| En Insert: `<C-d>` / `<C-f>` | Desplazar documentación del popup |

### Paneles IDE (`trouble.nvim`)

| Atajo | Acción |
| :--- | :--- |
| `<Space>xx` | Diagnósticos de todo el proyecto |
| `<Space>xX` | Diagnósticos del buffer actual |
| `<Space>xs` | Panel de símbolos / outline |
| `<Space>xq` | Quickfix en Trouble (se complementa con `:AgentDiff`) |
| `<Space>xl` | Location list en Trouble |

### Git completo (`gitsigns`, `diffview`, `neogit`)

| Atajo | Acción |
| :--- | :--- |
| `<Space>gg` | Abrir **Neogit** (stage, commit, amend, branch, rebase, push/pull) |
| `<Space>gd` | Abrir **Diffview** (diff lado a lado de todo el repo) |
| `<Space>gc` | Cerrar Diffview |
| `<Space>gh` / `<Space>gH` | Historial del archivo actual / del repositorio |
| `]c` / `[c` | Siguiente hunk / hunk anterior |
| `<Space>hp` / `<Space>hP` | Preview inline / flotante del hunk |
| `<Space>hs` / `<Space>hr` | Stage (aceptar) / reset (revertir) hunk o selección visual |
| `<Space>hS` / `<Space>hR` | Stage / reset del buffer completo |
| `<Space>hu` | Deshacer último stage de hunk |
| `<Space>hd` | Diff vertical del archivo contra `HEAD` |
| `<Space>hb` | Blame de la línea actual |

### Flujo con agentes CLI (`agy` / `opencode`)

| Atajo / comando | Acción |
| :--- | :--- |
| `:AgentDiff` / `<Space>ad` | Lista modificados, staged, untracked y eliminados en quickfix |
| `]q` / `[q` | Siguiente / anterior archivo en el quickfix |
| `<Space>ag` | Panel `git_status` en Neo-tree |
| `<Space>as` | `Telescope git_status` con preview |
| `<Space>gd` | Diff lado a lado completo en Diffview |

---

## 4. Uso como IDE: qué está activo automáticamente

### LSPs gestionados por Mason (`lua/plugins/lsp.lua`)
Se instalan de forma condicional según los runtimes disponibles en la estación:
- **Siempre:** `lua_ls`, `bashls`, `marksman`.
- **Si existe `npm`:** `jsonls`, `yamlls`, `ts_ls`, `pyright`.
- **Si existe `go`:** `gopls`.

Podés gestionar o sumar servidores en vivo con `:Mason`.

### Formateo (`conform.nvim`) y linting (`nvim-lint`)
- **Formateo manual (`<Space>cf`):** usa formateador externo si existe; si no, hace fallback al LSP.
- **Formateo al guardar:** activo con `lsp_format = "never"` (solo corre si el formateador dedicado está instalado: `stylua`, `shfmt`, `ruff_format`/`black`, `prettierd`/`prettier`, `gofmt`), evitando diffs masivos inesperados.
- **Linting:** `shellcheck` automático en archivos `sh`/`bash` al abrir, guardar y salir de Insert (si `shellcheck` está en `PATH`).

### Resaltado y sintaxis (treesitter nativo de Neovim)
Sin plugin `nvim-treesitter` ni `tree-sitter-cli` (para evitar dependencias de
Node). Neovim incluye y activa de forma nativa los parsers integrados (`c`,
`diff`, `lua`, `markdown`, `markdown_inline`, `query`, `vim`, `vimdoc`), y usa
el resaltado de sintaxis integrado de Vim para el resto de los lenguajes.

---

## 5. Flujos de trabajo recomendados

### A. Ciclo diario con `agy` + Neovim (reemplazo de Zed)
1. En un pane de `tmux`/Hyprland corrés `agy`; en otro, `nvim`.
2. Cuando `agy` edita archivos, Neovim los recarga solo y muestra una notificación.
3. Pulsá `<Space>gd` para auditar el diff lado a lado de todo el repo (o `<Space>ad` + `]q`/`[q` para ir archivo por archivo).
4. Para descartar o aceptar cambios finos en un archivo, usá `]c`/`[c` y `<Space>hs`/`<Space>hr`.
5. Cuando esté listo, abrí `<Space>gg` (**Neogit**) para stagear y hacer commits atómicos sin salir de Neovim.

### B. Refactorización y navegación de código
1. `<C-p>` para abrir el archivo, `<Space>fs` o `<Space>xs` para ver su estructura.
2. `gd` para saltar a la definición, `K` para leer firma/docs, `gr` para ver usos.
3. `<Space>rn` para renombrar de forma segura con LSP; `<Space>xx` para comprobar que no quedaron errores.
4. `<Space>cf` para formatear y `<Space>gg` para commitear.

### C. Revisión de errores de shell o código
1. Abrí un script `.sh`: `shellcheck` marca advertencias en vivo.
2. Saltá entre avisos con `]d` / `[d` y mirá el detalle con `gl` (o todo junto con `<Space>xX`).

---

## 6. Buenas prácticas

1. **No edites `~/.config/nvim/` directamente:** es un symlink al repo `~/.dotfiles/shell/nvim/`. Editá en el repo y probá en vivo.
2. **Revisá diffs antes de commitear con agentes:** preferí `<Space>gd` (Diffview) o `<Space>gg` (Neogit) en lugar de `git add .` a ciegas; así separás cambios por tema y detectás regresiones rápido.
3. **Respetá `<Space>e`:** diagnósticos flotantes viven en `gl` / `<Space>cd` para no pisar el árbol de Neo-tree.
4. **Mantené el lockfile fuera de Git:** `lazy-lock.json` se escribe en `stdpath("data")` (`~/.local/share/nvim/lazy-lock.json`) para no ensuciar el repo en cada actualización.
5. **Formateo consciente:** instalá los formateadores del proyecto (`stylua`, `shfmt`, `ruff`, `prettier`) solo en los stacks que uses. Mientras no estén, `format_on_save` no altera archivos legacy.
6. **Diagnóstico y mantenimiento:**
   - `:Lazy` — estado/actualización manual de plugins (`checker.enabled = false` a propósito).
   - `:Mason` — instalar/actualizar servidores LSP.
   - `:ConformInfo` — verificar qué formateador se usará en el buffer actual.
   - `:checkhealth` — diagnóstico integral de Neovim, LSP, clipboard y providers.
7. **Evitá sobre-configurar:** no sumes `nvim-dap` ni `neotest` salvo que realmente debuggees con breakpoints o corras suites de tests dentro de Neovim; mantener la config liviana preserva el arranque instantáneo.
8. **Salidas rápidas de emergencia:**
   - `:qa!` (o `<Space>Q`) cierra sin guardar.
   - `nvim --clean` arranca sin config ni plugins si necesitás aislar un problema.

---

## 7. Mapa de archivos (`shell/nvim/`)

| Archivo | Función |
| :--- | :--- |
| `init.lua` | Leader (`<Space>`), imports base y bootstrap de `lazy.nvim` |
| `lua/config/options.lua` | Numeración, indentación, búsqueda, portapapeles, `autoread`, `undofile` |
| `lua/config/keymaps.lua` | Atajos base estilo Zed, splits, buffers, movimiento visual |
| `lua/config/autocmds.lua` | `AutoReload` (1,5 s + eventos), `FileChangedShellPost`, utilidades |
| `lua/config/agent.lua` | `:AgentDiff` (`<Space>ad`) y navegación quickfix (`]q`/`[q`) |
| `lua/plugins/colorscheme.lua` | Paletas `init-hud` / `init-hud-light` sobre `tokyonight` |
| `lua/plugins/lsp.lua` | Mason, `mason-lspconfig` condicional, atajos LSP y `vim.diagnostic.jump` |
| `lua/plugins/completion.lua` | `nvim-cmp` + `LuaSnip` |
| `lua/plugins/formatting.lua` | `conform.nvim` y `nvim-lint` (`shellcheck`) |
| `lua/plugins/git.lua` | `diffview.nvim` y `neogit` |
| `lua/plugins/ide.lua` | `trouble.nvim` (diagnósticos, símbolos, quickfix) |
| `lua/plugins/neotree.lua` | Explorador lateral y vista `git_status` |
| `lua/plugins/telescope.lua` | Buscador de archivos, grep, buffers, símbolos y git |
| `lua/plugins/bufferline.lua` | Pestañas de buffers con indicadores LSP |
| `lua/plugins/ui.lua` | `lualine`, `gitsigns` (`]c`/`[c`, `<Space>h*`) y `which-key` |
| `lua/plugins/autopairs.lua` | Cierre automático de pares |
