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
