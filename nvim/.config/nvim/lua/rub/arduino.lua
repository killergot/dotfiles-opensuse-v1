local M = {}

local function current_file_dir()
  local file = vim.api.nvim_buf_get_name(0)

  if file == "" then
    return vim.fn.getcwd()
  end

  return vim.fs.dirname(file)
end

local function project_root()
  return vim.fs.root(current_file_dir(), {
    "sketch.yaml",
    "Makefile",
    ".git",
  }) or current_file_dir()
end

local function terminal_make(target)
  vim.cmd("botright 12split")
  vim.cmd("enew")
  vim.bo.bufhidden = "wipe"
  vim.fn.termopen({ "make", target }, {
    cwd = project_root(),
  })
  vim.cmd("startinsert")
end

local function arduino_compile()
  terminal_make("compile")
end

local function arduino_upload()
  terminal_make("upload")
end

local function arduino_monitor()
  terminal_make("monitor")
end

local function arduino_list()
  terminal_make("list")
end

local function arduino_compile_db()
  terminal_make("compile-db")
end

local function start_cpp_treesitter(bufnr)
  if pcall(vim.treesitter.start, bufnr, "cpp") then
    return
  end

  vim.bo[bufnr].syntax = "cpp"
end

function M.setup()
  local group = vim.api.nvim_create_augroup("rub_arduino", { clear = true })

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "arduino",
    callback = function(event)
      vim.bo[event.buf].commentstring = "// %s"
      vim.bo[event.buf].shiftwidth = 4
      vim.bo[event.buf].tabstop = 4
      vim.bo[event.buf].softtabstop = 4
      vim.bo[event.buf].expandtab = false

      start_cpp_treesitter(event.buf)

      vim.keymap.set("n", "<leader>ac", arduino_compile, {
        buffer = event.buf,
        desc = "Arduino: make compile",
      })

      vim.keymap.set("n", "<leader>au", arduino_upload, {
        buffer = event.buf,
        desc = "Arduino: make upload",
      })

      vim.keymap.set("n", "<leader>am", arduino_monitor, {
        buffer = event.buf,
        desc = "Arduino: make monitor",
      })

      vim.keymap.set("n", "<leader>al", arduino_list, {
        buffer = event.buf,
        desc = "Arduino: list boards/ports",
      })

      vim.keymap.set("n", "<leader>aD", arduino_compile_db, {
        buffer = event.buf,
        desc = "Arduino: make compile-db",
      })
    end,
  })

  vim.api.nvim_create_user_command("ArduinoCompile", arduino_compile, {})
  vim.api.nvim_create_user_command("ArduinoUpload", arduino_upload, {})
  vim.api.nvim_create_user_command("ArduinoMonitor", arduino_monitor, {})
  vim.api.nvim_create_user_command("ArduinoList", arduino_list, {})
  vim.api.nvim_create_user_command("ArduinoCompileDb", arduino_compile_db, {})
end

return M
