-- Run from the config directory: nvim --headless -u NONE -l tests/actions.lua
local config = vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2)))
local base = vim.fn.tempname() .. " actions ' $ paths"
vim.env.XDG_STATE_HOME = base .. "/state"
vim.opt.runtimepath:prepend(config)
require("rub.core.options")
require("rub.core.keys")
require("rub.python")
require("rub.c_cpp").setup()
require("rub.rust").setup()
local A = require("rub.actions")
vim.fn.mkdir(base, "p")
local warnings = {}
vim.notify = function(message) table.insert(warnings, tostring(message)) end
local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
end
local function open(path, ft)
  vim.cmd("enew")
  vim.cmd.edit(vim.fn.fnameescape(path))
  vim.bo.filetype = ft
  return vim.api.nvim_get_current_buf()
end
local function output()
  local lines = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "terminal" then
      vim.list_extend(lines, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    end
  end
  local context = vim.fn.getqflist({ context = 0 }).context
  if type(context) == "table" and context.output then table.insert(lines, context.output) end
  return table.concat(lines, "\n")
end
local function run(action, buf, expected)
  local count = #warnings
  A.invoke(action, buf)
  local ok = vim.wait(30000, function() return output():find(expected, 1, true) ~= nil or (#warnings > count and not warnings[#warnings]:find("quickfix entries", 1, true)) end, 20)
  assert(ok and output():find(expected, 1, true), action .. ": " .. table.concat(warnings, "\n") .. "\n" .. output())
  assert(vim.wait(10000, function()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      local job = vim.b[b].terminal_job_id
      if job and vim.fn.jobwait({ job }, 0)[1] == -1 then return false end
    end
    return true
  end, 20), "Task did not exit")
  vim.wait(50, function() return false end, 10)
  local win = vim.fn.bufwinid(buf)
  if win > 0 then vim.api.nvim_set_current_win(win) else vim.api.nvim_set_current_buf(buf) end
end
local function scenario(name, fn)
  warnings = {}; fn(); print("PASS " .. name)
end

scenario("shared mappings and Russian aliases", function()
  for _, ft in ipairs({ "python", "c", "cpp", "rust" }) do
    vim.api.nvim_set_current_buf(vim.api.nvim_create_buf(true, false)); vim.bo.filetype = ft
    for _, item in ipairs(A.catalog) do
      assert(vim.fn.maparg("<leader>" .. item[2], item[4] or "n", false, true).desc == item[3], ft .. " " .. item[2])
    end
    assert(vim.fn.maparg("<leader>кк", "n", false, true).desc == "Run project / selected target")
    assert(#A.help(ft) > 10)
  end
end)

scenario("Python save scope and project-local history", function()
  local first, second = base .. "/py-a", base .. "/py-b"
  write(first .. "/.git/HEAD", { "fixture" }); write(second .. "/.git/HEAD", { "fixture" })
  write(first .. "/main.py", { 'print("old")' }); write(first .. "/helper.py", { "value = 0" })
  write(second .. "/main.py", { 'print("PROJECT_B")' })
  local helper = open(first .. "/helper.py", "python")
  vim.api.nvim_buf_set_lines(helper, 0, -1, false, { "value = 42" })
  local other = open(second .. "/main.py", "python")
  vim.api.nvim_buf_set_lines(other, 0, -1, false, { 'print("PROJECT_B_CHANGED")' })
  local main = open(first .. "/main.py", "python")
  vim.api.nvim_buf_set_lines(main, 0, -1, false, { 'print("PROJECT_A_SAVED")' })
  run("run", main, "PROJECT_A_SAVED")
  assert(vim.fn.readfile(first .. "/helper.py")[1] == "value = 42")
  assert(vim.bo[other].modified, "Unrelated project was saved")
  A.invoke("run_last", other)
  assert(warnings[#warnings]:find("No previous run", 1, true))
  run("run", other, "PROJECT_B_CHANGED")
  vim.api.nvim_buf_set_lines(main, 0, -1, false, { 'print("PROJECT_A_REPEAT")' })
  run("run_last", main, "PROJECT_A_REPEAT")
end)

scenario("save failure aborts execution", function()
  local path = base .. "/readonly/main.py"
  write(path, { 'print("DO_NOT_RUN")' })
  local buf = open(path, "python")
  vim.bo[buf].readonly = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { 'print("UNSAVED")' })
  A.invoke("run", buf)
  assert(warnings[#warnings]:find("Could not save", 1, true))
  assert(not output():find("UNSAVED", 1, true))
  vim.bo[buf].readonly = false; vim.bo[buf].modified = false
end)

scenario("pytest file, nearest, repeat and interpreter consistency", function()
  if vim.system({ "python3", "-c", "import pytest" }):wait().code ~= 0 then
    print("SKIP pytest execution: install pytest or run this suite with uv --with pytest")
    return
  end
  local dir = base .. "/pytest"
  write(dir .. "/pytest.ini", { "[pytest]" })
  write(dir .. "/test_sample.py", { "def test_first():", "    assert True", "", "def test_second():", "    assert True" })
  local buf = open(dir .. "/test_sample.py", "python")
  run("test_file", buf, "2 passed")
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  run("test_nearest", buf, "1 passed")
  run("test_last", buf, "1 passed")
  local cmd = require("rub.lang.python").python(A.context(buf))
  assert(vim.system(vim.list_extend(cmd, { "-c", "import pytest" })):wait().code == 0)
end)

scenario("C/C++ standalone and failed build", function()
  local c = base .. "/single/main.c"
  write(c, { '#include <stdio.h>', 'int main(void) { puts("C_RUN_OK"); return 0; }' })
  run("run_file", open(c, "c"), "C_RUN_OK")
  local cpp = base .. "/single/main.cpp"
  write(cpp, { '#include <iostream>', 'int main() { std::cout << "CPP_RUN_OK\\n"; }' })
  local buf = open(cpp, "cpp")
  run("run", buf, "CPP_RUN_OK")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { 'this cannot compile' })
  run("run_file", buf, "error:")
  assert(not output():find("CPP_RUN_OK", 1, true), "Ran stale executable")
end)

scenario("Make and CMake projects", function()
  local make = base .. "/make"
  write(make .. "/Makefile", { 'all:', '\t@echo MAKE_BUILD_OK', 'run:', '\t@echo MAKE_RUN_OK', 'test:', '\t@echo MAKE_TEST_OK' })
  write(make .. "/src/main.c", { 'int main(void) { return 0; }' })
  local mb = open(make .. "/src/main.c", "c")
  run("run", mb, "MAKE_RUN_OK"); run("build", mb, "MAKE_BUILD_OK"); run("test_all", mb, "MAKE_TEST_OK")
  local cmake = base .. "/cmake"
  write(cmake .. "/CMakeLists.txt", { 'cmake_minimum_required(VERSION 3.20)', 'project(action_fixture C)',
    'add_subdirectory(src)', 'set_target_properties(app PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/custom")',
    'enable_testing()', 'add_test(NAME smoke COMMAND app)' })
  write(cmake .. "/src/CMakeLists.txt", { 'add_executable(app main.c)' })
  write(cmake .. "/src/main.c", { '#include <stdio.h>', 'int main(void) { puts("CMAKE_APP_OK"); return 0; }' })
  local cb = open(cmake .. "/src/main.c", "c")
  run("run", cb, "CMAKE_APP_OK"); run("test_all", cb, "100% tests passed")
end)

scenario("trusted config, target selection and shell quoting", function()
  local dir = base .. "/config"
  write(dir .. "/main.py", { 'print("unused")' })
  local path = dir .. "/.nvim/tasks.json"
  write(path, { vim.json.encode({ python = { targets = {
    { name = "one", argv = { "python3", "-c", 'print("CONFIG_ONE")' } },
    { name = "two", argv = { "python3", "-c", 'import sys; print(sys.argv[1])', "ARG ' $ () TWO" } },
  } } }) })
  local buf = open(dir .. "/main.py", "python")
  local old_read, old_select = vim.secure.read, vim.ui.select
  vim.secure.read = function(p) assert(p == path); return table.concat(vim.fn.readfile(p), "\n") end
  vim.ui.select = function(items, _, done) done(items[2]) end
  A.invoke("select", buf)
  vim.ui.select = function() error("Selection should be remembered") end
  run("run", buf, "ARG ' $ () TWO")
  vim.secure.read = function() return nil end
  A.invoke("run", buf)
  assert(warnings[#warnings]:find("not trusted", 1, true))
  vim.secure.read, vim.ui.select = old_read, old_select
end)

scenario("ambiguous build system requires explicit selection", function()
  local dir = base .. "/both"
  write(dir .. "/CMakeLists.txt", { "# Deliberately not configured" })
  write(dir .. "/Makefile", { "run:", "\t@echo EXPLICIT_MAKE_OK" })
  write(dir .. "/main.c", { "int main(void) { return 0; }" })
  local buf = open(dir .. "/main.c", "c")
  A.invoke("run", buf)
  assert(warnings[#warnings]:find("Both Make and CMake", 1, true))
  local path = dir .. "/.nvim/tasks.json"
  write(path, { '{"c_cpp":{"build_system":"make"}}' })
  local read = vim.secure.read
  vim.secure.read = function(p) assert(p == path); return table.concat(vim.fn.readfile(p), "\n") end
  run("run", buf, "EXPLICIT_MAKE_OK")
  vim.secure.read = read
end)

scenario("Rust Cargo run, exact tests and integration targets", function()
  local dir = base .. "/rust"
  write(dir .. "/Cargo.toml", { '[package]', 'name = "action_fixture"', 'version = "0.1.0"', 'edition = "2021"',
    '[[test]]', 'name = "custom-integration-name"', 'path = "tests/smoke.rs"' })
  write(dir .. "/src/main.rs", { 'fn main() { println!("RUST_RUN_OK"); }',
    '#[cfg(test)] mod tests {', '#[test]', 'fn smoke() { assert!(true); }', '}' })
  write(dir .. "/tests/smoke.rs", { '#[test]', 'fn integration() { assert!(true); }' })
  local buf = open(dir .. "/src/main.rs", "rust")
  run("run", buf, "RUST_RUN_OK")
  vim.api.nvim_win_set_cursor(0, { 4, 0 })
  run("test_nearest", buf, "tests::smoke ... ok")
  A.invoke("test_file", buf)
  assert(vim.wait(10000, function() return #warnings > 0 end, 20))
  assert(warnings[#warnings]:find("integration-test", 1, true))
  local test = open(dir .. "/tests/smoke.rs", "rust")
  run("test_file", test, "integration ... ok")
  run("test_last", test, "integration ... ok")
end)

scenario("debug builds resolve real executables before launch", function()
  local previous = package.loaded["rub.dap"]
  local launched
  package.loaded["rub.dap"] = {
    continue_session = function() return false end,
    launch_native = function(ctx, program, args, cleanup)
      assert(vim.fn.executable(program) == 1, "Debug executable does not exist")
      launched = { ctx = ctx, program = program, args = args }
      if cleanup then cleanup() end
    end,
  }
  local c = open(base .. "/single/main.c", "c")
  A.invoke("debug", c)
  assert(vim.wait(10000, function() return launched ~= nil end, 20), table.concat(warnings, "\n"))
  assert(vim.fn.filereadable(launched.program) == 0, "Temporary debug binary was not cleaned")
  launched = nil
  local rust = open(base .. "/rust/src/main.rs", "rust")
  vim.api.nvim_win_set_cursor(0, { 4, 0 })
  A.invoke("debug_test", rust)
  assert(vim.wait(15000, function() return launched ~= nil end, 20), table.concat(warnings, "\n"))
  assert(launched.args[1] == "tests::smoke" and launched.args[2] == "--exact")
  package.loaded["rub.dap"] = previous
end)
vim.fn.delete(base, "rf")
print("All action integration tests passed")
vim.cmd("qa!")
