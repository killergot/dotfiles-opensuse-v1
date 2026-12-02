local A = require("rub.actions")
local M = {}

local function root(file)
  return A.root(file, { "Cargo.toml", "rust-project.json", ".git" })
end

local function metadata(ctx, done)
  if not A.save(ctx) then return end
  A.capture(ctx, { "cargo", "metadata", "--no-deps", "--format-version", "1" }, function(output)
    local data = vim.json.decode(output)
    local targets = {}
    for _, package in ipairs(data.packages) do
      -- A member package acts as its own project; a workspace root sees all members.
      if A.inside(package.manifest_path, ctx.root) then
        for _, target in ipairs(package.targets) do
          local kind = target.kind[1]
          if kind ~= "custom-build" then
            local flag = kind == "bin" and "--bin" or kind == "example" and "--example"
              or kind == "test" and "--test" or kind == "bench" and "--bench" or "--lib"
            local args = { "-p", package.name, flag }
            if flag ~= "--lib" then table.insert(args, target.name) end
            if target["required-features"] and #target["required-features"] > 0 then
              vim.list_extend(args, { "--features", table.concat(target["required-features"], ",") })
            end
            table.insert(targets, { name = package.name .. "/" .. kind .. "/" .. target.name,
              cargo_args = args, src = target.src_path, kind = kind, test = target.test,
              crate_types = target.crate_types })
          end
        end
      end
    end
    done(targets)
  end)
end

local function cargo_task(args)
  return { argv = vim.list_extend({ "cargo" }, args) }
end

local function runnable_targets(ctx, done)
  metadata(ctx, function(targets)
    local result = {}
    for _, target in ipairs(targets) do
      if target.kind == "bin" or (target.kind == "example" and vim.tbl_contains(target.crate_types, "bin")) then
        target.argv = vim.list_extend({ "cargo", "run" }, target.cargo_args)
        table.insert(result, target)
      end
    end
    done(result)
  end)
end

local function choose_test_target(ctx, done)
  metadata(ctx, function(targets)
    local candidates, exact = {}, {}
    local package_root = root(ctx.file)
    for _, target in ipairs(targets) do
      if target.test and A.inside(target.src, package_root) then
        table.insert(candidates, target)
        if target.src == ctx.file then table.insert(exact, target) end
      end
    end
    local choices = #exact > 0 and exact or candidates
    if #choices == 0 then A.warn("No test target found"); return end
    if #choices == 1 then done(choices[1]); return end
    vim.ui.select(choices, { prompt = "Test target:", format_item = function(t) return t.name end }, function(target)
      if target then done(target) end
    end)
  end)
end

local function debug_build(ctx, args, program_args)
  local command = vim.list_extend({ "cargo" }, args)
  table.insert(command, "--message-format=json")
  A.capture(ctx, command, function(output)
    local executables = {}
    for line in output:gmatch("[^\n]+") do
      local ok, item = pcall(vim.json.decode, line)
      if ok and item.reason == "compiler-artifact" and type(item.executable) == "string" then
        table.insert(executables, item.executable)
      end
    end
    if #executables ~= 1 then A.warn("Expected one Cargo executable, found " .. #executables); return end
    require("rub.dap").launch_native(ctx, executables[1], program_args or {})
  end)
end

function M.setup(edit)
  local function nearest(ctx, debug)
    local name = edit.nearest()
    if not name then return end
    choose_test_target(ctx, function(target)
      local args = vim.list_extend({ "test" }, target.cargo_args)
      local list = vim.list_extend(vim.deepcopy(args), { "--", "--list" })
      A.capture(ctx, vim.list_extend({ "cargo" }, list), function(output)
        local names = {}
        for line in output:gmatch("[^\n]+") do
          local full = line:match("^(.-): test$")
          if full and (full == name or full:match("::([^:]+)$") == name) then table.insert(names, full) end
        end
        local function run(full)
          if not full then return end
          if debug then
            debug_build(ctx, vim.list_extend(vim.deepcopy(args), { "--no-run" }), { full, "--exact", "--nocapture" })
          else
            A.task(ctx, cargo_task(vim.list_extend(vim.deepcopy(args), { full, "--", "--exact", "--nocapture" })), "test")
          end
        end
        if #names == 1 then run(names[1])
        elseif #names > 1 then vim.ui.select(names, { prompt = "Exact Rust test:" }, run)
        else A.warn("Test not found in the selected Cargo target: " .. name) end
      end)
    end)
  end
  local actions = {
    run_file = function(ctx)
      runnable_targets(ctx, function(targets)
        for _, target in ipairs(targets) do
          if target.src == ctx.file then A.task(ctx, target, "run"); return end
        end
        A.warn("This file is not a Cargo bin/example entry point; use rr to run the project")
      end)
    end,
    build = function(ctx)
      local task = cargo_task({ "build", "--message-format=json" })
      task.result_format = "cargo"
      A.task(ctx, task)
    end,
    check = function(ctx)
      local task = cargo_task({ "check", "--message-format=json" })
      task.result_format = "cargo"
      A.task(ctx, task)
    end,
    lint = function(ctx)
      local task = cargo_task({ "clippy", "--all-targets", "--message-format=json" })
      task.result_format = "cargo"
      A.task(ctx, task)
    end,
    test_all = function(ctx) A.task(ctx, cargo_task({ "test", "--", "--nocapture" }), "test") end,
    test_file = function(ctx)
      metadata(ctx, function(targets)
        for _, target in ipairs(targets) do
          if target.kind == "test" and target.src == ctx.file then
            A.task(ctx, cargo_task(vim.list_extend({ "test" }, vim.list_extend(vim.deepcopy(target.cargo_args), { "--", "--nocapture" }))), "test")
            return
          end
        end
        A.warn("tf supports integration-test entry files; for unit tests use tt or ta")
      end)
    end,
    test_nearest = function(ctx) nearest(ctx, false) end,
    debug_test = function(ctx) nearest(ctx, true) end,
    debug = function(ctx)
      if require("rub.dap").continue_session() then return end
      if not A.save(ctx) then return end
      A.select(ctx, false, function(target)
        if target.cargo_args then debug_build(ctx, vim.list_extend({ "build" }, target.cargo_args))
        elseif target.debug and target.debug.program then
          local task = vim.deepcopy(target)
          task.argv = { "true" }
          task.on_exit = function(code)
            if code == 0 then
              require("rub.dap").launch_native(vim.tbl_extend("force", ctx, { root = target.cwd or ctx.root }),
                target.debug.program, target.debug.args or {})
            end
          end
          A.task(ctx, task)
        else A.warn("Configure debug.program for this custom target") end
      end)
    end,
  }
  for name, handler in pairs(edit) do if name ~= "nearest" then actions[name] = handler end end
  A.register({ filetypes = { "rust" }, root = root, actions = actions, targets = runnable_targets,
    commands = { CargoRun = "run", CargoBuild = "build", CargoCheck = "check", CargoClippy = "lint",
      CargoTestAll = "test_all", CargoTestFile = "test_file", CargoTestNearest = "test_nearest", CargoTestLast = "test_last", CargoFmt = "format" },
    notes = { "Rust: rr/rs select Cargo binaries and executable examples.",
      "rf requires a bin/example entry file. tf requires an integration-test entry file.",
      "tt/dt use an exact test name; ambiguous modules/targets prompt for selection.",
      "Features follow Cargo defaults; override commands in .nvim/tasks.json when needed.", "" },
  })
end
return M
