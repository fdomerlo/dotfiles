return {
  -- Gestor de LSPs, formateadores, linters y adaptadores DAP.
  -- Declarado como spec independiente para que :Mason funcione incluso si aún
  -- no se abrió ningún archivo (p. ej. al lanzar `nvim` vacío).
  {
    "williamboman/mason.nvim",
    cmd = { "Mason", "MasonInstall", "MasonUpdate", "MasonUninstall", "MasonUninstallAll", "MasonLog" },
    opts = {
      ui = {
        border = "rounded",
        icons = {
          package_installed = "✓",
          package_pending = "➜",
          package_uninstalled = "✗",
        },
      },
    },
  },

  -- Formateadores, linters y adaptadores DAP auto-instalados sin depender de Node
  -- (salvo prettierd, condicionado a npm).
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    dependencies = { "williamboman/mason.nvim" },
    event = "VeryLazy",
    cmd = { "MasonToolsInstall", "MasonToolsUpdate", "MasonToolsClean" },
    config = function()
      local ensure_tools = { "stylua", "shfmt", "ruff" }
      if vim.fn.executable("shellcheck") == 0 then
        table.insert(ensure_tools, "shellcheck")
      end
      if vim.fn.executable("npm") == 1 then
        table.insert(ensure_tools, "prettierd")
      end
      if vim.fn.executable("go") == 1 then
        table.insert(ensure_tools, "delve")
      end
      if vim.fn.executable("python3") == 1 then
        vim.fn.system({ "python3", "-c", "import venv, ensurepip" })
        if vim.v.shell_error == 0 then
          table.insert(ensure_tools, "debugpy")
        end
      end

      require("mason-tool-installer").setup({
        ensure_installed = ensure_tools,
        auto_update = false,
        run_on_start = true,
        start_delay = 3000,
      })
    end,
  },

  {
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile" },
    dependencies = {
      "williamboman/mason.nvim",
      "williamboman/mason-lspconfig.nvim",
      "hrsh7th/cmp-nvim-lsp",
    },
    config = function()
      local capabilities = vim.lsp.protocol.make_client_capabilities()
      local cmp_ok, cmp_nvim_lsp = pcall(require, "cmp_nvim_lsp")
      if cmp_ok then
        capabilities = cmp_nvim_lsp.default_capabilities(capabilities)
      end

      local function supports(client, method, bufnr)
        if not client then
          return false
        end
        if vim.fn.has("nvim-0.11") == 1 then
          return client:supports_method(method, bufnr)
        end
        return client.supports_method(method)
      end

      local on_attach = function(client, bufnr)
        local map = function(keys, func, desc, mode)
          vim.keymap.set(mode or "n", keys, func, { buffer = bufnr, desc = "LSP: " .. desc })
        end

        map("gd", vim.lsp.buf.definition, "Ir a definición")
        map("gr", vim.lsp.buf.references, "Listar referencias")
        map("gI", vim.lsp.buf.implementation, "Ir a implementación")
        map("K", vim.lsp.buf.hover, "Mostrar documentación flotante")
        map("gK", vim.lsp.buf.signature_help, "Ayuda de firma")
        map("<C-k>", vim.lsp.buf.signature_help, "Ayuda de firma", "i")
        map("<leader>rn", vim.lsp.buf.rename, "Renombrar símbolo")
        map("<leader>ca", vim.lsp.buf.code_action, "Acción de código")
        -- gl / <leader>cd para no pisar <leader>e (Neo-tree)
        map("gl", vim.diagnostic.open_float, "Mostrar diagnóstico")
        map("<leader>cd", vim.diagnostic.open_float, "Mostrar diagnóstico")
        if vim.lsp.inlay_hint and supports(client, "textDocument/inlayHint", bufnr) then
          pcall(vim.lsp.inlay_hint.enable, true, { bufnr = bufnr })
          map("<leader>ci", function()
            local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr })
            vim.lsp.inlay_hint.enable(not enabled, { bufnr = bufnr })
          end, "Alternar inlay hints")
        end
        map("[d", function()
          if vim.diagnostic.jump then
            vim.diagnostic.jump({ count = -1, float = true })
          else
            vim.diagnostic.goto_prev()
          end
        end, "Diagnóstico anterior")
        map("]d", function()
          if vim.diagnostic.jump then
            vim.diagnostic.jump({ count = 1, float = true })
          else
            vim.diagnostic.goto_next()
          end
        end, "Siguiente diagnóstico")
      end

      -- Autocomando global de LspAttach para asegurar atajos y utilidades en cualquier LSP
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("UserLspConfig", { clear = true }),
        callback = function(ev)
          local client = ev.data and ev.data.client_id and vim.lsp.get_client_by_id(ev.data.client_id) or nil
          on_attach(client, ev.buf)
        end,
      })

      local lspconfig = require("lspconfig")
      local mason_lspconfig = require("mason-lspconfig")

      local ensure_installed = { "lua_ls", "bashls", "marksman", "taplo" }
      if vim.fn.executable("npm") == 1 then
        vim.list_extend(ensure_installed, { "jsonls", "yamlls", "ts_ls", "pyright" })
      end
      if vim.fn.executable("go") == 1 then
        table.insert(ensure_installed, "gopls")
      end

      mason_lspconfig.setup({
        -- LSPs instalados según los runtimes disponibles en la estación
        ensure_installed = ensure_installed,
        automatic_installation = true,
      })

      -- En Neovim 0.11+ se utiliza la API nativa vim.lsp.config
      if vim.lsp.config then
        vim.lsp.config("*", {
          capabilities = capabilities,
        })
        vim.lsp.config("lua_ls", {
          settings = {
            Lua = {
              diagnostics = {
                globals = { "vim" },
              },
              workspace = {
                checkThirdParty = false,
              },
            },
          },
        })
      end

      -- Compatibilidad con mason-lspconfig v1 (setup_handlers) si estuviera presente
      if type(mason_lspconfig.setup_handlers) == "function" then
        mason_lspconfig.setup_handlers({
          function(server_name)
            lspconfig[server_name].setup({
              capabilities = capabilities,
              on_attach = on_attach,
            })
          end,
          ["lua_ls"] = function()
            lspconfig.lua_ls.setup({
              capabilities = capabilities,
              on_attach = on_attach,
              settings = {
                Lua = {
                  diagnostics = {
                    globals = { "vim" },
                  },
                  workspace = {
                    checkThirdParty = false,
                  },
                },
              },
            })
          end,
        })
      elseif not vim.lsp.config then
        -- Fallback para versiones previas sin vim.lsp.config ni setup_handlers
        lspconfig.lua_ls.setup({
          capabilities = capabilities,
          on_attach = on_attach,
          settings = {
            Lua = {
              diagnostics = {
                globals = { "vim" },
              },
              workspace = {
                checkThirdParty = false,
              },
            },
          },
        })
        lspconfig.bashls.setup({
          capabilities = capabilities,
          on_attach = on_attach,
        })
      end
    end,
  },
}
