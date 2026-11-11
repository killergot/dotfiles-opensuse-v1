local M = {}

local function cd(path)
  if path and path ~= "" and vim.fn.isdirectory(path) == 1 then
    vim.cmd.cd(vim.fn.fnameescape(vim.fn.fnamemodify(path, ":p")))
  end
end

local function cd_to_initial_directory_arg()
  local argv = vim.fn.argv()

  if #argv == 1 and vim.fn.isdirectory(argv[1]) == 1 then
    cd(argv[1])
  end
end

local function has_modified_buffers()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].modified then
      return true
    end
  end

  return false
end

local function is_meaningful_file_buffer(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.bo[bufnr].buflisted then
    return false
  end

  if vim.bo[bufnr].buftype ~= "" then
    return false
  end

  local name = vim.api.nvim_buf_get_name(bufnr)
  return name ~= "" and vim.fn.isdirectory(name) ~= 1
end

local function has_meaningful_file_buffers()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if is_meaningful_file_buffer(bufnr) then
      return true
    end
  end

  return false
end

local function quit_if_yazi_was_the_only_real_buffer()
  vim.schedule(function()
    if has_modified_buffers() or has_meaningful_file_buffers() then
      return
    end

    vim.cmd("quitall")
  end)
end

function M.open(paths)
  if require("rub.plugins").ensure_yazi() then
    require("yazi").yazi(paths)
  else
    vim.cmd("Ex")
  end
end

function M.open_external()
  local kitty_window_id = vim.env.KITTY_WINDOW_ID
  local kitty_socket = vim.env.KITTY_LISTEN_ON
  local launcher = vim.fn.exepath("nvim-yazi-chooser")

  if not kitty_window_id or kitty_window_id == "" or not kitty_socket or kitty_socket == "" or launcher == "" then
    vim.notify("Yazi requires a restarted Kitty with nvim-yazi-chooser installed", vim.log.levels.WARN)
    return
  end

  local nvim_socket = vim.v.servername
  if nvim_socket == "" then
    nvim_socket = vim.fn.serverstart()
  end

  local path = vim.api.nvim_buf_get_name(0)
  if vim.bo.buftype ~= "" or path == "" then
    path = vim.fn.getcwd()
  end
  local cwd = vim.fn.isdirectory(path) == 1 and path or vim.fn.fnamemodify(path, ":h")

  vim.system({
    "kitty", "@", "launch",
    "--type=overlay",
    "--match=window_id:" .. kitty_window_id,
    "--source-window=id:" .. kitty_window_id,
    "--cwd=" .. cwd,
    "--title=Yazi",
    launcher, nvim_socket, path,
  }, { text = true }, function(result)
    if result.code ~= 0 then
      vim.schedule(function()
        vim.notify("Could not open Yazi in Kitty: " .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
      end)
    end
  end)
end

function M.open_chooser(chooser_file, cwd_file)
  local cwd_ok, cwd_lines = pcall(vim.fn.readfile, cwd_file)
  if cwd_ok and cwd_lines[1] then
    cd(cwd_lines[1])
  end

  local ok, files = pcall(vim.fn.readfile, chooser_file)
  if not ok then
    vim.notify("Could not read Yazi selection: " .. tostring(files), vim.log.levels.ERROR)
    return 0
  end

  if #files == 0 then
    if has_modified_buffers() then
      vim.notify("Yazi closed; Neovim stayed open because a buffer has unsaved changes", vim.log.levels.WARN)
      return -1
    end

    vim.schedule(function()
      vim.cmd("quitall")
    end)
    return 0
  end

  local opened = 0
  for _, file in ipairs(files) do
    if vim.fn.filereadable(file) == 1 then
      vim.cmd.edit(vim.fn.fnameescape(file))
      opened = opened + 1
    end
  end
  return opened
end

function M.setup()
  cd_to_initial_directory_arg()

  if not require("rub.plugins").ensure_yazi() then
    return
  end

  vim.g.loaded_netrwPlugin = 1

  local openers = require("yazi.openers")

  require("yazi").setup({
    open_for_directories = true,
    change_neovim_cwd_on_close = true,
    open_file_function = function(chosen_file, config, state)
      if state and state.last_directory then
        cd(state.last_directory.filename)
      end

      openers.open_file(chosen_file, config, state)
    end,
    hooks = {
      yazi_closed_successfully = function(chosen_file)
        if chosen_file == nil then
          quit_if_yazi_was_the_only_real_buffer()
        end
      end,
      yazi_opened_multiple_files = function(chosen_files, config, state)
        if state and state.last_directory then
          cd(state.last_directory.filename)
        end

        openers.open_multiple_files(chosen_files, config, state)
      end,
    },
    keymaps = {
      show_help = "<f1>",
      grep_in_directory = false,
      replace_in_directory = false,
      open_and_pick_window = false,
    },
  })
end

return M
