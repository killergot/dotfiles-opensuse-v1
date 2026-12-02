return {
  cmd = vim.list_extend(require("rub.python_env").ruff(), { "server" }),
  filetypes = { "python" },
  root_dir = require("rub.python_env").lsp_root,
}
