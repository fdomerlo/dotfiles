-- ==============================================================================
-- Layout tipo IDE al iniciar Neovim dentro de un repositorio Git
-- ==============================================================================
-- Abre Neo-tree a la izquierda (ancho 30) y una terminal inferior compacta
-- debajo del área de edición (sin usar plugins externos ni afectar aperturas
-- de archivos individuales, stdin o modo --headless).

local state = {
  term_buf = nil,
  term_win = nil,
}

local function is_git_repo(dir)
  if vim.fn.executable("git") ~= 1 then
    return false
  end
  vim.fn.system({ "git", "-C", dir, "rev-parse", "--is-inside-work-tree" })
  return vim.v.shell_error == 0
end

local function terminal_height()
  return math.max(8, math.min(14, math.floor(vim.o.lines * 0.25)))
end

local function find_neotree_win()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "neo-tree" then
      return win
    end
  end
  return nil
end

local function find_editor_win(exclude_win)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if win ~= exclude_win then
      local buf = vim.api.nvim_win_get_buf(win)
      local bt = vim.bo[buf].buftype
      if bt == "" then
        return win
      end
    end
  end
  return nil
end

local function configure_term_win(win)
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].winfixheight = true
  vim.wo[win].scrolloff = 0
end

local function start_shell_in_current_buf(dir, term_buf)
  local shell = vim.o.shell ~= "" and vim.o.shell or "/bin/sh"
  local on_exit = function()
    vim.schedule(function()
      if state.term_buf == term_buf then
        state.term_buf = nil
      end
      if state.term_win and vim.api.nvim_win_is_valid(state.term_win)
        and vim.api.nvim_win_get_buf(state.term_win) == term_buf then
        pcall(vim.api.nvim_win_close, state.term_win, true)
        state.term_win = nil
      end
      if vim.api.nvim_buf_is_valid(term_buf) then
        pcall(vim.api.nvim_buf_delete, term_buf, { force = true })
      end
    end)
  end

  if vim.fn.has("nvim-0.11") == 1 then
    vim.fn.jobstart({ shell }, { term = true, cwd = dir, on_exit = on_exit })
  else
    vim.fn.termopen(shell, { cwd = dir, on_exit = on_exit })
  end
end

local function open_bottom_terminal(dir, focus_term)
  local height = terminal_height()

  -- Si la ventana de la terminal ya existe, enfocarla o mantenerla.
  if state.term_win and vim.api.nvim_win_is_valid(state.term_win) then
    if focus_term then
      vim.api.nvim_set_current_win(state.term_win)
      vim.cmd("startinsert")
    end
    return state.term_win
  end

  local neo_win = find_neotree_win()
  local cur_win = vim.api.nvim_get_current_win()
  local anchor_win = (cur_win ~= neo_win and vim.bo[vim.api.nvim_win_get_buf(cur_win)].buftype == "") and cur_win
    or find_editor_win(neo_win)

  if anchor_win and vim.api.nvim_win_is_valid(anchor_win) then
    vim.api.nvim_set_current_win(anchor_win)
  end

  vim.cmd("belowright " .. height .. "split")
  local term_win = vim.api.nvim_get_current_win()

  if state.term_buf and vim.api.nvim_buf_is_valid(state.term_buf) then
    vim.api.nvim_win_set_buf(term_win, state.term_buf)
  else
    vim.cmd("enew")
    local term_buf = vim.api.nvim_get_current_buf()
    vim.bo[term_buf].buflisted = false
    start_shell_in_current_buf(dir, term_buf)
    state.term_buf = term_buf
  end

  configure_term_win(term_win)
  state.term_win = term_win

  if focus_term then
    vim.cmd("startinsert")
  elseif anchor_win and vim.api.nvim_win_is_valid(anchor_win) then
    vim.api.nvim_set_current_win(anchor_win)
  end

  return term_win
end

local function toggle_terminal()
  if state.term_win and vim.api.nvim_win_is_valid(state.term_win) then
    vim.api.nvim_win_close(state.term_win, true)
    state.term_win = nil
    return
  end
  local dir = vim.fn.getcwd()
  open_bottom_terminal(dir, true)
end

local function resolve_startup_dir()
  local argc = vim.fn.argc()
  if argc == 0 then
    local buf = vim.api.nvim_get_current_buf()
    if vim.api.nvim_buf_get_name(buf) ~= "" then
      return nil
    end
    local first_line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ""
    if vim.api.nvim_buf_line_count(buf) > 1 or first_line ~= "" then
      return nil
    end
    return vim.fn.getcwd()
  elseif argc == 1 then
    local arg = vim.fn.argv(0)
    if vim.fn.isdirectory(arg) == 1 then
      return vim.fn.fnamemodify(arg, ":p")
    end
  end
  return nil
end

local function setup_ide_layout()
  if #vim.api.nvim_list_uis() == 0 then
    return
  end
  local dir = resolve_startup_dir()
  if not dir or not is_git_repo(dir) then
    return
  end

  -- Abrir o reutilizar Neo-tree a la izquierda (ancho 30)
  local neo_win = find_neotree_win()
  if not neo_win then
    pcall(vim.cmd, "Neotree show left dir=" .. vim.fn.fnameescape(dir))
    neo_win = find_neotree_win()
  end

  local editor_win = find_editor_win(neo_win)
  if neo_win and not editor_win then
    -- Cuando `nvim .` reemplaza la única ventana por Neo-tree, crear el panel de edición a la derecha.
    vim.api.nvim_set_current_win(neo_win)
    vim.cmd("rightbelow vsplit")
    vim.cmd("enew")
    editor_win = vim.api.nvim_get_current_win()
  end

  if neo_win and vim.api.nvim_win_is_valid(neo_win) then
    pcall(vim.api.nvim_win_set_width, neo_win, 30)
  end

  if editor_win and vim.api.nvim_win_is_valid(editor_win) then
    vim.api.nvim_set_current_win(editor_win)
  end

  open_bottom_terminal(dir, false)
end

local group = vim.api.nvim_create_augroup("IdeLayout", { clear = true })

vim.api.nvim_create_autocmd("VimEnter", {
  group = group,
  callback = function()
    -- Diferir un tick para que Neo-tree termine de interceptar `nvim .` si aplica.
    vim.schedule(setup_ide_layout)
  end,
})

-- Navegación fluida en modo terminal con los mismos atajos que los splits normales
vim.keymap.set("t", "<Esc><Esc>", [[<C-\><C-n>]], { desc = "Terminal: salir a modo normal", silent = true })
vim.keymap.set("t", "<C-h>", [[<C-\><C-n><C-w>h]], { desc = "Mover foco a la izquierda", silent = true })
vim.keymap.set("t", "<C-j>", [[<C-\><C-n><C-w>j]], { desc = "Mover foco hacia abajo", silent = true })
vim.keymap.set("t", "<C-k>", [[<C-\><C-n><C-w>k]], { desc = "Mover foco hacia arriba", silent = true })
vim.keymap.set("t", "<C-l>", [[<C-\><C-n><C-w>l]], { desc = "Mover foco a la derecha", silent = true })

vim.api.nvim_create_user_command("IdeTerminal", toggle_terminal, {
  desc = "Alternar panel inferior de terminal persistente",
})
vim.keymap.set("n", "<leader>tt", toggle_terminal, { desc = "Terminal: alternar panel inferior", silent = true })
