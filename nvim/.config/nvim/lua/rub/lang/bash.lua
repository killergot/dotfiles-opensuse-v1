local A = require("rub.actions")
local M = {}

local function root(file)
  return A.root(file, { ".shellcheckrc", ".editorconfig", ".git" })
end

local function format(ctx)
  if vim.fn.executable("shfmt") ~= 1 then
    A.warn("shfmt is not installed")
    return
  end

  local tick = vim.api.nvim_buf_get_changedtick(ctx.buf)
  local input = table.concat(vim.api.nvim_buf_get_lines(ctx.buf, 0, -1, false), "\n") .. "\n"
  vim.system({ "shfmt", "--filename", ctx.file }, { cwd = ctx.root, text = true, stdin = input }, function(result)
    vim.schedule(function()
      if result.code ~= 0 then
        A.warn("shfmt failed: " .. (result.stderr or ""))
        return
      end
      if not vim.api.nvim_buf_is_valid(ctx.buf) or vim.api.nvim_buf_get_changedtick(ctx.buf) ~= tick then
        A.warn("Buffer changed while formatting; retry")
        return
      end
      vim.api.nvim_buf_set_lines(ctx.buf, 0, -1, false,
        vim.split(result.stdout:gsub("\n$", ""), "\n", { plain = true }))
    end)
  end)
end

function M.setup()
  vim.treesitter.language.register("bash", "sh")

  A.register({
    filetypes = { "sh" },
    root = root,
    actions = {
      run_file = function(ctx) A.task(ctx, { argv = { "bash", ctx.file } }, "run") end,
      check = function(ctx) A.task(ctx, { argv = { "bash", "-n", ctx.file } }) end,
      lint = function(ctx)
        if vim.fn.executable("shellcheck") ~= 1 then
          A.warn("ShellCheck is not installed")
          return
        end
        A.task(ctx, { argv = { "shellcheck", ctx.file } })
      end,
      format = format,
    },
    targets = function(ctx, done)
      done({ { name = "Current Bash script", argv = { "bash", ctx.file } } })
    end,
    commands = { BashRun = "run", BashRunFile = "run_file", BashCheck = "check", BashLint = "lint" },
    notes = {
      "Bash: rr/rf run the script with bash; rc checks syntax with bash -n.",
      "rC uses ShellCheck; f formats with shfmt. Tests can be set in .nvim/tasks.json.",
      "",
    },
  })

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("rub_bash", { clear = true }),
    pattern = "sh",
    callback = function(event)
      vim.bo[event.buf].expandtab = false
      vim.bo[event.buf].tabstop = 4
      vim.bo[event.buf].shiftwidth = 4
      if not pcall(vim.treesitter.start, event.buf, "bash") then
        vim.bo[event.buf].syntax = "sh"
      end
    end,
  })
end

return M
