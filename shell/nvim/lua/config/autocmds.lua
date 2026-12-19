-- ==============================================================================
-- Autocomandos (Autocmds)
-- ==============================================================================

local autocmd = vim.api.nvim_create_autocmd
local augroup = vim.api.nvim_create_augroup

-- Resaltar texto copiado (yank) brevemente
local yank_group = augroup("HighlightYank", { clear = true })
autocmd("TextYankPost", {
  group = yank_group,
  pattern = "*",
  callback = function()
    vim.highlight.on_yank({ higroup = "IncSearch", timeout = 150 })
  end,
})

-- Restaurar posición del cursor al reabrir un archivo
local cursor_group = augroup("RestoreCursor", { clear = true })
autocmd("BufReadPost", {
  group = cursor_group,
  callback = function()
    local mark = vim.api.nvim_buf_get_mark(0, '"')
    local lcount = vim.api.nvim_buf_line_count(0)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Cerrar ventanas auxiliares con 'q'
local close_with_q = augroup("CloseWithQ", { clear = true })
autocmd("FileType", {
  group = close_with_q,
  pattern = { "help", "lspinfo", "man", "qf", "checkhealth" },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
    vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = event.buf, silent = true })
  end,
})

-- Recarga automática de archivos modificados en disco (p. ej. por agy/opencode)
local function check_external_changes()
  if vim.fn.getcmdwintype() ~= "" then
    return
  end
  local mode = vim.api.nvim_get_mode().mode
  if mode == "c" or mode == "R" or mode == "r" then
    return
  end
  pcall(vim.cmd, "silent! checktime")
end

local reload_group = augroup("AutoReload", { clear = true })
autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI", "TermClose" }, {
  group = reload_group,
  pattern = "*",
  callback = function()
    if vim.bo.buftype == "" then
      check_external_changes()
    end
  end,
})

autocmd("FileChangedShellPost", {
  group = reload_group,
  pattern = "*",
  callback = function(event)
    local name = vim.fn.fnamemodify(event.file, ":t")
    if name ~= "" then
      vim.notify("Actualizado en disco: " .. name, vim.log.levels.INFO)
    end
  end,
})

-- Timer liviano para refrescar en vivo incluso si Neovim está sin foco junto al agente CLI
local uv = vim.uv or vim.loop
if uv and uv.new_timer then
  local reload_timer = uv.new_timer()
  reload_timer:start(1500, 1500, vim.schedule_wrap(function()
    if vim.api.nvim_get_mode().mode == "n" then
      check_external_changes()
    end
  end))
  autocmd("VimLeavePre", {
    group = reload_group,
    callback = function()
      if not reload_timer:is_closing() then
        reload_timer:stop()
        reload_timer:close()
      end
    end,
  })
end
