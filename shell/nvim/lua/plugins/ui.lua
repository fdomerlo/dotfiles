return {
  -- Íconos web
  {
    "nvim-tree/nvim-web-devicons",
    lazy = true,
  },

  -- Barra de estado inferior elegante
  {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      options = {
        theme = "auto",
        globalstatus = true,
        component_separators = { left = "|", right = "|" },
        section_separators = { left = "", right = "" },
        disabled_filetypes = {
          winbar = {
            "neo-tree",
            "Trouble",
            "qf",
            "help",
            "grug-far",
            "dap-repl",
            "dapui_console",
            "dapui_scopes",
            "dapui_breakpoints",
            "dapui_stacks",
            "dapui_watches",
          },
        },
      },
      sections = {
        lualine_a = { "mode" },
        lualine_b = { "branch", "diff", "diagnostics" },
        lualine_c = { { "filename", path = 1 } },
        lualine_x = { "encoding", "fileformat", "filetype" },
        lualine_y = { "progress" },
        lualine_z = { "location" },
      },
      winbar = {
        lualine_c = {
          {
            function()
              local ok, navic = pcall(require, "nvim-navic")
              return ok and navic.get_location() or ""
            end,
            cond = function()
              local ok, navic = pcall(require, "nvim-navic")
              return ok and navic.is_available()
            end,
          },
        },
      },
    },
  },

  -- Indicadores de Git en el gutter y revisión rápida de hunks
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      signs = {
        add = { text = "│" },
        change = { text = "│" },
        delete = { text = "_" },
        topdelete = { text = "‾" },
        changedelete = { text = "~" },
        untracked = { text = "┆" },
      },
      attach_to_untracked = true,
      watch_gitdir = {
        follow_files = true,
      },
      update_debounce = 100,
      on_attach = function(bufnr)
        local gs = require("gitsigns")
        local function map(mode, lhs, rhs, desc)
          vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = "Git: " .. desc })
        end

        -- Navegar entre cambios (hunks) respetando diff nativo
        map("n", "]c", function()
          if vim.wo.diff then
            vim.cmd.normal({ "]c", bang = true })
          else
            gs.nav_hunk("next")
          end
        end, "Próximo hunk")

        map("n", "[c", function()
          if vim.wo.diff then
            vim.cmd.normal({ "[c", bang = true })
          else
            gs.nav_hunk("prev")
          end
        end, "Hunk anterior")

        -- Revisar, aceptar (stage) o revertir (reset) hunks
        map("n", "<leader>hp", gs.preview_hunk_inline, "Preview inline del hunk")
        map("n", "<leader>hP", gs.preview_hunk, "Preview flotante del hunk")
        map("n", "<leader>hs", gs.stage_hunk, "Stage hunk (aceptar)")
        map("n", "<leader>hr", gs.reset_hunk, "Reset hunk (revertir)")
        map("v", "<leader>hs", function()
          gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
        end, "Stage selección (aceptar)")
        map("v", "<leader>hr", function()
          gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
        end, "Reset selección (revertir)")
        map("n", "<leader>hS", gs.stage_buffer, "Stage buffer completo")
        map("n", "<leader>hR", gs.reset_buffer, "Reset buffer completo")
        map("n", "<leader>hu", gs.undo_stage_hunk, "Deshacer stage hunk")
        map("n", "<leader>hd", function()
          gs.diffthis("HEAD")
        end, "Diff vertical contra HEAD")
        map("n", "<leader>hb", gs.blame_line, "Blame de la línea actual")
      end,
    },
  },

  -- Ayuda visual interactiva para atajos con Leader
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      preset = "helix",
      spec = {
        { "<leader>a", group = "Agente" },
        { "<leader>b", group = "Buffers" },
        { "<leader>c", group = "Código" },
        { "<leader>d", group = "Debug" },
        { "<leader>f", group = "Buscar" },
        { "<leader>g", group = "Git" },
        { "<leader>h", group = "Hunks" },
        { "<leader>p", group = "Sesión" },
        { "<leader>s", group = "Splits" },
        { "<leader>t", group = "Terminal" },
        { "<leader>x", group = "Diagnósticos" },
      },
    },
  },
}
