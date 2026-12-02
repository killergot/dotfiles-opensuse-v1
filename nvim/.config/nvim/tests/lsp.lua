local config = vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2)))
vim.opt.runtimepath:prepend(config)
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, 'p')
vim.fn.writefile({ '{"typeCheckingMode":"basic"}' }, dir .. '/pyrightconfig.json')
vim.fn.writefile({ '[lint]', 'select=["F"]' }, dir .. '/ruff.toml')
vim.fn.writefile({ 'import os', 'value: int = "wrong"' }, dir .. '/main.py')
vim.lsp.enable({ 'pyright', 'ruff' })
vim.cmd('filetype on')
vim.cmd.edit(dir .. '/main.py')
local buf = vim.api.nvim_get_current_buf()
assert(vim.wait(20000, function()
  local sources = {}
  for _, d in ipairs(vim.diagnostic.get(buf)) do sources[d.source] = true end
  return sources.Pyright and sources.Ruff
end, 50), vim.inspect(vim.diagnostic.get(buf)))
local clients = vim.lsp.get_clients({ bufnr = buf })
assert(#clients == 2)
for _, client in ipairs(clients) do
  assert(client.config.root_dir == dir)
  if client.name == 'pyright' then
    assert(client.config.settings.python.pythonPath == require('rub.python_env').resolve({ root = dir }))
  end
  client:stop(true)
end
vim.fn.delete(dir, 'rf')
print('PASS real Pyright and Ruff LSP attach, common root/interpreter and both diagnostic sources')
vim.cmd('qa!')
