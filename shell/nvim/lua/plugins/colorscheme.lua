-- Tema de Neovim sincronizado con la estética INIT/HUD de Hyprland.
-- Resuelve hypr/themes/active y aplica la paleta init-hud (oscuro) o
-- init-hud-light (claro) sobre tokyonight, que provee todos los grupos base.
-- Al recuperar el foco, vuelve a comprobar el tema para acompañar los cambios
-- hechos con Super+Shift+T sin reiniciar Neovim.

-- El repo no enlaza ~/.config/hypr/themes/active; los scripts sí viven como
-- symlinks al repo, así que se resuelve la ruta real desde theme-switch.sh.
local uv = vim.uv or vim.loop

-- Paletas destiladas de hypr/themes/init-hud*/kitty/kitty.conf y de los
-- flavors de Yazi: 90% frío (turquesa/cian), 7% ámbar, 3% carmesí.
local dark = {
  bg = "#071017",
  bg_dark = "#0d1e2a",
  bg_dark1 = "#091720",
  bg_highlight = "#102933",
  bg_float = "#0d1e2a",
  bg_sidebar = "#0d1e2a",
  bg_popup = "#0d1e2a",
  bg_statusline = "#0d1e2a",
  bg_visual = "#0c3a43",
  bg_search = "#ff9e2c",
  fg = "#d8f3f8",
  fg_dark = "#a9cdd8",
  fg_gutter = "#3f6274",
  fg_float = "#d8f3f8",
  fg_sidebar = "#a9cdd8",
  black = "#041017",
  comment = "#5c8291",
  border = "#1b4254",
  border_highlight = "#2de2e6",
  dark3 = "#3f6274",
  dark5 = "#5c8291",
  terminal_black = "#0d1e2a",
  blue = "#2de2e6",
  blue0 = "#168794",
  blue1 = "#7ef0f2",
  blue2 = "#7ef0f2",
  blue5 = "#8fb7c7",
  blue6 = "#7ef0f2",
  blue7 = "#168794",
  cyan = "#7ef0f2",
  teal = "#168794",
  green = "#2ceaa3",
  green1 = "#5ef2bc",
  green2 = "#2ceaa3",
  yellow = "#ffb85c",
  orange = "#ff9e2c",
  red = "#ff2a4b",
  red1 = "#ff5c75",
  magenta = "#9ebcff",
  magenta2 = "#ff9e2c",
  purple = "#7aa2f7",
  error = "#ff2a4b",
  warning = "#ff9e2c",
  info = "#2de2e6",
  hint = "#168794",
  todo = "#2de2e6",
  diff = {
    add = "#0f4036",
    change = "#1c2a3f",
    delete = "#3e1622",
    text = "#7aa2f7",
  },
  git = {
    add = "#1f9e72",
    change = "#526fa9",
    delete = "#a82139",
    ignore = "#3f6274",
  },
  rainbow = {
    "#2de2e6",
    "#ffb85c",
    "#2ceaa3",
    "#168794",
    "#9ebcff",
    "#7aa2f7",
    "#ff9e2c",
    "#ff2a4b",
  },
  terminal = {
    black = "#0d1e2a",
    black_bright = "#5c8291",
    red = "#ff2a4b",
    red_bright = "#ff5c75",
    green = "#2ceaa3",
    green_bright = "#5ef2bc",
    yellow = "#ff9e2c",
    yellow_bright = "#ffb85c",
    blue = "#168794",
    blue_bright = "#2de2e6",
    magenta = "#7aa2f7",
    magenta_bright = "#9ebcff",
    cyan = "#2de2e6",
    cyan_bright = "#7ef0f2",
    white = "#d8f3f8",
    white_bright = "#ffffff",
  },
  ui = {
    accent = "#2de2e6",
    border = "#1b4254",
    float_border = "#168794",
    float_bg = "#0d1e2a",
    line_nr = "#3f6274",
    selection_bg = "#ff9e2c",
    selection_fg = "#071017",
    visual_bg = "#0c3a43",
    search_bg = "#ff9e2c",
    search_fg = "#071017",
    cursor_bg = "#2de2e6",
    cursor_fg = "#071017",
  },
}

local light = {
  bg = "#f3f7f9",
  bg_dark = "#e8eff3",
  bg_dark1 = "#dde6ec",
  bg_highlight = "#e3edf1",
  bg_float = "#e8eff3",
  bg_sidebar = "#e8eff3",
  bg_popup = "#e8eff3",
  bg_statusline = "#e8eff3",
  bg_visual = "#c7e4ec",
  bg_search = "#b85600",
  fg = "#0f212b",
  fg_dark = "#1f3d4c",
  fg_gutter = "#8db2bf",
  fg_float = "#0f212b",
  fg_sidebar = "#1f3d4c",
  black = "#0b1a22",
  comment = "#4f6f7e",
  border = "#8db2bf",
  border_highlight = "#00768a",
  dark3 = "#8db2bf",
  dark5 = "#4f6f7e",
  terminal_black = "#dde6ec",
  blue = "#00768a",
  blue0 = "#005f70",
  blue1 = "#005f70",
  blue2 = "#005f70",
  blue5 = "#3d5d6d",
  blue6 = "#005f70",
  blue7 = "#4b7f8c",
  cyan = "#005f70",
  teal = "#0b8057",
  green = "#0b8057",
  green1 = "#086b48",
  green2 = "#0b8057",
  yellow = "#9c4700",
  orange = "#b85600",
  red = "#cc193b",
  red1 = "#b31232",
  magenta = "#4356b8",
  magenta2 = "#b85600",
  purple = "#4356b8",
  error = "#cc193b",
  warning = "#b85600",
  info = "#005f70",
  hint = "#0b8057",
  todo = "#00768a",
  diff = {
    add = "#c9e2dc",
    change = "#d1e5e9",
    delete = "#eccfd7",
    text = "#005f70",
  },
  git = {
    add = "#459e80",
    change = "#3d96a6",
    delete = "#d6506a",
    ignore = "#8db2bf",
  },
  rainbow = {
    "#00768a",
    "#9c4700",
    "#0b8057",
    "#005f70",
    "#4356b8",
    "#4356b8",
    "#b85600",
    "#cc193b",
  },
  terminal = {
    black = "#0f212b",
    black_bright = "#4f6f7e",
    red = "#cc193b",
    red_bright = "#b31232",
    green = "#0b8057",
    green_bright = "#086b48",
    yellow = "#8f4000",
    yellow_bright = "#9c4700",
    blue = "#005f70",
    blue_bright = "#00768a",
    magenta = "#4356b8",
    magenta_bright = "#3647a3",
    cyan = "#00768a",
    cyan_bright = "#005f70",
    white = "#4f6f7e",
    white_bright = "#0f212b",
  },
  ui = {
    accent = "#00768a",
    border = "#8db2bf",
    float_border = "#005f70",
    float_bg = "#e8eff3",
    line_nr = "#8db2bf",
    selection_bg = "#b85600",
    selection_fg = "#f3f7f9",
    visual_bg = "#c7e4ec",
    search_bg = "#b85600",
    search_fg = "#f3f7f9",
    cursor_bg = "#00768a",
    cursor_fg = "#f3f7f9",
  },
}

local function current_palette()
  return vim.o.background == "light" and light or dark
end

local function active_theme_path()
  local candidates = { vim.fn.expand("~/.config/hypr/themes/active") }

  local script = vim.fn.resolve(vim.fn.expand("~/.config/hypr/scripts/theme-switch.sh"))
  if script ~= "" then
    local hypr_dir = vim.fn.fnamemodify(script, ":h:h")
    candidates[#candidates + 1] = hypr_dir .. "/themes/active"
  end

  candidates[#candidates + 1] = vim.fn.expand("~/.dotfiles/hypr/themes/active")

  for _, path in ipairs(candidates) do
    if uv.fs_lstat(path) then
      return path
    end
  end
  return nil
end

local function dotfiles_mode()
  local path = active_theme_path()
  if not path then
    return vim.o.background == "light" and "light" or "dark"
  end
  local target = uv.fs_readlink(path) or path
  return target:find("light", 1, true) and "light" or "dark"
end

local function apply_mode(mode)
  local colorscheme = mode == "light" and "tokyonight-day" or "tokyonight-night"
  if vim.g.colors_name ~= colorscheme then
    vim.o.background = mode
    vim.cmd.colorscheme(colorscheme)
  end
end

return {
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      require("tokyonight").setup({
        style = "night",
        transparent = false,
        terminal_colors = true,
        styles = {
          comments = { italic = true },
          keywords = { italic = true },
          functions = {},
          variables = {},
        },
        on_colors = function(c)
          local p = current_palette()
          for k, v in pairs(p) do
            if k ~= "ui" then
              c[k] = type(v) == "table" and vim.deepcopy(v) or v
            end
          end
          c.none = "NONE"

          -- Mantener los blends de tokyonight sobre el fondo activo real.
          local ok, util = pcall(require, "tokyonight.util")
          if ok then
            util.bg = p.bg
            util.fg = p.fg
          end
        end,
        on_highlights = function(hl)
          local u = current_palette().ui
          hl.Cursor = { fg = u.cursor_fg, bg = u.cursor_bg }
          hl.CursorLineNr = { fg = u.accent, bold = true }
          hl.LineNr = { fg = u.line_nr }
          hl.WinSeparator = { fg = u.border }
          hl.FloatBorder = { fg = u.float_border, bg = u.float_bg }
          hl.TelescopeBorder = { fg = u.float_border, bg = u.float_bg }
          hl.TelescopeTitle = { fg = u.accent, bg = u.float_bg, bold = true }
          hl.TelescopeSelection = { fg = u.selection_fg, bg = u.selection_bg, bold = true }
          hl.TelescopeSelectionCaret = { fg = u.selection_fg, bg = u.selection_bg }
          hl.PmenuSel = { fg = u.selection_fg, bg = u.selection_bg, bold = true }
          hl.Visual = { bg = u.visual_bg }
          hl.Search = { fg = u.search_fg, bg = u.search_bg }
          hl.IncSearch = { fg = u.search_fg, bg = u.search_bg, bold = true }
        end,
      })
      apply_mode(dotfiles_mode())

      local group = vim.api.nvim_create_augroup("DotfilesTheme", { clear = true })
      vim.api.nvim_create_autocmd({ "FocusGained", "VimResume" }, {
        group = group,
        callback = function()
          apply_mode(dotfiles_mode())
        end,
      })
    end,
  },
}
