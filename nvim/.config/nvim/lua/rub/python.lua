local dap = require("rub.dap")

local function apply_python_highlights()
  local keyword_pink = "#e78ac3"
  local class_green = "#9ccc9c"

  local keyword_groups = {
    "pythonStatement",
    "pythonConditional",
    "pythonRepeat",
    "pythonException",
    "pythonInclude",
    "pythonOperator",
    "pythonAsync",
    "@keyword.python",
    "@keyword.conditional.python",
    "@keyword.repeat.python",
    "@keyword.return.python",
    "@keyword.exception.python",
    "@keyword.import.python",
    "@keyword.operator.python",
    "@keyword.function.python",
  }

  local class_groups = {
    "pythonClass",
    "pythonType",
    "pythonExceptions",
    "@type.python",
    "@type.definition.python",
    "@constructor.python",
    "@lsp.type.class.python",
    "@lsp.type.type.python",
  }

  for _, group in ipairs(keyword_groups) do
    vim.api.nvim_set_hl(0, group, { fg = keyword_pink })
  end

  for _, group in ipairs(class_groups) do
    vim.api.nvim_set_hl(0, group, { fg = class_green })
  end
end

apply_python_highlights()

local python_highlights_group = vim.api.nvim_create_augroup("rub_python_highlights", { clear = true })

vim.api.nvim_create_autocmd("ColorScheme", {
  group = python_highlights_group,
  callback = apply_python_highlights,
})

vim.api.nvim_create_autocmd("FileType", {
  group = python_highlights_group,
  pattern = "python",
  callback = apply_python_highlights,
})

vim.api.nvim_create_autocmd("LspAttach", {
  group = python_highlights_group,
  callback = function(event)
    if vim.bo[event.buf].filetype == "python" then
      apply_python_highlights()
    end
  end,
})

local function current_python_file()
  local file = vim.api.nvim_buf_get_name(0)

  if file == "" then
    vim.notify("Save the Python file before running pytest", vim.log.levels.WARN)
    return
  end

  return file
end

local function python_project_root(file)
  return vim.fs.root(vim.fs.dirname(file), {
    "pyproject.toml",
    "pytest.ini",
    "tox.ini",
    "setup.cfg",
    "setup.py",
    ".git",
  }) or vim.fs.dirname(file)
end

local function pytest_fallback_command(target)
  local target_arg = target and target ~= "" and (" " .. vim.fn.shellescape(target)) or ""
  local missing_message = vim.fn.shellescape(
    "Проблемы с доступом к pytest: `uv run pytest` и `pytest` не запустились."
  )

  return table.concat({
    "uv run pytest -vv" .. target_arg,
    "status=$?",
    'case "$status" in',
    "  126|127)",
    "    pytest" .. target_arg,
    "    status=$?",
    '    case "$status" in',
    "      126|127) printf '\\n%s\\n' " .. missing_message .. " ;;",
    "    esac",
    "    ;;",
    "esac",
    'exit "$status"',
  }, "\n")
end

local last_pytest_run = nil

local function run_pytest_target(target, cwd)
  last_pytest_run = {
    target = target,
    cwd = cwd,
  }

  vim.cmd("botright 12split")
  vim.cmd("enew")
  vim.bo.bufhidden = "wipe"
  vim.fn.termopen({ "sh", "-lc", pytest_fallback_command(target) }, {
    cwd = cwd,
  })
  vim.cmd("startinsert")
end

local function run_pytest_file()
  local file = current_python_file()

  if not file then
    return
  end

  run_pytest_target(file, python_project_root(file))
end

local function run_pytest_all()
  local file = current_python_file()

  if not file then
    return
  end

  run_pytest_target(nil, python_project_root(file))
end

local function run_pytest_last()
  if not last_pytest_run then
    vim.notify("No previous pytest run", vim.log.levels.WARN)
    return
  end

  run_pytest_target(last_pytest_run.target, last_pytest_run.cwd)
end

local function python_indent(line)
  return #(line:match("^%s*") or "")
end

local function python_test_at_or_after_cursor(lines, cursor_line)
  for lnum = cursor_line, math.min(#lines, cursor_line + 5) do
    local line = lines[lnum] or ""
    local test_name = line:match("^%s*async%s+def%s+(test[%w_]*)%s*%(")
      or line:match("^%s*def%s+(test[%w_]*)%s*%(")

    if test_name then
      return test_name, python_indent(line), lnum
    end

    if not line:match("^%s*@") and not line:match("^%s*$") then
      break
    end
  end
end

local function nearest_python_test_node()
  local file = current_python_file()

  if not file then
    return
  end

  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local test_name, test_indent, test_line = python_test_at_or_after_cursor(lines, cursor_line)

  if not test_name then
    for lnum = cursor_line, 1, -1 do
      local line = lines[lnum] or ""

      local function_name = line:match("^%s*async%s+def%s+([%a_][%w_]*)%s*%(")
        or line:match("^%s*def%s+([%a_][%w_]*)%s*%(")

      if function_name and function_name:match("^test") then
        test_name = function_name
        test_indent = python_indent(line)
        test_line = lnum
        break
      elseif function_name then
        vim.notify("No pytest test found near cursor", vim.log.levels.WARN)
        return
      end

      local class_name = line:match("^%s*class%s+(Test[%w_]*)%s*[%(:]")
      if class_name then
        return file .. "::" .. class_name
      end
    end
  end

  if not test_name then
    vim.notify("No pytest test found near cursor", vim.log.levels.WARN)
    return
  end

  for lnum = test_line - 1, 1, -1 do
    local line = lines[lnum] or ""
    local class_name = line:match("^%s*class%s+(Test[%w_]*)%s*[%(:]")

    if class_name and python_indent(line) < test_indent then
      return file .. "::" .. class_name .. "::" .. test_name
    end
  end

  return file .. "::" .. test_name
end

local function run_pytest_nearest()
  local file = current_python_file()
  local node = nearest_python_test_node()

  if not file or not node then
    return
  end

  run_pytest_target(node, python_project_root(file))
end

vim.api.nvim_create_user_command("PytestFile", run_pytest_file, {})
vim.api.nvim_create_user_command("PytestNearest", run_pytest_nearest, {})
vim.api.nvim_create_user_command("PytestAll", run_pytest_all, {})
vim.api.nvim_create_user_command("PytestLast", run_pytest_last, {})

local function trim_text(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function visual_selection_text()
  local start_pos = vim.fn.getpos("'<")
  local end_pos = vim.fn.getpos("'>")
  local start_line = start_pos[2]
  local end_line = end_pos[2]
  local start_col = start_pos[3]
  local end_col = end_pos[3]

  if start_line ~= end_line then
    vim.notify("Debug print selection must be one line", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_buf_get_lines(0, start_line - 1, start_line, false)[1] or ""
  return trim_text(line:sub(start_col, end_col)), end_line
end

local function python_indent_step()
  local width = vim.bo.shiftwidth

  if width <= 0 then
    width = vim.bo.tabstop
  end

  return vim.bo.expandtab and string.rep(" ", width) or "\t"
end

local function python_line_opens_block(line)
  local text = trim_text(line):gsub("%s+#.*$", "")
  return text:sub(-1) == ":"
end

local function insert_python_debug_print(expr, line_nr)
  expr = trim_text(expr or "")

  if expr == "" then
    vim.notify("No expression for debug print", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_buf_get_lines(0, line_nr - 1, line_nr, false)[1] or ""
  local indent = line:match("^%s*") or ""
  local replace_line = trim_text(line) == expr

  if not replace_line and python_line_opens_block(line) then
    indent = indent .. python_indent_step()
  end

  local debug_line = indent .. 'print(f"{' .. expr .. '=}")'

  if replace_line then
    vim.api.nvim_buf_set_lines(0, line_nr - 1, line_nr, false, { debug_line })
  else
    vim.api.nvim_buf_set_lines(0, line_nr, line_nr, false, { debug_line })
  end
end

local function insert_python_debug_print_word()
  insert_python_debug_print(vim.fn.expand("<cword>"), vim.api.nvim_win_get_cursor(0)[1])
end

local function insert_python_debug_print_selection()
  local expr, line_nr = visual_selection_text()

  if not expr then
    return
  end

  insert_python_debug_print(expr, line_nr)
end

local function is_python_debug_print_line(line)
  return trim_text(line):match([[^print%(%s*f["']{.+=}["']%)$]]) ~= nil
end

local function remove_python_debug_prints()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local kept = {}
  local removed = 0

  for _, line in ipairs(lines) do
    if is_python_debug_print_line(line) then
      removed = removed + 1
    else
      table.insert(kept, line)
    end
  end

  if removed == 0 then
    vim.notify("No Python debug prints found", vim.log.levels.INFO)
    return
  end

  vim.api.nvim_buf_set_lines(0, 0, -1, false, kept)
  vim.notify("Removed " .. removed .. " Python debug print" .. (removed == 1 and "" or "s"), vim.log.levels.INFO)
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "python",
  callback = function(event)
    vim.keymap.set("n", "<leader>ta", run_pytest_all, {
      buffer = event.buf,
      desc = "Pytest all",
    })

    vim.keymap.set("n", "<leader>tf", run_pytest_file, {
      buffer = event.buf,
      desc = "Pytest current file",
    })

    vim.keymap.set("n", "<leader>tl", run_pytest_last, {
      buffer = event.buf,
      desc = "Pytest last run",
    })

    vim.keymap.set("n", "<leader>tt", run_pytest_nearest, {
      buffer = event.buf,
      desc = "Pytest nearest test",
    })

    vim.keymap.set("n", "<leader>dp", insert_python_debug_print_word, {
      buffer = event.buf,
      desc = "Insert Python debug print",
    })

    vim.keymap.set("v", "<leader>dp", insert_python_debug_print_selection, {
      buffer = event.buf,
      desc = "Insert Python debug print",
    })

    vim.keymap.set("n", "<leader>dP", remove_python_debug_prints, {
      buffer = event.buf,
      desc = "Remove Python debug prints",
    })

    vim.keymap.set("n", "<leader>dt", dap.run_python(function()
      require("dap-python").test_method()
    end, "DAP pytest method"), {
      buffer = event.buf,
      desc = "DAP pytest nearest test",
    })

    vim.keymap.set("n", "<leader>dC", dap.run_python(function()
      require("dap-python").test_class()
    end, "DAP pytest class"), {
      buffer = event.buf,
      desc = "DAP pytest class",
    })
  end,
})
