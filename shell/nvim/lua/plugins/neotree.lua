return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    -- Carga inmediata para interceptar `nvim .` (hijack_netrw_behavior) en vez de abrir netrw
    lazy = false,
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-tree/nvim-web-devicons",
      "MunifTanjim/nui.nvim",
    },
    keys = {
      { "<leader>e", "<cmd>Neotree toggle<CR>", desc = "Explorador de archivos (Árbol)" },
      { "<C-b>", "<cmd>Neotree toggle<CR>", desc = "Alternar árbol lateral (estilo Zed)" },
      { "<leader>ag", "<cmd>Neotree toggle git_status<CR>", desc = "Panel de cambios Git" },
    },
    opts = {
      close_if_last_window = true,
      popup_border_style = "rounded",
      enable_git_status = true,
      enable_diagnostics = true,
      sources = { "filesystem", "buffers", "git_status" },
      source_selector = {
        winbar = true,
        statusline = false,
        sources = {
          { source = "filesystem", display_name = " Archivos " },
          { source = "buffers", display_name = " Buffers " },
          { source = "git_status", display_name = " Git " },
        },
      },
      filesystem = {
        hijack_netrw_behavior = "open_default",
        filtered_items = {
          visible = false,
          hide_dotfiles = false,
          hide_gitignored = false,
        },
        follow_current_file = {
          enabled = true,
        },
        use_libuv_file_watcher = true,
      },
      window = {
        position = "left",
        width = 30,
        mappings = {
          ["<space>"] = "none",
          ["<cr>"] = "open",
          ["o"] = "open",
          ["a"] = { "add", config = { show_path = "none" } },
          ["d"] = "delete",
          ["D"] = {
            function(state)
              local node = state.tree:get_node()
              if not node or not node.path then
                return
              end
              local dir = node.type == "directory" and node.path or vim.fn.fnamemodify(node.path, ":h")
              vim.fn.system({ "git", "-C", dir, "rev-parse", "--is-inside-work-tree" })
              if vim.v.shell_error ~= 0 then
                vim.notify("Diffview: esta ruta no pertenece a un repositorio Git.", vim.log.levels.WARN)
                return
              end
              if node.type == "directory" then
                vim.cmd("DiffviewOpen")
              else
                vim.cmd("DiffviewOpen -- " .. vim.fn.fnameescape(node.path))
              end
            end,
            desc = "Git: ver diff lado a lado (Diffview)",
          },
          ["r"] = "rename",
          ["c"] = "copy_to_clipboard",
          ["x"] = "cut_to_clipboard",
          ["p"] = "paste_from_clipboard",
          ["H"] = "toggle_hidden",
        },
      },
    },
  },
}
