local M = {}

local yazi_specs = {
  { src = "https://github.com/nvim-lua/plenary.nvim", name = "plenary.nvim" },
  { src = "https://github.com/mikavilpas/yazi.nvim", name = "yazi.nvim" },
}

local dap_specs = {
  { src = "https://codeberg.org/mfussenegger/nvim-dap", name = "nvim-dap" },
  { src = "https://github.com/mfussenegger/nvim-dap-python", name = "nvim-dap-python" },
  { src = "https://github.com/nvim-neotest/nvim-nio", name = "nvim-nio" },
  { src = "https://github.com/rcarriga/nvim-dap-ui", name = "nvim-dap-ui" },
}

local context_specs = {
  { src = "https://github.com/nvim-treesitter/nvim-treesitter-context", name = "nvim-treesitter-context" },
}

local treesitter_specs = {
  { src = "https://github.com/nvim-treesitter/nvim-treesitter", name = "nvim-treesitter" },
}

local yazi_loaded = false
local dap_loaded = false
local context_loaded = false
local treesitter_loaded = false

function M.ensure_yazi()
  if yazi_loaded then
    return true
  end

  if not vim.pack then
    vim.notify("vim.pack is not available; yazi.nvim cannot be loaded", vim.log.levels.WARN)
    return false
  end

  local ok, err = pcall(vim.pack.add, yazi_specs, {
    confirm = false,
    load = true,
  })

  if not ok then
    vim.notify("yazi.nvim is not available: " .. tostring(err), vim.log.levels.WARN)
    return false
  end

  yazi_loaded = true
  return true
end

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

function M.ensure_context()
  if context_loaded then
    return true
  end

  if not vim.pack then
    vim.notify("vim.pack is not available; nvim-treesitter-context cannot be loaded", vim.log.levels.WARN)
    return false
  end

  local ok, err = pcall(vim.pack.add, context_specs, {
    confirm = false,
    load = true,
  })

  if not ok then
    vim.notify("nvim-treesitter-context is not available: " .. tostring(err), vim.log.levels.WARN)
    return false
  end

  context_loaded = true
  return true
end

function M.ensure_treesitter()
  if treesitter_loaded then
    return true
  end

  if not vim.pack then
    vim.notify("vim.pack is not available; nvim-treesitter cannot be loaded", vim.log.levels.WARN)
    return false
  end

  local ok, err = pcall(vim.pack.add, treesitter_specs, {
    confirm = false,
    load = true,
  })

  if not ok then
    vim.notify("nvim-treesitter is not available: " .. tostring(err), vim.log.levels.WARN)
    return false
  end

  treesitter_loaded = true
  return true
end

return M
