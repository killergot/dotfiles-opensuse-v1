local M = {}

local dap_specs = {
  { src = "https://codeberg.org/mfussenegger/nvim-dap", name = "nvim-dap" },
  { src = "https://github.com/mfussenegger/nvim-dap-python", name = "nvim-dap-python" },
  { src = "https://github.com/nvim-neotest/nvim-nio", name = "nvim-nio" },
  { src = "https://github.com/rcarriga/nvim-dap-ui", name = "nvim-dap-ui" },
}

local dap_loaded = false

function M.ensure_dap()
  if dap_loaded then
    return true
  end

  if not vim.pack then
    vim.notify("vim.pack is not available; DAP plugins cannot be loaded", vim.log.levels.WARN)
    return false
  end

  local ok, err = pcall(vim.pack.add, dap_specs, {
    confirm = false,
    load = true,
  })

  if not ok then
    vim.notify("DAP plugins are not available: " .. tostring(err), vim.log.levels.WARN)
    return false
  end

  dap_loaded = true
  return true
end

return M
