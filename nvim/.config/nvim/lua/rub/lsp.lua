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
  "clangd",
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

if vim.fn.executable("bash-language-server") == 1 then
  vim.lsp.enable("bashls")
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

      if client.name == "clangd" then
        for _, key in ipairs({ "<C-n>", "<C-p>" }) do
          vim.keymap.set("i", key, function()
            return vim.fn.pumvisible() == 1 and key or "<C-x><C-o>"
          end, {
            buffer = event.buf,
            expr = true,
            desc = "Trigger clangd completion or navigate suggestions",
          })
        end
      end
    end

    map("n", "gd", vim.lsp.buf.definition, "Go to definition")
    map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
    map("n", "gi", vim.lsp.buf.implementation, "Go to implementation")
    map("n", "gr", vim.lsp.buf.references, "Find references")
    map("n", "gy", vim.lsp.buf.type_definition, "Go to type definition")
    map("n", "K", vim.lsp.buf.hover, "Hover documentation")
    map({ "n", "i" }, "<C-k>", vim.lsp.buf.signature_help, "Signature help")
    map("n", "<leader>rn", vim.lsp.buf.rename, "Rename symbol")
    map("n", "<leader>ca", vim.lsp.buf.code_action, "Code action")
    map("n", "<leader>ds", vim.lsp.buf.document_symbol, "Document symbols")
    map("n", "<leader>ws", vim.lsp.buf.workspace_symbol, "Workspace symbols")
    map("n", "<leader>ci", vim.lsp.buf.incoming_calls, "Incoming calls")
    map("n", "<leader>co", vim.lsp.buf.outgoing_calls, "Outgoing calls")
    -- Keep the formatter (and its fallback) installed by a language module.
    local format_map = vim.api.nvim_buf_call(event.buf, function()
      return vim.fn.maparg("<leader>f", "n", false, true)
    end)
    if format_map.buffer ~= 1 then
      map("n", "<leader>f", function()
        vim.lsp.buf.format({ async = true })
      end, "Format file")
    end

    map("n", "<leader>e", vim.diagnostic.open_float, "Show diagnostic")
    map("n", "]d", vim.diagnostic.goto_next, "Next diagnostic")
    map("n", "[d", vim.diagnostic.goto_prev, "Previous diagnostic")
    map("n", "<leader>q", vim.diagnostic.setloclist, "Diagnostics list")
  end,
})
