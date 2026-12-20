-- ==============================================================================
-- Formateo (conform.nvim) y linting (nvim-lint) ligeros
-- ==============================================================================

return {
  {
    "stevearc/conform.nvim",
    event = { "BufWritePre" },
    cmd = { "ConformInfo" },
    keys = {
      {
        "<leader>cf",
        function()
          require("conform").format({ async = true, lsp_format = "fallback" })
        end,
        mode = { "n", "v" },
        desc = "Código: formatear buffer/selección",
      },
    },
    opts = {
      notify_on_error = false,
      -- Al guardar solo aplica formateadores externos instalados (evita diffs ruidosos de LSP)
      format_on_save = {
        timeout_ms = 800,
        lsp_format = "never",
      },
      formatters_by_ft = {
        lua = { "stylua" },
        sh = { "shfmt" },
        bash = { "shfmt" },
        python = { "ruff_format", "black", stop_after_first = true },
        javascript = { "prettierd", "prettier", stop_after_first = true },
        typescript = { "prettierd", "prettier", stop_after_first = true },
        javascriptreact = { "prettierd", "prettier", stop_after_first = true },
        typescriptreact = { "prettierd", "prettier", stop_after_first = true },
        json = { "prettierd", "prettier", stop_after_first = true },
        yaml = { "prettierd", "prettier", stop_after_first = true },
        markdown = { "prettierd", "prettier", stop_after_first = true },
        css = { "prettierd", "prettier", stop_after_first = true },
        html = { "prettierd", "prettier", stop_after_first = true },
        go = { "gofmt" },
      },
    },
  },

  {
    "mfussenegger/nvim-lint",
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      local lint = require("lint")
      local linters = {}
      if vim.fn.executable("shellcheck") == 1 then
        linters.sh = { "shellcheck" }
        linters.bash = { "shellcheck" }
      end
      lint.linters_by_ft = linters

      local grp = vim.api.nvim_create_augroup("UserLint", { clear = true })
      vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "InsertLeave" }, {
        group = grp,
        callback = function()
          if vim.bo.modifiable and vim.bo.buftype == "" and linters[vim.bo.filetype] then
            lint.try_lint()
          end
        end,
      })
    end,
  },
}
