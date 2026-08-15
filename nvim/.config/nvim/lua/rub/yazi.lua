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

function M.open(paths)
  if require("rub.plugins").ensure_yazi() then
    require("yazi").yazi(paths)
  else
    vim.cmd("Ex")
  end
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
