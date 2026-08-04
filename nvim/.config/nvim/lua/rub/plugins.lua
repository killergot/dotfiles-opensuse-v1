if not vim.pack then
  return
end

local ok, err = pcall(vim.pack.add, {
  { src = "https://codeberg.org/mfussenegger/nvim-dap", name = "nvim-dap" },
  { src = "https://github.com/mfussenegger/nvim-dap-python", name = "nvim-dap-python" },
  { src = "https://github.com/nvim-neotest/nvim-nio", name = "nvim-nio" },
  { src = "https://github.com/rcarriga/nvim-dap-ui", name = "nvim-dap-ui" },
}, {
  confirm = false,
  load = true,
})

if not ok then
  vim.schedule(function()
    vim.notify("DAP plugins are not available: " .. tostring(err), vim.log.levels.WARN)
  end)
end
