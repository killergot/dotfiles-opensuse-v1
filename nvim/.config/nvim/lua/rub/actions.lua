-- Shared language action contract. Providers never choose their own key bindings.
local M = {}
local providers, selected, history, terminals = {}, {}, {}, {}
local output_win
local selection_path = vim.fn.stdpath("state") .. "/rub-actions/targets.json"
do
  local ok, data = pcall(function() return vim.json.decode(table.concat(vim.fn.readfile(selection_path), "\n")) end)
  if ok and type(data) == "table" then selected = data end
end
local catalog = {
  { "run", "rr", "Run project / selected target" },
  { "run_file", "rf", "Run current file" },
  { "select", "rs", "Select run target" },
  { "run_last", "rl", "Repeat last run" },
  { "build", "rb", "Build project" },
  { "check", "rc", "Check code" },
  { "lint", "rC", "Lint project" },
  { "test_all", "ta", "Test project" },
  { "test_file", "tf", "Test current file" },
  { "test_nearest", "tt", "Test nearest" },
  { "test_last", "tl", "Repeat last test" },
  { "debug", "dc", "Start / continue debugger" },
  { "debug_test", "dt", "Debug nearest test" },
  { "debug_class", "dC", "Debug test class" },
  { "print", "dp", "Insert debug print" },
  { "print_visual", "dp", "Insert debug print for selection", "v" },
  { "print_remove", "dP", "Remove debug prints" },
  { "print_format", "df", "Insert debug print with format" },
  { "trace", "dT", "Insert trace print" },
  { "format", "f", "Format file" },
  { "hints", "lh", "Toggle inlay hints" },
}
M.catalog = catalog

function M.warn(message)
  vim.notify(message, vim.log.levels.WARN)
end

function M.inside(path, root)
  return path == root or path:sub(1, #root + 1) == root .. "/"
end

function M.root(file, markers)
  local marker = vim.fs.find(markers, { path = vim.fs.dirname(file), upward = true })[1]
  return marker and vim.fs.dirname(marker) or vim.fs.dirname(file)
end

function M.context(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local provider = providers[vim.bo[buf].filetype]
  if not provider then return end
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" then M.warn("Save and name the file first"); return end
  file = vim.fs.normalize(file)
  local root = provider.root(file)
  -- Explicit task configuration can live above a package in a monorepo.
  local config_file = vim.fs.find(".nvim/tasks.json", { path = vim.fs.dirname(file), upward = true })[1]
  if config_file then root = vim.fs.dirname(vim.fs.dirname(config_file)) end
  return { buf = buf, file = file, root = root, ft = vim.bo[buf].filetype, provider = provider }
end

function M.save(ctx)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and vim.bo[buf].modified then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= "" and M.inside(vim.fs.normalize(name), ctx.root) then
        local ok, err = pcall(vim.api.nvim_buf_call, buf, function() vim.cmd("update") end)
        if not ok then M.warn("Could not save " .. name .. ": " .. tostring(err)); return false end
      end
    end
  end
  return true
end

local function key(ctx)
  return ctx.root .. "\n" .. ctx.provider.filetypes[1]
end

local function argv_valid(argv)
  if type(argv) ~= "table" or not vim.islist(argv) or #argv == 0 then return false end
  for _, arg in ipairs(argv) do if type(arg) ~= "string" then return false end end
  return argv[1] ~= ""
end

local function expand(value, ctx)
  return (value:gsub("%${root}", function() return ctx.root end)
    :gsub("%${file}", function() return ctx.file end))
end

-- JSON is data, but its commands can execute code: use Neovim's trusted-file reader.
function M.config(ctx)
  local path = ctx.root .. "/.nvim/tasks.json"
  if vim.fn.filereadable(path) == 0 then return {} end
  local text = vim.secure.read(path)
  if not text then error("Project tasks were not trusted: " .. path) end
  local ok, data = pcall(vim.json.decode, text)
  if not ok or type(data) ~= "table" then error("Invalid task JSON: " .. path) end
  local section = data[ctx.ft] or ((ctx.ft == "c" or ctx.ft == "cpp") and data.c_cpp) or {}
  if type(section) ~= "table" then error("Invalid language section in " .. path) end
  return section
end

function M.config_task(ctx, task)
  if type(task) ~= "table" or not argv_valid(task.argv) then error("Task requires argv: a nonempty array of strings") end
  local result = vim.deepcopy(task)
  result.argv = vim.tbl_map(function(arg) return expand(arg, ctx) end, result.argv)
  if result.before then
    if not vim.islist(result.before) then error("Task before must be an array of argv arrays") end
    for i, argv in ipairs(result.before) do
      if not argv_valid(argv) then error("Invalid task before command") end
      result.before[i] = vim.tbl_map(function(arg) return expand(arg, ctx) end, argv)
    end
  end
  result.cwd = expand(result.cwd or ctx.root, ctx)
  if result.cwd:sub(1, 1) ~= "/" then result.cwd = ctx.root .. "/" .. result.cwd end
  if result.debug then
    result.debug = vim.deepcopy(result.debug)
    if result.debug.program then result.debug.program = expand(result.debug.program, ctx) end
  end
  return result
end

function M.choose(ctx, targets, force, callback)
  if #targets == 0 then M.warn("No runnable targets; configure .nvim/tasks.json"); return end
  local saved = selected[key(ctx)]
  if not force then
    for _, target in ipairs(targets) do
      if target.name == saved or (#targets == 1) then callback(target); return end
    end
  end
  vim.ui.select(targets, { prompt = "Run target:", format_item = function(t) return t.name end }, function(target)
    if not target then return end
    selected[key(ctx)] = target.name
    local ok, err = pcall(function()
      vim.fn.mkdir(vim.fs.dirname(selection_path), "p")
      vim.fn.writefile({ vim.json.encode(selected) }, selection_path)
    end)
    if not ok then M.warn("Could not persist target selection: " .. tostring(err)) end
    callback(target)
  end)
end

function M.select(ctx, force, callback)
  local config = M.config(ctx)
  if config.targets then
    local targets = {}
    local names = {}
    for _, target in ipairs(config.targets) do
      if type(target.name) ~= "string" or names[target.name] then error("Targets need unique names") end
      names[target.name] = true
      table.insert(targets, M.config_task(ctx, target))
    end
    M.choose(ctx, targets, force, callback)
  elseif ctx.provider.targets then
    ctx.provider.targets(ctx, function(targets) M.choose(ctx, targets, force, callback) end)
  else
    M.warn("Configure run targets in .nvim/tasks.json")
  end
end

local function command(argv)
  assert(argv_valid(argv), "Invalid command argv")
  return table.concat(vim.tbl_map(vim.fn.shellescape, argv), " ")
end

function M.task(ctx, task, kind)
  if not M.save(ctx) then return end
  local id = key(ctx)
  local results = require("rub.results")
  if results.running[id] then M.warn("A project check is running; use :ProjectStop first"); return end
  local old = terminals[id]
  if old and vim.fn.jobwait({ old.job }, 0)[1] == -1 then
    M.warn("A project task is still running; stop it with Ctrl-C first")
    return
  end
  if ctx.result_action then return results.start(ctx, task, id) end
  local steps = {}
  for _, argv in ipairs(task.before or {}) do table.insert(steps, command(argv)) end
  table.insert(steps, command(task.argv))
  local source_win = vim.api.nvim_get_current_win()
  if old and vim.api.nvim_win_is_valid(old.win) and vim.api.nvim_win_get_buf(old.win) == old.buf then
    vim.api.nvim_set_current_win(old.win)
  elseif output_win and vim.api.nvim_win_is_valid(output_win)
      and vim.b[vim.api.nvim_win_get_buf(output_win)].rub_source_buf then
    vim.api.nvim_set_current_win(output_win)
  else
    vim.cmd("botright 12split")
  end
  vim.cmd("enew")
  vim.bo.bufhidden = "hide"
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  output_win = win
  if old and vim.api.nvim_buf_is_valid(old.buf) then pcall(vim.api.nvim_buf_delete, old.buf, { force = true }) end
  local job = vim.fn.jobstart({ "sh", "-c", table.concat(steps, " && ") }, {
    term = true, cwd = task.cwd or ctx.root,
    on_exit = function(_, code)
      vim.schedule(function()
        if task.cleanup then task.cleanup() end
        if task.on_exit then task.on_exit(code) end
      end)
    end,
  })
  if job <= 0 then
    if task.cleanup then task.cleanup() end
    M.warn("Could not start project terminal")
    return
  end
  terminals[id] = { job = job, buf = buf, win = win }
  if kind then
    history[id] = history[id] or {}
    history[id][kind] = { ctx = vim.deepcopy(ctx), task = vim.deepcopy(task) }
  end
  vim.b[buf].rub_source_buf = ctx.buf
  vim.b[buf].rub_source_win = source_win
  vim.cmd("startinsert")
  return job
end

-- Metadata/build jobs run asynchronously; all UI callbacks return to the main loop.
function M.capture(ctx, argv, callback)
  local ok, err = pcall(vim.system, argv, { cwd = ctx.root, text = true }, function(result)
    vim.schedule(function()
      if result.code ~= 0 then
        M.warn(table.concat(argv, " ") .. " failed:\n" .. (result.stderr or "") .. (result.stdout or ""))
        return
      end
      local success, failure = pcall(callback, result.stdout)
      if not success then M.warn(tostring(failure)) end
    end)
  end)
  if not ok then M.warn(tostring(err)) end
end

function M.repeat_task(ctx, kind)
  local previous = (history[key(ctx)] or {})[kind]
  if not previous then M.warn("No previous " .. kind .. " in this project"); return end
  M.task(previous.ctx, previous.task, kind)
end

function M.invoke(action, buf)
  local ctx = M.context(buf)
  if not ctx then return end
  if action == "build" or action == "check" or action == "lint" then ctx.result_action = action end
  local ok, err = pcall(function()
    if action == "run_last" or action == "test_last" then
      M.repeat_task(ctx, action == "run_last" and "run" or "test")
      return
    end
    if action == "select" then
      M.select(ctx, true, function(target) vim.notify("Selected: " .. target.name) end)
      return
    end
    local is_task = action == "run" or action == "run_file" or action == "build" or action == "check"
      or action == "lint" or action:match("^test_")
    if is_task and not M.save(ctx) then return end
    local overrides = is_task and (M.config(ctx).actions or {}) or {}
    if overrides[action] then
      M.task(ctx, M.config_task(ctx, overrides[action]), action:match("^test") and "test"
        or ((action == "run" or action == "run_file") and "run" or nil))
      return
    end
    if action == "run" then
      M.select(ctx, false, function(target) M.task(ctx, target, "run") end)
      return
    end
    local handler = ctx.provider.actions[action]
    if handler then handler(ctx) else M.warn("Action not supported for " .. ctx.ft .. ": " .. action) end
  end)
  if not ok then M.warn(tostring(err)) end
end

function M.register(spec)
  assert(spec.filetypes and spec.root and spec.actions, "Language provider needs filetypes, root, actions")
  for _, ft in ipairs(spec.filetypes) do providers[ft] = spec end
  local group = vim.api.nvim_create_augroup("rub_actions_" .. spec.filetypes[1], { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group, pattern = spec.filetypes,
    callback = function(event)
      -- All action keys retain their meaning; unsupported actions explain what is missing.
      for _, item in ipairs(catalog) do
        vim.keymap.set(item[4] or "n", "<leader>" .. item[2], function() M.invoke(item[1], event.buf) end,
          { buffer = event.buf, desc = item[3] })
      end
      for name, action in pairs(spec.commands or {}) do
        vim.api.nvim_buf_create_user_command(event.buf, name, function() M.invoke(action, event.buf) end, {})
      end
    end,
  })
end

function M.help(ft)
  local provider = providers[ft]
  if not provider then return {} end
  local lines = { "Project actions (<leader> = Space)", "" }
  for _, item in ipairs(catalog) do
    local supported = provider.actions[item[1]] or item[1] == "run" or item[1] == "select"
      or item[1] == "run_last" or item[1] == "test_last"
    if supported then table.insert(lines, (item[4] == "v" and "visual " or "") .. "<leader>" .. item[2] .. "  " .. item[3]) end
  end
  vim.list_extend(lines, { "", "Project settings: .nvim/tasks.json", "Ctrl-C: stop; Ctrl-\\ Ctrl-N: terminal normal mode", "" })
  vim.list_extend(lines, provider.notes or {})
  return lines
end

for name, action in pairs({ ProjectRun = "run", ProjectRunFile = "run_file", ProjectSelect = "select",
  ProjectRunLast = "run_last", ProjectBuild = "build", ProjectCheck = "check", ProjectLint = "lint",
  ProjectTest = "test_all", ProjectTestFile = "test_file", ProjectTestNearest = "test_nearest",
  ProjectTestLast = "test_last", ProjectDebug = "debug" }) do
  vim.api.nvim_create_user_command(name, function() M.invoke(action) end, {})
end

vim.api.nvim_create_user_command("ProjectOutput", function() require("rub.results").output() end, {})
vim.api.nvim_create_user_command("ProjectStop", function()
  local ctx = M.context()
  if ctx then require("rub.results").stop(key(ctx)) end
end, {})
return M
