vim.diagnostic.config({
  virtual_text = true,
  signs = true,
  underline = true,
  update_in_insert = false,
  severity_sort = true,
  float = {
    border = "rounded",
    source = true,
  },
})

vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  pattern = {
    "compose.yml",
    "compose.yaml",
    "docker-compose*.yml",
    "docker-compose*.yaml",
  },
  callback = function(event)
    vim.bo[event.buf].filetype = "yaml.docker-compose"
  end,
})

for _, server in ipairs({
  "pyright",
  "ruff",
  "dockerls",
  "docker_compose_language_service",
  "rust_analyzer",
  "ts_ls",
  "vue_ls",
  "gopls",
  "lua_ls",
}) do
  vim.lsp.enable(server)
end

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)

    local map = function(mode, keys, action, desc)
      vim.keymap.set(mode, keys, action, {
        buffer = event.buf,
        desc = desc,
      })
    end

    if client and client:supports_method("textDocument/completion") then
      vim.lsp.completion.enable(true, client.id, event.buf, {
        autotrigger = true,
      })

      map("i", "<C-Space>", function()
        vim.lsp.completion.get()
      end, "Trigger completion")
    end

    map("n", "gd", vim.lsp.buf.definition, "Go to definition")
    map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
    map("n", "gi", vim.lsp.buf.implementation, "Go to implementation")
    map("n", "gr", vim.lsp.buf.references, "Find references")
    map("n", "K", vim.lsp.buf.hover, "Hover documentation")
    map("n", "<leader>rn", vim.lsp.buf.rename, "Rename symbol")
    map("n", "<leader>ca", vim.lsp.buf.code_action, "Code action")
    map("n", "<leader>ds", vim.lsp.buf.document_symbol, "Document symbols")
    map("n", "<leader>f", function()
      vim.lsp.buf.format({ async = true })
    end, "Format file")

    map("n", "<leader>e", vim.diagnostic.open_float, "Show diagnostic")
    map("n", "]d", vim.diagnostic.goto_next, "Next diagnostic")
    map("n", "[d", vim.diagnostic.goto_prev, "Previous diagnostic")
    map("n", "<leader>q", vim.diagnostic.setloclist, "Diagnostics list")
  end,
})
