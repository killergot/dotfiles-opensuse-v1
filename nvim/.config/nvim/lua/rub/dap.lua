local M = {}

local plugins = require("rub.plugins")

local dap = nil
local dap_python = nil
local dapui = nil
local last_dap_action = nil
local configured = false
local keymaps_configured = false

local function is_dapui_buffer(buf)
  local filetype = vim.bo[buf].filetype
  return filetype == "dap-repl" or filetype:match("^dapui_") ~= nil
end

local function dapui_is_visible()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if is_dapui_buffer(vim.api.nvim_win_get_buf(win)) then
      return true
    end
  end

  return false
end

local function non_dapui_window_count()
  local count = 0

  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if not is_dapui_buffer(vim.api.nvim_win_get_buf(win)) then
      count = count + 1
    end
  end

  return count
end

local function refresh_dapui()
  if dapui then
    vim.schedule(function()
      dapui.update_render({})
    end)
  end
end

function M.close_ui()
  if dapui then
    pcall(dapui.close)
  end
end

local function python_debug_adapter()
  if vim.fn.executable("uv") == 1 then
    return "uv"
  end

  if vim.fn.executable("python3") == 1 then
    return "python3"
  end

  return "python"
end

function M.run_python(action, desc)
  return function()
    if not M.ensure_configured() then
      return
    end

    if not dap_python then
      vim.notify("nvim-dap-python is not available", vim.log.levels.WARN)
      return
    end

    local ok, err = pcall(action)

    if not ok then
      vim.notify(desc .. " failed: " .. tostring(err), vim.log.levels.ERROR)
    end
  end
end

local function remember_dap_action(action)
  return function()
    last_dap_action = action
    action()
  end
end

local function repeat_last_dap_action_or_dot()
  if dap and dap.session and dap.session() and last_dap_action then
    last_dap_action()
    return
  end

  vim.cmd("normal! " .. vim.v.count1 .. ".")
end

local function run_dap_action(action, desc)
  return function()
    if not M.ensure_configured() then
      return
    end

    local ok, err = pcall(action)

    if not ok then
      vim.notify(desc .. " failed: " .. tostring(err), vim.log.levels.ERROR)
    end
  end
end

function M.ensure_configured()
  if configured then
    return true
  end

  if not plugins.ensure_dap() then
    return false
  end

  local ok_dap, loaded_dap = pcall(require, "dap")

  if not ok_dap then
    vim.notify("nvim-dap is not available", vim.log.levels.WARN)
    return false
  end

  dap = loaded_dap

  vim.api.nvim_set_hl(0, "DapBreakpointNumber", { fg = "#f38ba8", bold = true })
  vim.api.nvim_set_hl(0, "DapStoppedNumber", { fg = "#f9e2af", bold = true })
  vim.fn.sign_define("DapBreakpoint", { text = "", numhl = "DapBreakpointNumber" })
  vim.fn.sign_define("DapStopped", { text = "", numhl = "DapStoppedNumber" })

  local ok_dapui, loaded_dapui = pcall(require, "dapui")

  if ok_dapui then
    dapui = loaded_dapui
    dapui.setup()

    dap.listeners.before.attach.dapui_config = function()
      dapui.open()
    end
    dap.listeners.before.launch.dapui_config = function()
      dapui.open()
    end
  end

  local ok_dap_python, loaded_dap_python = pcall(require, "dap-python")

  if ok_dap_python then
    dap_python = loaded_dap_python
    dap_python.setup(python_debug_adapter())
    dap_python.test_runner = "pytest"
  end

  configured = true
  return true
end

function M.continue_session()
  if dap and dap.session() then
    remember_dap_action(dap.continue)()
    return true
  end
  return false
end

function M.launch_native(ctx, program, args, cleanup)
  if not M.ensure_configured() then if cleanup then cleanup() end; return end
  if vim.fn.executable("gdb") ~= 1 then
    vim.notify("Native debugging requires GDB with DAP support", vim.log.levels.WARN)
    if cleanup then cleanup() end
    return
  end
  dap.adapters.rub_gdb = { type = "executable", command = "gdb", args = { "--quiet", "--interpreter=dap" } }
  local listener = "rub_cleanup_" .. tostring(vim.uv.hrtime())
  local finished = false
  local function finish(session)
    if session and session.config.program ~= program then return end
    if finished then return end
    finished = true
    dap.listeners.after.event_terminated[listener] = nil
    dap.listeners.after.disconnect[listener] = nil
    dap.listeners.after.event_initialized[listener] = nil
    if cleanup then cleanup() end
  end
  if cleanup then
    dap.listeners.after.event_terminated[listener] = finish
    dap.listeners.after.disconnect[listener] = finish
    dap.listeners.after.event_initialized[listener] = function(session)
      if session.config.program == program then session.on_close[listener] = finish end
    end
  end
  local ok, err = pcall(dap.run, { name = "Debug " .. vim.fn.fnamemodify(program, ":t"),
    type = "rub_gdb", request = "launch", program = program, cwd = ctx.root, args = args,
    stopAtBeginningOfMainSubprogram = false,
  })
  if not ok then finish(); vim.notify(tostring(err), vim.log.levels.ERROR) end
end

function M.launch_python(ctx, interpreter, options)
  if not M.ensure_configured() then return end
  local command, args = interpreter, { "-m", "debugpy.adapter" }
  if vim.fn.executable("uv") == 1 then
    command, args = "uv", { "run", "--with", "debugpy", "python", "-m", "debugpy.adapter" }
  end
  dap.adapters.rub_python = { type = "executable", command = command, args = args, options = { cwd = ctx.root } }
  local config = vim.tbl_extend("force", { name = "Debug Python", type = "rub_python", request = "launch",
    cwd = ctx.root, pythonPath = interpreter, console = "integratedTerminal" }, options)
  dap.run(config)
end

function M.setup()
  if keymaps_configured then
    return
  end

  keymaps_configured = true
  local group = vim.api.nvim_create_augroup("rub_dap", { clear = true })

  vim.api.nvim_create_autocmd("QuitPre", {
    group = group,
    callback = function()
      local quitting_regular_window = not is_dapui_buffer(vim.api.nvim_get_current_buf())
      local quitting_last_regular_window = non_dapui_window_count() == 1

      if dapui and quitting_regular_window and dapui_is_visible() and quitting_last_regular_window then
        M.close_ui()
      end
    end,
  })

  vim.keymap.set("n", "<leader>db", run_dap_action(function()
    dap.toggle_breakpoint()
    refresh_dapui()
  end, "DAP toggle breakpoint"), { desc = "DAP toggle breakpoint" })

  vim.keymap.set("n", "<leader>dB", run_dap_action(function()
    dap.set_breakpoint(vim.fn.input("Breakpoint condition: "))
    refresh_dapui()
  end, "DAP conditional breakpoint"), { desc = "DAP conditional breakpoint" })

  vim.keymap.set("n", "<leader>dc", run_dap_action(function()
    remember_dap_action(dap.continue)()
  end, "DAP continue"), { desc = "DAP continue" })

  vim.keymap.set("n", "<leader>dn", run_dap_action(function()
    remember_dap_action(dap.step_over)()
  end, "DAP step over"), { desc = "DAP step over" })

  vim.keymap.set("n", "<leader>di", run_dap_action(function()
    remember_dap_action(dap.step_into)()
  end, "DAP step into"), { desc = "DAP step into" })

  vim.keymap.set("n", "<leader>do", run_dap_action(function()
    remember_dap_action(dap.step_out)()
  end, "DAP step out"), { desc = "DAP step out" })

  vim.keymap.set("n", "<leader>dr", run_dap_action(function()
    dap.repl.toggle()
  end, "DAP toggle REPL"), { desc = "DAP toggle REPL" })

  vim.keymap.set("n", "<leader>dq", run_dap_action(function()
    dap.terminate()
  end, "DAP terminate"), { desc = "DAP terminate" })

  vim.keymap.set("n", "<leader>du", run_dap_action(function()
    if dapui then
      dapui.toggle()
    end
  end, "DAP UI toggle"), { desc = "DAP UI toggle" })

  vim.keymap.set({ "n", "v" }, "<leader>de", run_dap_action(function()
    if dapui then
      dapui.eval()
    end
  end, "DAP UI eval expression"), { desc = "DAP UI eval expression" })

  vim.keymap.set("n", ".", repeat_last_dap_action_or_dot, { desc = "Repeat last DAP action or change" })
end

return M
