local M = {}

function M.setup()
  -- openSUSE keeps language parsers outside Neovim's runtimepath.
  if #vim.api.nvim_get_runtime_file("parser/python.so", false) == 0 then
    local parser = "/usr/lib64/tree-sitter/libtree-sitter-python.so"
    if vim.uv.fs_stat(parser) then
      vim.treesitter.language.add("python", { path = parser })
    end
  end

  if require("rub.plugins").ensure_treesitter()
      and #vim.api.nvim_get_runtime_file("parser/bash.so", false) == 0 then
    require("nvim-treesitter").install({ "bash" })
  end

  if not require("rub.plugins").ensure_context() then
    return
  end

  require("treesitter-context").setup({
    mode = "topline",
    max_lines = 0,
    multiline_threshold = 1,
    on_attach = function(bufnr)
      local ft = vim.bo[bufnr].filetype
      return ft == "python" or ft == "sh"
    end,
  })
end

return M
