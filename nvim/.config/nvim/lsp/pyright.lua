return {
  cmd = { "pyright-langserver", "--stdio" },
  filetypes = { "python" },

  root_dir = require("rub.python_env").lsp_root,
  before_init = function(_, config)
    config.settings = config.settings or {}
    config.settings.python = config.settings.python or {}
    config.settings.python.pythonPath = require("rub.python_env").resolve({ root = config.root_dir })
  end,
  settings = {
    python = {
      analysis = {
        autoSearchPaths = true,
        useLibraryCodeForTypes = true,
        diagnosticMode = "openFilesOnly",
        typeCheckingMode = "basic",
      },
    },
  },
}
