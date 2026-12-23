-- ==============================================================================
-- Depuración interactiva (DAP) para Go y Python
-- ==============================================================================
-- Carga diferida: no suma tiempo de arranque hasta usar un atajo de depuración.

local function find_debugpy_python()
  local mason_py = vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv/bin/python"
  if vim.fn.executable(mason_py) == 1 then
    return mason_py
  end

  local candidates = {}
  if vim.env.VIRTUAL_ENV and vim.env.VIRTUAL_ENV ~= "" then
    table.insert(candidates, vim.env.VIRTUAL_ENV .. "/bin/python")
  end
  local cwd_venv = vim.fn.getcwd() .. "/.venv/bin/python"
  if vim.fn.executable(cwd_venv) == 1 then
    table.insert(candidates, cwd_venv)
  end

  for _, py in ipairs(candidates) do
    if vim.fn.executable(py) == 1 then
      vim.fn.system({ py, "-c", "import debugpy" })
      if vim.v.shell_error == 0 then
        return py
      end
    end
  end

  return nil
end

return {
  {
    "mfussenegger/nvim-dap",
    dependencies = {
      {
        "rcarriga/nvim-dap-ui",
        dependencies = { "nvim-neotest/nvim-nio" },
        opts = {},
      },
      "mfussenegger/nvim-dap-python",
      "leoluz/nvim-dap-go",
    },
    keys = {
      {
        "<F5>",
        function()
          require("dap").continue()
        end,
        desc = "Debug: continuar / iniciar",
      },
      {
        "<F10>",
        function()
          require("dap").step_over()
        end,
        desc = "Debug: step over",
      },
      {
        "<F11>",
        function()
          require("dap").step_into()
        end,
        desc = "Debug: step into",
      },
      {
        "<F12>",
        function()
          require("dap").step_out()
        end,
        desc = "Debug: step out",
      },
      {
        "<leader>db",
        function()
          require("dap").toggle_breakpoint()
        end,
        desc = "Debug: alternar breakpoint",
      },
      {
        "<leader>dB",
        function()
          require("dap").set_breakpoint(vim.fn.input("Condición del breakpoint: "))
        end,
        desc = "Debug: breakpoint condicional",
      },
      {
        "<leader>dc",
        function()
          require("dap").continue()
        end,
        desc = "Debug: continuar / iniciar",
      },
      {
        "<leader>di",
        function()
          require("dap").step_into()
        end,
        desc = "Debug: step into",
      },
      {
        "<leader>do",
        function()
          require("dap").step_over()
        end,
        desc = "Debug: step over",
      },
      {
        "<leader>dO",
        function()
          require("dap").step_out()
        end,
        desc = "Debug: step out",
      },
      {
        "<leader>dt",
        function()
          require("dap").terminate()
        end,
        desc = "Debug: terminar sesión",
      },
      {
        "<leader>dr",
        function()
          require("dap").repl.toggle()
        end,
        desc = "Debug: alternar REPL",
      },
      {
        "<leader>du",
        function()
          require("dapui").toggle()
        end,
        desc = "Debug: alternar panel UI",
      },
      {
        "<leader>de",
        function()
          require("dapui").eval()
        end,
        mode = { "n", "v" },
        desc = "Debug: evaluar expresión",
      },
    },
    config = function()
      local dap = require("dap")
      local dapui = require("dapui")

      dap.listeners.before.attach.dapui_config = function()
        dapui.open()
      end
      dap.listeners.before.launch.dapui_config = function()
        dapui.open()
      end
      dap.listeners.before.event_terminated.dapui_config = function()
        dapui.close()
      end
      dap.listeners.before.event_exited.dapui_config = function()
        dapui.close()
      end

      -- Go (delve se instala vía Mason si go está disponible)
      local go_ok, dap_go = pcall(require, "dap-go")
      if go_ok then
        dap_go.setup()
      end

      -- Python: prioriza debugpy de Mason o del entorno virtual del proyecto (.venv / uv)
      local py_ok, dap_py = pcall(require, "dap-python")
      if py_ok then
        local debugpy_py = find_debugpy_python()
        if debugpy_py then
          dap_py.setup(debugpy_py)
        else
          vim.notify(
            "DAP Python: no se encontró debugpy. Usá `uv add --dev debugpy` en el proyecto o instalá `python3-venv` + `:MasonInstall debugpy`.",
            vim.log.levels.INFO
          )
        end
      end
    end,
  },
}
