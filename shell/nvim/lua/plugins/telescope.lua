return {
  {
    "nvim-telescope/telescope.nvim",
    cmd = "Telescope",
    dependencies = {
      "nvim-lua/plenary.nvim",
      {
        "nvim-telescope/telescope-fzf-native.nvim",
        build = "make",
        cond = function()
          return vim.fn.executable("make") == 1 and vim.fn.executable("gcc") == 1
        end,
      },
      {
        "nvim-telescope/telescope-ui-select.nvim",
        init = function()
          -- Intercepta vim.ui.select de forma diferida para que <leader>ca use Telescope
          -- incluso antes de abrir :Telescope manualmente.
          local orig_select = vim.ui.select
          vim.ui.select = function(...)
            vim.ui.select = orig_select
            local ok_tel, telescope = pcall(require, "telescope")
            if ok_tel then
              pcall(telescope.load_extension, "ui-select")
            end
            return vim.ui.select(...)
          end
        end,
      },
    },
    keys = {
      { "<leader>ff", "<cmd>Telescope find_files<CR>", desc = "Buscar archivos" },
      { "<leader>fg", "<cmd>Telescope live_grep<CR>", desc = "Buscar texto (grep)" },
      { "<leader>fb", "<cmd>Telescope buffers<CR>", desc = "Listar buffers abiertos" },
      { "<leader>fh", "<cmd>Telescope help_tags<CR>", desc = "Buscar ayuda" },
      { "<leader>fr", "<cmd>Telescope oldfiles<CR>", desc = "Archivos recientes" },
      { "<leader>fs", "<cmd>Telescope lsp_document_symbols<CR>", desc = "Símbolos del archivo" },
      { "<leader>fS", "<cmd>Telescope lsp_dynamic_workspace_symbols<CR>", desc = "Símbolos del proyecto" },
      { "<leader>as", "<cmd>Telescope git_status<CR>", desc = "Cambios Git del agente (preview)" },
    },
    config = function()
      local telescope = require("telescope")
      local themes_ok, themes = pcall(require, "telescope.themes")
      local extensions = {}
      if themes_ok then
        extensions["ui-select"] = { themes.get_dropdown({}) }
      end

      telescope.setup({
        defaults = {
          prompt_prefix = "   ",
          selection_caret = "  ",
          entry_prefix = "  ",
          sorting_strategy = "ascending",
          layout_config = {
            horizontal = {
              prompt_position = "top",
              preview_width = 0.55,
            },
          },
          file_ignore_patterns = { "node_modules", ".git/", "__pycache__" },
        },
        extensions = extensions,
      })

      pcall(telescope.load_extension, "fzf")
      pcall(telescope.load_extension, "ui-select")
    end,
  },
}
