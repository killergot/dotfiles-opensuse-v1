-- Requires the configured nvim-dap plugins and GDB with DAP support.
local config = vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(config)
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ 'int main(void) { return 0; }' }, dir .. "/main.c")
assert(vim.system({ "cc", "-g", dir .. "/main.c", "-o", dir .. "/app" }):wait().code == 0)
local rub = require("rub.dap")
assert(rub.ensure_configured())
local dap = require("dap")
local initialized, terminated, cleaned = false, false, false
-- Keep the smoke test headless; the regular setup still owns the UI in normal use.
dap.listeners.before.launch.dapui_config = nil
dap.listeners.before.attach.dapui_config = nil
dap.listeners.after.event_initialized.rub_smoke = function() initialized = true end
dap.listeners.after.event_terminated.rub_smoke = function() terminated = true end
rub.launch_native({ root = dir }, dir .. "/app", {}, function() cleaned = true end)
assert(vim.wait(15000, function() return terminated and cleaned end, 20), "GDB did not complete a DAP session")
assert(initialized, "No DAP initialized event")
print("PASS real GDB DAP initialize, launch, terminate and cleanup")
assert(vim.wait(5000, function() return dap.session() == nil end, 20))
vim.fn.writefile({ 'print("DEBUG_PYTHON_OK")' }, dir .. "/main.py")
initialized, terminated = false, false
vim.env.UV_OFFLINE = "1"
rub.launch_python({ root = dir }, vim.fn.exepath("python3"), { program = dir .. "/main.py" })
assert(vim.wait(15000, function() return terminated end, 20), "Python debugpy did not complete a DAP session")
assert(initialized, "No Python DAP initialized event")
vim.fn.delete(dir, "rf")
print("PASS real Python debugpy initialize, launch and terminate")
vim.cmd("qa!")
