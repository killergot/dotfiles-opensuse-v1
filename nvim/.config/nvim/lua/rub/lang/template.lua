-- Copy this module to lang/<language>.lua and call setup() from init.lua
-- (or from the language's existing editing/highlighting module).
local A = require("rub.actions")
local M = {}

function M.setup(edit)
  local actions = {
    build = function(ctx)
      A.task(ctx, { argv = { "my-tool", "build" } })
    end,
    test_all = function(ctx)
      A.task(ctx, { argv = { "my-tool", "test" } }, "test")
    end,
    -- Add run_file/check/lint/test_file/test_nearest/debug/debug_test as supported.
    -- task() saves project buffers. capture() is for asynchronous metadata queries;
    -- call A.save(ctx) before queries that need current on-disk source code.
  }
  for name, handler in pairs(edit or {}) do actions[name] = handler end
  A.register({
    filetypes = { "my_language" },
    root = function(file) return A.root(file, { "my-project-file", ".git" }) end,
    actions = actions,
    targets = function(ctx, done)
      done({ { name = "Default", argv = { "my-tool", "run" }, cwd = ctx.root } })
    end,
    commands = { MyLanguageRun = "run" },
    notes = { "Describe language-specific constraints here.", "" },
  })
end

return M
