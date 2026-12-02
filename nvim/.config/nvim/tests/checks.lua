local config = vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2)))
local base = vim.fn.tempname() .. " checks ' spaces"
vim.env.XDG_STATE_HOME = base .. '/state'
vim.opt.runtimepath:prepend(config)
require('rub.core.options')
require('rub.python')
require('rub.c_cpp').setup()
require('rub.rust').setup()
local A, R, E = require('rub.actions'), require('rub.results'), require('rub.python_env')
local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p'); vim.fn.writefile(lines, path)
end
local function open(path, ft)
  vim.cmd('enew!'); vim.cmd.edit(vim.fn.fnameescape(path)); vim.bo.filetype = ft
  return vim.api.nvim_get_current_buf()
end
local function run(action, buf)
  local source_win = vim.api.nvim_get_current_win()
  A.invoke(action, buf)
  assert(vim.wait(30000, function() return next(R.running) == nil end, 20), 'Check timed out')
  assert(vim.api.nvim_get_current_win() == source_win, 'Check stole window focus')
  local qf = vim.fn.getqflist({ items = 0, context = 0 })
  assert(type(qf.context) == 'table' and qf.context.output, 'No result produced')
  return qf
end
local py = base .. '/python'
write(py .. '/pyrightconfig.json', { '{"typeCheckingMode":"basic","include":["main.py"]}' })
write(py .. '/ruff.toml', { '[lint]', 'select=["F"]' })
write(py .. '/main.py', { 'import os', 'value: int = "wrong"' })
local buf = open(py .. '/main.py', 'python')
local qf = run('check', buf)
assert(qf.context.exit_code == 1 and #qf.items > 0, qf.context.output)
assert(qf.items[1].lnum == 2 and vim.api.nvim_buf_get_name(qf.items[1].bufnr) == py .. '/main.py')
qf = run('lint', buf)
assert(qf.context.exit_code == 1 and qf.items[1].text:find('F401', 1, true), qf.context.output)
assert(qf.items[1].lnum == 1)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { 'value: int = 42' })
qf = run('check', buf)
assert(qf.context.exit_code == 0 and #qf.items == 0, qf.context.output)
print('PASS real Pyright type errors, Ruff lint, save and stale-result clearing')

local c = base .. '/c'
write(c .. '/Makefile', { 'all:', '\tcc -fsyntax-only main.c' })
write(c .. '/main.c', { 'int main(void) { missing(); }' })
buf = open(c .. '/main.c', 'c')
local cwd = vim.fn.getcwd()
qf = run('check', buf)
assert(#qf.items > 0 and vim.api.nvim_buf_get_name(qf.items[1].bufnr) == c .. '/main.c', vim.inspect(qf))
assert(vim.fn.getcwd() == cwd)
print('PASS real Make/compiler diagnostics and relative paths')

local rust = base .. '/rust'
write(rust .. '/Cargo.toml', { '[package]', 'name="check_fixture"', 'version="0.1.0"', 'edition="2021"',
  '[features]', 'broken=[]' })
write(rust .. '/src/main.rs', { '#[cfg(feature="broken")] compile_error!("must stay disabled");',
  'fn main() { let value: u32 = "wrong"; }' })
buf = open(rust .. '/src/main.rs', 'rust')
qf = run('check', buf)
assert(qf.context.exit_code ~= 0 and #qf.items > 0, qf.context.output)
assert(qf.items[1].lnum == 2 and qf.items[1].text:find('E0308', 1, true))
vim.api.nvim_buf_set_lines(buf, 1, 2, false, { 'fn main() {}' })
qf = run('check', buf)
assert(qf.context.exit_code == 0 and #qf.items == 0, qf.context.output)
assert(dofile(config .. '/lsp/rust_analyzer.lua').settings['rust-analyzer'].cargo.allFeatures == false)
print('PASS real Cargo structured diagnostics and default features')

-- One interpreter and root policy; no accidental parent .venv search.
local active, conda = vim.env.VIRTUAL_ENV, vim.env.CONDA_PREFIX
vim.env.VIRTUAL_ENV, vim.env.CONDA_PREFIX = nil, nil
local venv = base .. '/env/.venv'
assert(vim.system({ 'python3', '-m', 'venv', '--without-pip', venv }):wait().code == 0)
write(base .. '/env/.git/HEAD', { 'fixture' })
write(base .. '/env/pkg/main.py', { 'pass' })
assert(E.root(base .. '/env/pkg/main.py') == base .. '/env')
assert(E.resolve({ root = base .. '/env' }) == venv .. '/bin/python')
write(base .. '/env/pkg/pyrightconfig.json', { '{}' })
assert(E.root(base .. '/env/pkg/main.py') == base .. '/env/pkg')
assert(E.command({ root = base .. '/env/pkg' })[1] ~= venv .. '/bin/python')
vim.fn.mkdir(base .. '/other', 'p')
vim.env.VIRTUAL_ENV = base .. '/env/.venv'
assert(E.resolve({ root = base .. '/other' }) == venv .. '/bin/python')
vim.env.VIRTUAL_ENV, vim.env.CONDA_PREFIX = active, conda
local uv = base .. '/uv'
write(uv .. '/pyproject.toml', { '[project]', 'name="env-fixture"', 'version="0.1.0"', 'requires-python=">=3.11"' })
local interpreter = E.resolve({ root = uv })
assert(interpreter == uv .. '/.venv/bin/python', interpreter)
local lsp = dofile(config .. '/lsp/pyright.lua')
local cfg = { root_dir = uv, settings = {} }
lsp.before_init({}, cfg)
assert(cfg.settings.python.pythonPath == interpreter, vim.inspect({cfg.settings.python.pythonPath, interpreter}))
assert(vim.deep_equal(require('rub.lang.python').python({ root = uv }), E.command({ root = uv })))
print('PASS shared project roots, .venv/active/uv interpreter and Pyright selection')

-- Missing tools / unparseable failures must remain visible, with full output.
local ctx = { root = base, ft = 'c', result_action = 'check' }
local cleaned = false
R.start(ctx, { argv = { '/nonexistent/check-tool' }, cleanup = function() cleaned = true end }, 'missing')
assert(cleaned and next(R.running) == nil)
qf = vim.fn.getqflist({ items = 0, context = 0 })
assert(qf.context.exit_code == 127 and #qf.items == 1)
R.start(ctx, { argv = { 'sh', '-c', 'echo FINAL_SHOULD_NOT_RUN' },
  before = { { 'sh', '-c', 'echo FIRST_FAILED; exit 2' } } }, 'before')
assert(vim.wait(10000, function() return next(R.running) == nil end, 10))
qf = vim.fn.getqflist({ context = 0 })
assert(qf.context.exit_code == 2 and not qf.context.output:find('FINAL_SHOULD_NOT_RUN', 1, true))
R.start(ctx, { argv = { 'sleep', '30' } }, 'cancel')
R.stop('cancel')
assert(vim.wait(5000, function() return next(R.running) == nil end, 10))
assert(vim.fn.getqflist({ context = 0 }).context.exit_code == 130)
-- A late background result must update its own list, not a newer user list.
R.start(ctx, { argv = { 'sh', '-c', 'sleep 0.1; echo failure; exit 1' } }, 'late')
local old_id = vim.fn.getqflist({ id = 0 }).id
vim.fn.setqflist({}, ' ', { title = 'User list', items = { { text = 'keep me' } } })
local user_id = vim.fn.getqflist({ id = 0 }).id
assert(vim.wait(5000, function() return next(R.running) == nil end, 10))
assert(vim.fn.getqflist({ id = 0 }).id == user_id)
assert(vim.fn.getqflist()[1].text == 'keep me')
assert(vim.fn.getqflist({ id = old_id, context = 0 }).context.exit_code == 1)
print('PASS missing command, failed prerequisite, cleanup and cancellation')
vim.fn.delete(base, 'rf')
vim.cmd('qa!')
