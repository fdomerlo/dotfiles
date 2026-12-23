-- ==============================================================================
-- Paneles tipo IDE (diagnósticos, símbolos/outline y quickfix)
-- ==============================================================================

return {
  {
    "folke/trouble.nvim",
    cmd = "Trouble",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {},
    keys = {
      { "<leader>xx", "<cmd>Trouble diagnostics toggle<CR>", desc = "Diagnósticos (proyecto)" },
      { "<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<CR>", desc = "Diagnósticos (buffer)" },
      { "<leader>xs", "<cmd>Trouble symbols toggle focus=false<CR>", desc = "Símbolos / outline" },
      { "<leader>xq", "<cmd>Trouble qflist toggle<CR>", desc = "Quickfix (Trouble)" },
      { "<leader>xl", "<cmd>Trouble loclist toggle<CR>", desc = "Location list (Trouble)" },
    },
  },

  -- Edición estructural de delimitadores (ys, cs, ds) sin dependencias externas
  {
    "kylechui/nvim-surround",
    version = "*",
    event = "VeryLazy",
    opts = {},
  },

  -- Persistencia de sesiones por proyecto/directorio
  {
    "folke/persistence.nvim",
    event = "BufReadPre",
    opts = {},
    keys = {
      {
        "<leader>pr",
        function()
          require("persistence").load()
        end,
        desc = "Restaurar sesión del proyecto",
      },
      {
        "<leader>pS",
        function()
          require("persistence").select()
        end,
        desc = "Seleccionar sesión guardada",
      },
      {
        "<leader>pl",
        function()
          require("persistence").load({ last = true })
        end,
        desc = "Restaurar última sesión",
      },
      {
        "<leader>pd",
        function()
          require("persistence").stop()
        end,
        desc = "No guardar esta sesión al salir",
      },
    },
  },

  -- Buscar y reemplazar multi-archivo interactivo (usa ripgrep)
  {
    "MagicDuck/grug-far.nvim",
    cmd = { "GrugFar", "GrugFarWithin" },
    opts = {
      headerMaxWidth = 80,
    },
    keys = {
      {
        "<leader>fR",
        function()
          require("grug-far").open()
        end,
        mode = "n",
        desc = "Buscar y reemplazar (proyecto)",
      },
      {
        "<leader>fR",
        function()
          require("grug-far").with_visual_selection()
        end,
        mode = "v",
        desc = "Buscar y reemplazar (selección)",
      },
    },
  },

  -- Breadcrumbs contextuales vía LSP (sin depender de treesitter ni Node)
  {
    "SmiteshP/nvim-navic",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      lsp = {
        auto_attach = true,
      },
      highlight = false,
      separator = " › ",
      depth_limit = 5,
      safe_output = true,
    },
  },

  -- Resaltado y búsqueda de TODO / FIXME / HACK / NOTE (usa ripgrep)
  {
    "folke/todo-comments.nvim",
    event = { "BufReadPost", "BufNewFile" },
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = {},
    keys = {
      {
        "]t",
        function()
          require("todo-comments").jump_next()
        end,
        desc = "Siguiente TODO/FIXME",
      },
      {
        "[t",
        function()
          require("todo-comments").jump_prev()
        end,
        desc = "TODO/FIXME anterior",
      },
      { "<leader>xt", "<cmd>Trouble todo toggle<CR>", desc = "TODOs (Trouble)" },
      { "<leader>ft", "<cmd>TodoTelescope<CR>", desc = "Buscar TODOs" },
    },
  },
}
