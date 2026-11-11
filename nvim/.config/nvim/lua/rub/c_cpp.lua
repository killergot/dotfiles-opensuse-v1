local M = {}

local cpp_filetypes = {
  cpp = true,
  objcpp = true,
  cuda = true,
}

local c_cpp_filetypes = {
  c = true,
  cpp = true,
  objc = true,
  objcpp = true,
  cuda = true,
}

local treesitter_languages = {
  c = "c",
  cpp = "cpp",
  objc = "c",
  objcpp = "cpp",
  cuda = "cuda",
}

local function c_cpp_highlight_groups(language)
  return {
    keyword = {
      "cStatement",
      "cConditional",
      "cRepeat",
      "cLabel",
      "cOperator",
      "cppStatement",
      "cppAccess",
      "cppModifier",
      "cppCast",
      "cppExceptions",
      "@keyword." .. language,
      "@keyword.conditional." .. language,
      "@keyword.repeat." .. language,
      "@keyword.return." .. language,
      "@keyword.exception." .. language,
      "@keyword.operator." .. language,
      "@operator." .. language,
      "@lsp.type.keyword." .. language,
      "@lsp.type.operator." .. language,
    },
    preprocessor = {
      "cPreCondit",
      "cInclude",
      "cIncluded",
      "cDefine",
      "cMacro",
      "@keyword.directive." .. language,
      "@keyword.import." .. language,
      "@function.macro." .. language,
      "@constant.macro." .. language,
      "@lsp.type.macro." .. language,
    },
    type = {
      "cType",
      "cStructure",
      "cStorageClass",
      "cppStructure",
      "cppSTLtype",
      "cppSTLnamespace",
      "@type." .. language,
      "@type.builtin." .. language,
      "@type.definition." .. language,
      "@constructor." .. language,
      "@lsp.type.type." .. language,
      "@lsp.type.class." .. language,
      "@lsp.type.struct." .. language,
      "@lsp.type.enum." .. language,
      "@lsp.type.interface." .. language,
      "@lsp.type.typeParameter." .. language,
      "@lsp.type.namespace." .. language,
    },
    function_name = {
      "cFunction",
      "@function." .. language,
      "@function.call." .. language,
      "@function.method." .. language,
      "@function.method.call." .. language,
      "@method." .. language,
      "@method.call." .. language,
      "@lsp.type.function." .. language,
      "@lsp.type.method." .. language,
    },
    variable = {
      "@variable." .. language,
      "@variable.member." .. language,
      "@property." .. language,
      "@lsp.type.variable." .. language,
      "@lsp.type.property." .. language,
      "@lsp.type.field." .. language,
    },
    parameter = {
      "@variable.parameter." .. language,
      "@lsp.type.parameter." .. language,
    },
    constant = {
      "cConstant",
      "cNumbers",
      "cppSTLconstant",
      "@constant." .. language,
      "@constant.builtin." .. language,
      "@number." .. language,
      "@boolean." .. language,
      "@lsp.type.enumMember." .. language,
    },
    string = {
      "cString",
      "cCharacter",
      "@string." .. language,
      "@character." .. language,
    },
    comment = {
      "cComment",
      "cTodo",
      "@comment." .. language,
      "@comment.todo." .. language,
    },
  }
end

local function set_highlight_groups(groups, spec)
  for _, group in ipairs(groups) do
    vim.api.nvim_set_hl(0, group, spec)
  end
end

local function apply_c_cpp_highlights()
  local palette = {
    keyword = "#e78ac3",
    preprocessor = "#f0c674",
    type = "#9ccc9c",
    function_name = "#8ab4f8",
    variable = "#d6d6d6",
    parameter = "#c7b0e8",
    constant = "#f7b267",
    string = "#b8d68c",
    comment = "#7f8c8d",
    reference = "#3b4252",
    write_reference = "#4b3f2f",
  }

  for _, language in ipairs({ "c", "cpp" }) do
    local groups = c_cpp_highlight_groups(language)

    set_highlight_groups(groups.keyword, { fg = palette.keyword })
    set_highlight_groups(groups.preprocessor, { fg = palette.preprocessor })
    set_highlight_groups(groups.type, { fg = palette.type })
    set_highlight_groups(groups.function_name, { fg = palette.function_name })
    set_highlight_groups(groups.variable, { fg = palette.variable })
    set_highlight_groups(groups.parameter, { fg = palette.parameter, italic = true })
    set_highlight_groups(groups.constant, { fg = palette.constant })
    set_highlight_groups(groups.string, { fg = palette.string })
    set_highlight_groups(groups.comment, { fg = palette.comment, italic = true })
  end

  vim.api.nvim_set_hl(0, "LspReferenceText", { bg = palette.reference })
  vim.api.nvim_set_hl(0, "LspReferenceRead", { bg = palette.reference })
  vim.api.nvim_set_hl(0, "LspReferenceWrite", { bg = palette.write_reference })
end

local function start_c_cpp_treesitter(bufnr)
  local language = treesitter_languages[vim.bo[bufnr].filetype]

  if language and pcall(vim.treesitter.start, bufnr, language) then
    return
  end

  vim.bo[bufnr].syntax = vim.bo[bufnr].filetype
end

local function enable_document_highlight(bufnr, client)
  if not client or not client:supports_method("textDocument/documentHighlight", bufnr) then
    return
  end

  local group = vim.api.nvim_create_augroup("rub_c_cpp_document_highlight_" .. bufnr, { clear = true })

  vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
    group = group,
    buffer = bufnr,
    callback = vim.lsp.buf.document_highlight,
  })

  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufLeave" }, {
    group = group,
    buffer = bufnr,
    callback = vim.lsp.buf.clear_references,
  })
end

local function trim_text(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function current_language()
  return cpp_filetypes[vim.bo.filetype] and "cpp" or "c"
end

local function escape_c_string(text)
  return text:gsub("\\", "\\\\"):gsub('"', '\\"')
end

local function indent_step()
  local width = vim.bo.shiftwidth

  if width <= 0 then
    width = vim.bo.tabstop
  end

  return vim.bo.expandtab and string.rep(" ", width) or "\t"
end

local function line_opens_block(line)
  return trim_text(line):gsub("%s*//.*$", ""):sub(-1) == "{"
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

local function c_debug_print_line(expr, indent, printf_format)
  local label = escape_c_string(expr)

  if current_language() == "cpp" then
    return indent .. 'std::cerr << "DEBUG [" << __func__ << "]: ' .. label .. '=" << (' .. expr .. ") << std::endl;"
  end

  return indent .. 'printf("DEBUG [%s]: ' .. label .. "=" .. printf_format .. '\\n", __func__, ' .. expr .. ");"
end

local function trace_print_line(tag, number, indent)
  if current_language() == "cpp" then
    return indent .. 'std::cerr << "DEBUG TRACE ' .. tag .. number .. ' [" << __func__ << "]" << std::endl;'
  end

  return indent .. 'printf("DEBUG TRACE ' .. tag .. number .. ' [%s]\\n", __func__);'
end

local function insert_debug_print(expr, line_nr, printf_format)
  expr = trim_text(expr or "")
  printf_format = printf_format ~= "" and printf_format or "%d"

  if expr == "" then
    vim.notify("No expression for debug print", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_buf_get_lines(0, line_nr - 1, line_nr, false)[1] or ""
  local indent = line:match("^%s*") or ""
  local replace_line = trim_text(line) == expr

  if not replace_line and line_opens_block(line) then
    indent = indent .. indent_step()
  end

  local debug_line = c_debug_print_line(expr, indent, printf_format)

  if replace_line then
    vim.api.nvim_buf_set_lines(0, line_nr - 1, line_nr, false, { debug_line })
  else
    vim.api.nvim_buf_set_lines(0, line_nr, line_nr, false, { debug_line })
  end
end

local function insert_debug_print_word()
  insert_debug_print(vim.fn.expand("<cword>"), vim.api.nvim_win_get_cursor(0)[1], "%d")
end

local function insert_debug_print_selection()
  local expr, line_nr = visual_selection_text()

  if not expr then
    return
  end

  insert_debug_print(expr, line_nr, "%d")
end

local function insert_debug_print_with_format()
  local format = vim.fn.input("printf format: ", "%d")

  if format == "" then
    return
  end

  insert_debug_print(vim.fn.expand("<cword>"), vim.api.nvim_win_get_cursor(0)[1], format)
end

local function sanitize_c_line(line, state)
  local result = {}
  local index = 1
  local quote = nil
  local escaped = false

  while index <= #line do
    local char = line:sub(index, index)
    local next_char = line:sub(index + 1, index + 1)

    if state.in_block_comment then
      if char == "*" and next_char == "/" then
        state.in_block_comment = false
        index = index + 2
      else
        index = index + 1
      end
    elseif quote then
      if escaped then
        escaped = false
      elseif char == "\\" then
        escaped = true
      elseif char == quote then
        quote = nil
      end

      table.insert(result, " ")
      index = index + 1
    elseif char == "/" and next_char == "/" then
      break
    elseif char == "/" and next_char == "*" then
      state.in_block_comment = true
      index = index + 2
    elseif char == '"' or char == "'" then
      quote = char
      table.insert(result, " ")
      index = index + 1
    else
      table.insert(result, char)
      index = index + 1
    end
  end

  return table.concat(result)
end

local function brace_depths(lines)
  local state = { in_block_comment = false }
  local before = {}
  local after = {}
  local depth = 0

  for lnum, line in ipairs(lines) do
    before[lnum] = depth

    local code = sanitize_c_line(line, state)
    for char in code:gmatch(".") do
      if char == "{" then
        depth = depth + 1
      elseif char == "}" then
        depth = math.max(depth - 1, 0)
      end
    end

    after[lnum] = depth
  end

  return before, after
end

local function current_top_level_block(lines, cursor_line)
  local before, after = brace_depths(lines)
  local start_line = 1
  local end_line = #lines

  for lnum = cursor_line, 1, -1 do
    if before[lnum] == 0 and after[lnum] > 0 then
      start_line = lnum
      break
    end
  end

  for lnum = start_line + 1, #lines do
    if after[lnum] == 0 then
      end_line = lnum
      break
    end
  end

  return start_line, end_line
end

local function extract_trace_tag(line)
  return line:match("DEBUG TRACE ([A-Z]+)%d+")
end

local function trace_tag_name(index)
  local name = ""

  while index > 0 do
    local remainder = (index - 1) % 26
    name = string.char(65 + remainder) .. name
    index = math.floor((index - 1) / 26)
  end

  return name
end

local function trace_tag_for_block(lines, start_line, end_line)
  for lnum = start_line, end_line do
    local tag = extract_trace_tag(lines[lnum] or "")

    if tag then
      return tag
    end
  end
end

local function next_trace_tag(lines)
  local used = {}

  for _, line in ipairs(lines) do
    local tag = extract_trace_tag(line)

    if tag then
      used[tag] = true
    end
  end

  for index = 1, 702 do
    local tag = trace_tag_name(index)

    if not used[tag] then
      return tag
    end
  end

  return "DBG"
end

local function is_trace_print_line(line)
  local text = trim_text(line)

  return text:match('^printf%("DEBUG TRACE [A-Z]*%d+ %[%%s%]\\n", __func__%)%;$') ~= nil
    or text:match('^printf%("DEBUG TRACE %d+\\n"%)%;$') ~= nil
    or text:match('^std::cerr%s*<<%s*"DEBUG TRACE [A-Z]*%d+ %["%s*<<%s*__func__%s*<<%s*"%]"%s*<<%s*std::endl%;$') ~= nil
    or text:match('^std::cerr%s*<<%s*"DEBUG TRACE %d+"%s*<<%s*std::endl%;$') ~= nil
end

local function replace_trace_number(line, tag, number)
  if not is_trace_print_line(line) then
    return
  end

  return trace_print_line(tag, number, line:match("^%s*") or "")
end

local function renumber_trace_prints(start_line, end_line, tag)
  local lines = vim.api.nvim_buf_get_lines(0, start_line - 1, end_line, false)
  local next_number = 1
  local changed = false

  for index, line in ipairs(lines) do
    local updated = replace_trace_number(line, tag, next_number)

    if updated then
      lines[index] = updated
      next_number = next_number + 1
      changed = true
    end
  end

  if changed then
    vim.api.nvim_buf_set_lines(0, start_line - 1, end_line, false, lines)
  end
end

local function insert_trace_print()
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_buf_get_lines(0, cursor_line - 1, cursor_line, false)[1] or ""
  local indent = line:match("^%s*") or ""
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local start_line, end_line = current_top_level_block(lines, cursor_line)
  local tag = trace_tag_for_block(lines, start_line, end_line) or next_trace_tag(lines)

  if line_opens_block(line) then
    indent = indent .. indent_step()
  end

  vim.api.nvim_buf_set_lines(0, cursor_line, cursor_line, false, { trace_print_line(tag, 0, indent) })

  lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  start_line, end_line = current_top_level_block(lines, cursor_line + 1)
  renumber_trace_prints(start_line, end_line, tag)
end

local function is_debug_print_line(line)
  local text = trim_text(line)

  return text:match('^printf%("DEBUG %[%%s%]: .+\\n", __func__, .+%);$') ~= nil
    or text:match('^printf%("DEBUG: .+\\n", .+%);$') ~= nil
    or is_trace_print_line(line)
    or text:match('^std::cerr%s*<<%s*"DEBUG %["%s*<<%s*__func__%s*<<%s*"%]: .+="%s*<<.+std::endl%;$') ~= nil
    or text:match('^std::cerr%s*<<%s*"DEBUG: .+="%s*<<.+std::endl%;$') ~= nil
end

local function remove_debug_prints()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local kept = {}
  local removed = 0

  for _, line in ipairs(lines) do
    if is_debug_print_line(line) then
      removed = removed + 1
    else
      table.insert(kept, line)
    end
  end

  if removed == 0 then
    vim.notify("No C/C++ debug prints found", vim.log.levels.INFO)
    return
  end

  vim.api.nvim_buf_set_lines(0, 0, -1, false, kept)
  vim.notify("Removed " .. removed .. " C/C++ debug print" .. (removed == 1 and "" or "s"), vim.log.levels.INFO)
end

local function lsp_can_format(bufnr)
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    if client:supports_method("textDocument/formatting", bufnr) then
      return true
    end
  end

  return false
end

local function clang_format_buffer()
  local file = vim.api.nvim_buf_get_name(0)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local command = { "clang-format" }

  if file ~= "" then
    table.insert(command, "--assume-filename")
    table.insert(command, file)
  end

  local formatted = vim.fn.systemlist(command, lines)

  if vim.v.shell_error ~= 0 then
    vim.notify("clang-format failed: " .. table.concat(formatted, "\n"), vim.log.levels.ERROR)
    return
  end

  vim.api.nvim_buf_set_lines(0, 0, -1, false, formatted)
end

local function format_buffer()
  local bufnr = vim.api.nvim_get_current_buf()

  if lsp_can_format(bufnr) then
    vim.lsp.buf.format({ bufnr = bufnr, async = false })
    return
  end

  if vim.fn.executable("clang-format") == 1 then
    clang_format_buffer()
    return
  end

  vim.notify("No LSP formatter or clang-format found for C/C++", vim.log.levels.WARN)
end

function M.setup()
  local group = vim.api.nvim_create_augroup("rub_c_cpp", { clear = true })

  apply_c_cpp_highlights()

  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = apply_c_cpp_highlights,
  })

  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(event)
      if not c_cpp_filetypes[vim.bo[event.buf].filetype] then
        return
      end

      apply_c_cpp_highlights()
      enable_document_highlight(event.buf, vim.lsp.get_client_by_id(event.data.client_id))
    end,
  })

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "c", "cpp", "objc", "objcpp", "cuda" },
    callback = function(event)
      apply_c_cpp_highlights()
      start_c_cpp_treesitter(event.buf)

      -- C/C++ actions are registered centrally; keep editing support for other dialects.
      if vim.bo[event.buf].filetype == "c" or vim.bo[event.buf].filetype == "cpp" then return end

      vim.keymap.set("n", "<leader>f", format_buffer, {
        buffer = event.buf,
        desc = "Format C/C++ file",
      })

      vim.keymap.set("n", "<leader>dp", insert_debug_print_word, {
        buffer = event.buf,
        desc = "Insert C/C++ debug print",
      })

      vim.keymap.set("v", "<leader>dp", insert_debug_print_selection, {
        buffer = event.buf,
        desc = "Insert C/C++ debug print",
      })

      vim.keymap.set("n", "<leader>df", insert_debug_print_with_format, {
        buffer = event.buf,
        desc = "Insert C printf debug print with format",
      })

      vim.keymap.set("n", "<leader>dT", insert_trace_print, {
        buffer = event.buf,
        desc = "Insert numbered C/C++ trace print",
      })

      vim.keymap.set("n", "<leader>dP", remove_debug_prints, {
        buffer = event.buf,
        desc = "Remove C/C++ debug prints",
      })
    end,
  })
  require("rub.lang.c_cpp").setup({
    format = format_buffer,
    print = insert_debug_print_word,
    print_visual = insert_debug_print_selection,
    print_remove = remove_debug_prints,
    print_format = insert_debug_print_with_format,
    trace = insert_trace_print,
  })
end

return M
