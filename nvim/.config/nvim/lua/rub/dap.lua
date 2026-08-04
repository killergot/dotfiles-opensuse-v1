local M = {}

local dap = nil
local dap_python = nil
local dapui = nil
local last_dap_action = nil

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

function M.setup()
  local ok_dap, loaded_dap = pcall(require, "dap")

  if not ok_dap then
    return
  end

  dap = loaded_dap

  vim.api.nvim_set_hl(0, "DapBreakpointNumber", { fg = "#f38ba8", bold = true })
  vim.api.nvim_set_hl(0, "DapStoppedNumber", { fg = "#f9e2af", bold = true })
  vim.fn.sign_define("DapBreakpoint", { text = "", numhl = "DapBreakpointNumber" })
  vim.fn.sign_define("DapStopped", { text = "", numhl = "DapStoppedNumber" })

  vim.keymap.set("n", "<leader>db", function()
    dap.toggle_breakpoint()
    refresh_dapui()
  end, { desc = "DAP toggle breakpoint" })

  vim.keymap.set("n", "<leader>dB", function()
    dap.set_breakpoint(vim.fn.input("Breakpoint condition: "))
    refresh_dapui()
  end, { desc = "DAP conditional breakpoint" })
  vim.keymap.set("n", "<leader>dc", remember_dap_action(dap.continue), { desc = "DAP continue" })
  vim.keymap.set("n", "<leader>dn", remember_dap_action(dap.step_over), { desc = "DAP step over" })
  vim.keymap.set("n", "<leader>di", remember_dap_action(dap.step_into), { desc = "DAP step into" })
  vim.keymap.set("n", "<leader>do", remember_dap_action(dap.step_out), { desc = "DAP step out" })
  vim.keymap.set("n", "<leader>dr", dap.repl.toggle, { desc = "DAP toggle REPL" })
  vim.keymap.set("n", "<leader>dq", dap.terminate, { desc = "DAP terminate" })
  vim.keymap.set("n", ".", repeat_last_dap_action_or_dot, { desc = "Repeat last DAP action or change" })

  local ok_dapui, loaded_dapui = pcall(require, "dapui")

  if ok_dapui then
    dapui = loaded_dapui
    dapui.setup()

    vim.keymap.set("n", "<leader>du", dapui.toggle, { desc = "DAP UI toggle" })
    vim.keymap.set({ "n", "v" }, "<leader>de", function()
      dapui.eval()
    end, { desc = "DAP UI eval expression" })

    dap.listeners.before.attach.dapui_config = function()
      dapui.open()
    end
    dap.listeners.before.launch.dapui_config = function()
      dapui.open()
    end
    dap.listeners.before.event_terminated.dapui_config = function()
      dapui.close()
    end
    dap.listeners.before.event_exited.dapui_config = function()
      dapui.close()
    end
  end

  local ok_dap_python, loaded_dap_python = pcall(require, "dap-python")

  if not ok_dap_python then
    return
  end

  dap_python = loaded_dap_python
  dap_python.setup(python_debug_adapter())
  dap_python.test_runner = "pytest"
end

return M
