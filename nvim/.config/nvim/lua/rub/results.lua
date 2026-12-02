-- Background checks publish one quickfix list per invocation, including raw output.
local M = { running = {} }
local function severity(value)
  return value == 'error' and 'E' or value == 'warning' and 'W' or 'I'
end
local function absolute(path, cwd)
  return path:sub(1, 1) == '/' and path or vim.fs.normalize(cwd .. '/' .. path)
end
function M.parse(format, output, cwd, efm)
  local items = {}
  if format == 'pyright' or format == 'ruff' then
    local ok, data = pcall(vim.json.decode, output)
    if not ok then return items end
    for _, d in ipairs(format == 'pyright' and (data.generalDiagnostics or {}) or data) do
      local py = format == 'pyright'
      local pos = py and d.range.start or d.location
      table.insert(items, { filename = absolute(py and d.file or d.filename, cwd),
        lnum = py and pos.line + 1 or pos.row, col = py and pos.character + 1 or pos.column,
        type = severity(d.severity or 'warning'), text = (d.code and d.code .. ': ' or '') .. d.message })
    end
  elseif format == 'cargo' then
    for line in output:gmatch('[^\n]+') do
      local ok, data = pcall(vim.json.decode, line)
      if ok and data.reason == 'compiler-message' then
        local d = data.message
        local span
        for _, s in ipairs(d.spans or {}) do if s.is_primary then span = s; break end end
        if span then
          table.insert(items, { filename = absolute(span.file_name, cwd), lnum = span.line_start,
            col = span.column_start, type = severity(d.level),
            text = (d.code and d.code.code .. ': ' or '') .. d.message })
        end
      end
    end
  else
    local previous = vim.fn.getcwd()
    -- chdir preserves the existing global/tab/window scope; restore even on parse failure.
    vim.fn.chdir(cwd)
    local ok, parsed = pcall(vim.fn.getqflist, { lines = vim.split(output, '\n'), efm = efm or vim.o.errorformat })
    vim.fn.chdir(previous)
    if not ok then error(parsed) end
    for _, item in ipairs(parsed.items) do if item.valid == 1 then table.insert(items, item) end end
  end
  return items
end
function M.start(ctx, task, key)
  local cwd = task.cwd or ctx.root
  local efm = task.errorformat or (ctx.buf and vim.bo[ctx.buf].errorformat or vim.o.errorformat)
  local state = { output = {}, cancelled = false }
  M.running[key] = state
  vim.fn.setqflist({}, ' ', { title = ctx.ft .. ': ' .. (ctx.result_action or 'check') .. ' — ' .. cwd,
    context = { root = cwd, running = true } })
  local id = vim.fn.getqflist({ id = 0 }).id
  local items = {}
  local steps = vim.deepcopy(task.before or {})
  table.insert(steps, task.argv)
  local function finish(code)
    M.running[key] = nil
    local output = table.concat(state.output, '\n')
    if code ~= 0 and #items == 0 then
      table.insert(items, { text = 'Command failed (exit ' .. code .. '). Full output: :ProjectOutput', valid = 0 })
    end
    vim.fn.setqflist({}, 'r', { id = id, items = items,
      context = { root = cwd, output = output, exit_code = code, running = false } })
    if vim.fn.getqflist({ id = 0 }).id == id and #items > 0 then
      local win = vim.api.nvim_get_current_win()
      vim.cmd('botright copen 10')
      if vim.api.nvim_win_is_valid(win) then vim.api.nvim_set_current_win(win) end
    end
    vim.notify((ctx.result_action or 'check') .. ': exit ' .. code .. ', ' .. #items .. ' quickfix entries. :ProjectOutput for full output')
    if task.cleanup then task.cleanup() end
    if task.on_exit then task.on_exit(code) end
  end
  local function step(index)
    local argv = steps[index]
    table.insert(state.output, '$ ' .. table.concat(argv, ' '))
    local ok, process = pcall(vim.system, argv, { cwd = cwd, text = true, env = { NO_COLOR = '1', CARGO_TERM_COLOR = 'never' } }, function(result)
      vim.schedule(function()
        local output = (result.stdout or '') .. '\n' .. (result.stderr or '')
        table.insert(state.output, output)
        local parsed_ok, parsed = pcall(M.parse, index == #steps and task.result_format or nil,
          task.result_format and index == #steps and (result.stdout or '') or output, cwd, efm)
        if parsed_ok then vim.list_extend(items, parsed)
        else table.insert(state.output, 'Cannot parse diagnostics: ' .. tostring(parsed)) end
        if result.code == 0 and not state.cancelled and index < #steps then step(index + 1)
        else finish(state.cancelled and 130 or result.code) end
      end)
    end)
    if ok then state.process = process
    else table.insert(state.output, tostring(process)); finish(127) end
  end
  step(1)
end
function M.stop(key)
  local state = M.running[key]
  if state then
    state.cancelled = true
    if state.process then state.process:kill(15) end
  end
end
function M.output()
  local context = vim.fn.getqflist({ context = 0 }).context
  if type(context) ~= 'table' or not context.output then
    vim.notify('No completed project check selected in quickfix'); return
  end
  vim.cmd('botright new')
  vim.bo.buftype, vim.bo.bufhidden, vim.bo.swapfile = 'nofile', 'wipe', false
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(context.output, '\n'))
  vim.bo.modifiable = false
end
return M
