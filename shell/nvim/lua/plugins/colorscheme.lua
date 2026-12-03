-- Tema de Neovim sincronizado con la polaridad activa de Hyprland.
-- Resuelve hypr/themes/active y elige tokyonight-day o tokyonight-night.
-- Al recuperar el foco, vuelve a comprobar el tema para acompañar los cambios
-- hechos con Super+Shift+T sin reiniciar Neovim.

-- El repo no enlaza ~/.config/hypr/themes/active; los scripts sí viven como
-- symlinks al repo, así que se resuelve la ruta real desde theme-switch.sh.
local uv = vim.uv or vim.loop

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
          if vim.o.background == "light" then
            c.bg = "#f6f8fa"
            c.bg_dark = "#e9eef2"
            c.bg_dark1 = "#dfe7ed"
            c.bg_float = "#edf2f6"
            c.bg_popup = "#edf2f6"
            c.bg_sidebar = "#edf2f6"
            c.bg_statusline = "#e4ebf0"
            c.bg_highlight = "#dde8ee"
            c.bg_visual = "#bfe4ee"
            c.bg_search = "#f2d68a"

            c.fg = "#0b1116"
            c.fg_dark = "#1f2a33"
            c.fg_gutter = "#52616d"
            c.comment = "#4d5c68"
            c.border = "#5b6c7a"
            c.border_highlight = "#005768"

            c.blue = "#1b4f91"
            c.blue0 = "#005768"
            c.blue1 = "#005768"
            c.blue2 = "#075464"
            c.blue5 = "#004654"
            c.blue6 = "#0a5c43"
            c.cyan = "#005768"
            c.teal = "#0a5c43"
            c.green = "#0a5c43"
            c.green1 = "#0c6e50"
            c.yellow = "#7a4c00"
            c.orange = "#8c3d00"
            c.red = "#a31d39"
            c.red1 = "#8f1630"
            c.magenta = "#6e2278"
            c.purple = "#493894"
          else
            c.comment = "#7e919e"
            c.fg_gutter = "#5c6f7e"
          end
        end,
        on_highlights = function(hl, c)
          if vim.o.background == "light" then
            hl.CursorLineNr = { fg = "#005768", bold = true }
            hl.LineNr = { fg = "#52616d" }
            hl.WinSeparator = { fg = "#5b6c7a" }
            hl.FloatBorder = { fg = "#005768", bg = c.bg_float }
            hl.TelescopeBorder = { fg = "#005768", bg = c.bg_float }
            hl.TelescopeSelection = { fg = "#ffffff", bg = "#005768", bold = true }
            hl.PmenuSel = { fg = "#ffffff", bg = "#005768", bold = true }
            hl.Visual = { bg = "#bfe4ee" }
          end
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
