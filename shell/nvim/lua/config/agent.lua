-- ==============================================================================
-- Revisión de cambios hechos por agentes CLI (agy, opencode)
-- ==============================================================================
-- Provee :AgentDiff (<leader>ad) para listar en quickfix todos los archivos
-- modificados, staged o untracked del repositorio Git actual sin depender de
-- plugins externos.

local function git_root()
  local buf_dir = vim.fn.expand("%:p:h")
  local cwd = (buf_dir ~= "" and vim.fn.isdirectory(buf_dir) == 1) and buf_dir or vim.fn.getcwd()
  local out = vim.fn.systemlist({ "git", "-C", cwd, "rev-parse", "--show-toplevel" })
  if vim.v.shell_error ~= 0 or not out[1] or out[1] == "" then
    return nil
  end
  return out[1]
end

local function parse_porcelain_z(raw)
  local entries = {}
  local tokens = vim.split(raw, "\0", { plain = true, trimempty = true })
  local i = 1
  while i <= #tokens do
    local tok = tokens[i]
    if #tok >= 4 then
      local status = tok:sub(1, 2)
      local path = tok:sub(4)
      -- En renombres/copias (-z), git emite la ruta original como token siguiente.
      local x, y = status:sub(1, 1), status:sub(2, 2)
      if (x == "R" or x == "C" or y == "R" or y == "C") and i + 1 <= #tokens then
        i = i + 1
      end
      table.insert(entries, { status = status, path = path })
    end
    i = i + 1
  end
  return entries
end

local function get_git_entries(root)
  if vim.system then
    local res = vim.system({ "git", "-C", root, "status", "--porcelain", "-z", "-uall" }, { text = false }):wait()
    if res.code ~= 0 then
      return nil
    end
    return parse_porcelain_z(res.stdout or "")
  end

  local lines = vim.fn.systemlist({ "git", "-C", root, "status", "--porcelain", "-uall" })
  if vim.v.shell_error ~= 0 then
    return nil
  end
  local entries = {}
  for _, line in ipairs(lines) do
    if #line >= 4 then
      local status = line:sub(1, 2)
      local path = line:sub(4)
      local arrow = path:find(" -> ", 1, true)
      if arrow then
        path = path:sub(arrow + 4)
      end
      table.insert(entries, { status = status, path = path })
    end
  end
  return entries
end

local function agent_diff()
  local root = git_root()
  if not root then
    vim.notify("AgentDiff: el directorio actual no pertenece a un repositorio Git.", vim.log.levels.WARN)
    return
  end

  local entries = get_git_entries(root)
  if not entries then
    vim.notify("AgentDiff: error al ejecutar git status.", vim.log.levels.ERROR)
    return
  end

  if #entries == 0 then
    vim.fn.setqflist({}, "r", { title = "AgentDiff (0 archivos)", items = {} })
    vim.cmd("cclose")
    vim.notify("AgentDiff: sin cambios pendientes en Git.", vim.log.levels.INFO)
    return
  end

  local items = {}
  for _, entry in ipairs(entries) do
    local code = entry.status:gsub("^%s+", ""):gsub("%s+$", "")
    local fullpath = root .. "/" .. entry.path
    local text = string.format("[%s] %s", code, entry.path)
    if code:find("D", 1, true) and vim.fn.filereadable(fullpath) == 0 then
      text = text .. " (eliminado)"
    end
    table.insert(items, {
      filename = fullpath,
      lnum = 1,
      col = 1,
      text = text,
    })
  end

  vim.fn.setqflist({}, " ", {
    title = string.format("AgentDiff (%d archivos)", #items),
    items = items,
  })
  vim.cmd("copen")
end

vim.api.nvim_create_user_command("AgentDiff", agent_diff, {
  desc = "Listar archivos modificados/untracked en quickfix para revisar cambios del agente",
})

vim.keymap.set("n", "<leader>ad", "<cmd>AgentDiff<CR>", { desc = "Auditar cambios del agente (quickfix)" })
vim.keymap.set("n", "]q", "<cmd>cnext<CR>", { desc = "Siguiente archivo en quickfix", silent = true })
vim.keymap.set("n", "[q", "<cmd>cprevious<CR>", { desc = "Archivo anterior en quickfix", silent = true })
