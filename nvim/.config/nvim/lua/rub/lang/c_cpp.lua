local A = require("rub.actions")
local M = {}

local function root(file)
  local dir = A.root(file, { "CMakeLists.txt", "GNUmakefile", "Makefile", "makefile", ".git" })
  if vim.fn.filereadable(dir .. "/CMakeLists.txt") == 1 then
    local ancestor = dir
    while ancestor and ancestor ~= "/" do
      if vim.fn.filereadable(ancestor .. "/CMakeLists.txt") == 1 then dir = ancestor end
      if vim.uv.fs_stat(ancestor .. "/.git") then break end
      ancestor = vim.fs.dirname(ancestor)
    end
  end
  return dir
end

local function system(ctx)
  local config = A.config(ctx)
  local build = config.build_dir or "build"
  if build:sub(1, 1) ~= "/" then build = ctx.root .. "/" .. build end
  local cmake = vim.fn.filereadable(ctx.root .. "/CMakeLists.txt") == 1
  local make = false
  for _, name in ipairs({ "GNUmakefile", "Makefile", "makefile" }) do
    if vim.fn.filereadable(ctx.root .. "/" .. name) == 1 then make = true end
  end
  if config.build_system then
    assert(config.build_system == "make" or config.build_system == "cmake", "build_system must be make or cmake")
    return config.build_system, build
  end
  if cmake and make then error("Both Make and CMake found: set c_cpp.build_system in .nvim/tasks.json") end
  if cmake then return "cmake", build end
  if make then return "make", build end
end

local function compiler(ctx)
  for _, cmd in ipairs(ctx.ft == "cpp" and { "g++", "clang++", "c++" } or { "gcc", "clang", "cc" }) do
    if vim.fn.executable(cmd) == 1 then return cmd end
  end
  error("No C/C++ compiler found")
end

local function file_task(ctx)
  local executable = vim.fn.tempname()
  return { name = "Current C/C++ file", argv = { executable }, cwd = vim.fs.dirname(ctx.file),
    before = { { compiler(ctx), "-Wall", "-Wextra", "-g", ctx.file, "-o", executable } },
    cleanup = function() vim.fn.delete(executable) end,
    debug = { program = executable },
  }
end

local function cmake_steps(ctx, build, target)
  local steps = { { "cmake", "-S", ctx.root, "-B", build, "-DCMAKE_BUILD_TYPE=Debug", "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON" } }
  -- Preserve an existing cache (generator, toolchain, build type).
  if vim.fn.filereadable(build .. "/CMakeCache.txt") == 1 then steps = {} end
  local cmd = { "cmake", "--build", build }
  if target then vim.list_extend(cmd, { "--target", target }) end
  table.insert(steps, cmd)
  return steps
end

local function build_task(ctx)
  local kind, build = system(ctx)
  if kind == "cmake" then
    local steps = cmake_steps(ctx, build)
    return { argv = table.remove(steps), before = steps }
  elseif kind == "make" then return { argv = { "make" } }
  end
  local task = file_task(ctx)
  task.argv = table.remove(task.before)
  return task
end

local function targets(ctx, done)
  local kind, build = system(ctx)
  if not kind then done({ file_task(ctx) }); return end
  if kind == "make" then
    -- There is no universal way to infer the executable from Make recipes.
    done({ { name = "make run", argv = { "make", "run" } } }); return
  end
  -- Query the codemodel, so custom output directories and target names work.
  if not A.save(ctx) then return end
  local query = build .. "/.cmake/api/v1/query"
  vim.fn.mkdir(query, "p")
  vim.fn.writefile({}, query .. "/codemodel-v2")
  local configure = { "cmake", "-S", ctx.root, "-B", build }
  if vim.fn.filereadable(build .. "/CMakeCache.txt") == 0 then
    vim.list_extend(configure, { "-DCMAKE_BUILD_TYPE=Debug", "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON" })
  end
  A.capture(ctx, configure, function()
    local reply = build .. "/.cmake/api/v1/reply/"
    local indexes = {}
    for name in vim.fs.dir(reply) do
      if name:match("^index%-.*%.json$") then table.insert(indexes, reply .. name) end
    end
    table.sort(indexes)
    local function read(path) return vim.json.decode(table.concat(vim.fn.readfile(path), "\n")) end
    local index = read(assert(indexes[#indexes], "No CMake File API index"))
    local model = read(reply .. assert(index.reply["codemodel-v2"].jsonFile, "No CMake codemodel"))
    local result = {}
    for _, configuration in ipairs(model.configurations) do
      for _, ref in ipairs(configuration.targets) do
        local target = read(reply .. ref.jsonFile)
        if target.type == "EXECUTABLE" and target.artifacts and target.artifacts[1] then
          local program = target.artifacts[1].path
          if program:sub(1, 1) ~= "/" then program = build .. "/" .. program end
          local cmd = { "cmake", "--build", build, "--target", target.name }
          if configuration.name ~= "" then vim.list_extend(cmd, { "--config", configuration.name }) end
          table.insert(result, { name = target.name .. (configuration.name ~= "" and " (" .. configuration.name .. ")" or ""),
            argv = { program }, before = { cmd }, debug = { program = program } })
        end
      end
    end
    done(result)
  end)
end

function M.setup(edit)
  local actions = {
    run_file = function(ctx) A.task(ctx, file_task(ctx), "run") end,
    build = function(ctx) A.task(ctx, build_task(ctx)) end,
    check = function(ctx)
      if system(ctx) then A.task(ctx, build_task(ctx))
      else A.task(ctx, { argv = { compiler(ctx), "-Wall", "-Wextra", "-fsyntax-only", ctx.file } }) end
    end,
    test_all = function(ctx)
      local kind, build = system(ctx)
      if not kind then A.warn("No project test runner; configure actions.test_all in .nvim/tasks.json"); return end
      if kind == "cmake" then
        A.task(ctx, { before = cmake_steps(ctx, build), argv = { "ctest", "--test-dir", build, "--output-on-failure" } }, "test")
      else A.task(ctx, { argv = { "make", "test" } }, "test") end
    end,
    debug = function(ctx)
      if require("rub.dap").continue_session() then return end
      if not A.save(ctx) then return end
      A.select(ctx, false, function(target)
        if not target.debug or not target.debug.program then
          A.warn("Set debug.program for this target in .nvim/tasks.json"); return
        end
        local task = vim.deepcopy(target)
        task.argv = { "true" }
        -- Keep temporary binaries alive until the debugger terminates.
        task.cleanup = nil
        task.on_exit = function(code)
          if code == 0 then
            require("rub.dap").launch_native(vim.tbl_extend("force", ctx, { root = target.cwd or ctx.root }),
              target.debug.program, target.debug.args or {}, target.cleanup)
          elseif target.cleanup then target.cleanup() end
        end
        A.task(ctx, task)
      end)
    end,
  }
  for name, handler in pairs(edit) do actions[name] = handler end
  A.register({ filetypes = { "c", "cpp" }, root = root, actions = actions, targets = targets,
    commands = { CRun = "run_file" },
    notes = { "C/C++ rr: CMake target / make run / standalone file. rf always compiles one file.",
      "Make projects need run/test targets, or explicit .nvim/tasks.json commands.",
      "rc builds a project; for a standalone file it checks syntax only.", "" },
  })
end
return M
