-- One project/interpreter policy shared by actions and language servers.
local M = {}
M.markers = { 'pyrightconfig.json', 'pyproject.toml', 'pytest.ini', 'tox.ini', 'setup.cfg', 'setup.py', 'requirements.txt', 'Pipfile', '.git' }
function M.root(file)
  local dir = vim.fs.dirname(file)
  local tasks = vim.fs.find('.nvim/tasks.json', { path = dir, upward = true })[1]
  if tasks then return vim.fs.dirname(vim.fs.dirname(tasks)) end
  local marker = vim.fs.find(M.markers, { path = dir, upward = true })[1]
  return marker and vim.fs.dirname(marker) or dir
end
function M.command(ctx)
  if vim.fn.executable('uv') == 1 and vim.fn.filereadable(ctx.root .. '/pyproject.toml') == 1 then
    return { 'uv', 'run', 'python' }
  end
  for _, env in ipairs({ ctx.root .. '/.venv', vim.env.VIRTUAL_ENV or '', vim.env.CONDA_PREFIX or '' }) do
    if env ~= '' and vim.fn.executable(env .. '/bin/python') == 1 then return { env .. '/bin/python' } end
  end
  return { vim.fn.exepath('python3') ~= '' and vim.fn.exepath('python3') or 'python' }
end
function M.resolve(ctx)
  local cmd = vim.list_extend(M.command(ctx), { '-c', 'import sys; print(sys.executable)' })
  local result = vim.system(cmd, { cwd = ctx.root, text = true }):wait(15000)
  assert(result.code == 0, 'Cannot resolve project Python: ' .. (result.stderr or ''))
  local path = vim.trim(result.stdout)
  assert(vim.fn.executable(path) == 1, 'Invalid project Python: ' .. path)
  -- uv may spell the same venv interpreter python or python3 on successive runs.
  -- Keep the venv path (realpath alone would incorrectly select the system Python).
  local preferred = vim.fs.dirname(path) .. '/python'
  if vim.fn.executable(preferred) == 1 and vim.uv.fs_realpath(preferred) == vim.uv.fs_realpath(path) then
    return preferred
  end
  return path
end
function M.lsp_root(buf, on_dir)
  local file = vim.api.nvim_buf_get_name(buf)
  if file ~= '' then on_dir(M.root(file)) end
end
-- One managed Ruff version for LSP, lint and formatting, independent of project deps.
function M.ruff()
  local path = vim.fn.exepath('ruff')
  if path == '' then path = vim.env.HOME .. '/.local/bin/ruff' end
  assert(vim.fn.executable(path) == 1, 'Ruff missing: run uv tool install ruff')
  return { path }
end
return M
