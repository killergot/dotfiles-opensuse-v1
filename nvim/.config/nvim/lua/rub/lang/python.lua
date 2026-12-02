local A = require("rub.actions")
local M = {}

local env = require("rub.python_env")
M.root = env.root
M.python = env.command

local function argv(ctx, args)
  return vim.list_extend(M.python(ctx), args)
end

function M.debug(ctx, options)
  if not A.save(ctx) then return end
  A.capture(ctx, argv(ctx, { "-c", "import sys; print(sys.executable)" }), function(output)
    require("rub.dap").launch_python(ctx, vim.trim(output), options)
  end)
end

function M.setup(edit)
  local function test(ctx, target, debug)
    if not target then return end
    local args = { "-vv" }
    if target ~= "" then table.insert(args, target) end
    if debug then M.debug(ctx, { module = "pytest", args = args })
    else A.task(ctx, { argv = argv(ctx, vim.list_extend({ "-m", "pytest" }, args)) }, "test") end
  end
  local actions = {
    run_file = function(ctx) A.task(ctx, { argv = argv(ctx, { ctx.file }) }, "run") end,
    check = function(ctx)
      local python = env.resolve(ctx)
      A.task(ctx, { argv = { "pyright", "--pythonpath", python, "--outputjson" }, result_format = "pyright" })
    end,
    lint = function(ctx)
      A.task(ctx, { argv = vim.list_extend(env.ruff(), { "check", ".", "--output-format=json" }), result_format = "ruff" })
    end,
    test_all = function(ctx) test(ctx, "") end,
    test_file = function(ctx) test(ctx, ctx.file) end,
    test_nearest = function(ctx) test(ctx, edit.nearest()) end,
    debug_test = function(ctx) test(ctx, edit.nearest(), true) end,
    debug_class = function(ctx)
      local node = edit.nearest()
      if not node then return end
      local class = node:match("^(.-::Test[^:]+)")
      if not class then A.warn("No pytest class near cursor"); return end
      test(ctx, class, true)
    end,
    debug = function(ctx)
      if require("rub.dap").continue_session() then return end
      if not A.save(ctx) then return end
      A.select(ctx, false, function(target)
        if not target.debug then
          A.warn("This Python target needs debug.program or debug.module in .nvim/tasks.json"); return
        end
        local function launch()
          M.debug(ctx, vim.tbl_extend("keep", target.debug, { cwd = target.cwd or ctx.root }))
        end
        if target.before and #target.before > 0 then
          A.task(ctx, { argv = { "true" }, before = target.before, cwd = target.cwd,
            on_exit = function(code) if code == 0 then launch() end end })
        else launch() end
      end)
    end,
    format = function(ctx)
      for _, client in ipairs(vim.lsp.get_clients({ bufnr = ctx.buf })) do
        if client.name == "ruff" and client:supports_method("textDocument/formatting", ctx.buf) then
          vim.lsp.buf.format({ bufnr = ctx.buf, name = "ruff", async = false }); return
        end
      end
      local cmd = env.ruff()
      vim.list_extend(cmd, { "format", "--stdin-filename", ctx.file, "-" })
      local tick = vim.api.nvim_buf_get_changedtick(ctx.buf)
      vim.system(cmd, { cwd = ctx.root, text = true, stdin = table.concat(vim.api.nvim_buf_get_lines(ctx.buf, 0, -1, false), "\n") .. "\n" }, function(result)
        vim.schedule(function()
          if result.code ~= 0 then A.warn(result.stderr); return end
          if not vim.api.nvim_buf_is_valid(ctx.buf) or vim.api.nvim_buf_get_changedtick(ctx.buf) ~= tick then
            A.warn("Buffer changed while formatting; retry"); return
          end
          vim.api.nvim_buf_set_lines(ctx.buf, 0, -1, false, vim.split(result.stdout:gsub("\n$", ""), "\n", { plain = true }))
        end)
      end)
    end,
  }
  for name, handler in pairs(edit) do if name ~= "nearest" then actions[name] = handler end end
  A.register({
    filetypes = { "python" }, root = M.root, actions = actions,
    targets = function(ctx, done)
      done({ { name = "Current Python file", argv = argv(ctx, { ctx.file }), debug = { program = ctx.file } } })
    end,
    commands = { PythonRun = "run", PythonRunFile = "run_file", PytestAll = "test_all", PytestFile = "test_file",
      PytestNearest = "test_nearest", PytestLast = "test_last" },
    notes = { "Python: uv project → .venv → active environment → system Python.", "rc: pyright --pythonpath <project Python> --outputjson (whole project; includes syntax/type errors).", "rC: ruff check .; build/check/lint results → quickfix (:copen).", "rr defaults to the current script; configure targets for modules/apps.", "" },
  })
end
return M
