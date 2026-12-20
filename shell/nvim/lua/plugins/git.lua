-- ==============================================================================
-- Flujo Git completo dentro de Neovim (reemplaza panel Git de Zed y lazygit)
-- ==============================================================================

return {
  -- Diff lado a lado de todo el repositorio e historial por archivo
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory", "DiffviewRefresh" },
    dependencies = { "nvim-tree/nvim-web-devicons" },
    keys = {
      { "<leader>gd", "<cmd>DiffviewOpen<CR>", desc = "Git: diff del repo (lado a lado)" },
      { "<leader>gc", "<cmd>DiffviewClose<CR>", desc = "Git: cerrar Diffview" },
      { "<leader>gh", "<cmd>DiffviewFileHistory %<CR>", desc = "Git: historial del archivo" },
      { "<leader>gH", "<cmd>DiffviewFileHistory<CR>", desc = "Git: historial del repo" },
    },
    opts = {
      enhanced_diff_hl = true,
      view = {
        default = {
          layout = "diff2_horizontal",
        },
        merge_tool = {
          layout = "diff3_mixed",
        },
      },
    },
  },

  -- Interfaz Git tipo Magit: stage, commit, amend, branch, rebase, push/pull
  {
    "NeogitOrg/neogit",
    cmd = "Neogit",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "sindrets/diffview.nvim",
      "nvim-telescope/telescope.nvim",
    },
    keys = {
      { "<leader>gg", "<cmd>Neogit<CR>", desc = "Git: abrir Neogit" },
    },
    opts = {
      integrations = {
        diffview = true,
        telescope = true,
      },
    },
  },
}
