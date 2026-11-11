local M = {}

local rust_filetypes = {
  rust = true,
}

local format_buffer

local function trim_text(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function rust_fn_name(line)
  return line:match("^%s*[%w_()%s]*fn%s+([%a_][%w_]*)%s*%(")
end

local function line_has_test_attribute(line)
  return line:match("^%s*#%[%s*test%s*%]") ~= nil
    or line:match("^%s*#%[%s*tokio::test") ~= nil
    or line:match("^%s*#%[%s*async_std::test") ~= nil
end

local function rust_test_at_or_after_cursor(lines, cursor_line)
  local saw_test_attr = false

  for lnum = cursor_line, math.min(#lines, cursor_line + 8) do
    local line = lines[lnum] or ""
    local name = rust_fn_name(line)

    if line_has_test_attribute(line) then
      saw_test_attr = true
    elseif name then
      if saw_test_attr or name:match("^test") then
        return name
      end

      return
    elseif not line:match("^%s*$") and not line:match("^%s*#") then
      return
    end
  end
end

local function nearest_rust_test()
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local name = rust_test_at_or_after_cursor(lines, cursor_line)

  if name then
    return name
  end

  for lnum = cursor_line, 1, -1 do
    local line = lines[lnum] or ""
    name = rust_fn_name(line)

    if name then
      if name:match("^test") then
        return name
      end

      for attr_lnum = lnum - 1, math.max(1, lnum - 4), -1 do
        local attr_line = lines[attr_lnum] or ""

        if line_has_test_attribute(attr_line) then
          return name
        end

        if not attr_line:match("^%s*$") and not attr_line:match("^%s*#") then
          break
        end
      end

      vim.notify("No Rust test found near cursor", vim.log.levels.WARN)
      return
    end
  end

  vim.notify("No Rust test found near cursor", vim.log.levels.WARN)
end

local function apply_rust_highlights()
  local palette = {
    keyword = "#e78ac3",
    attribute = "#f0c674",
    type = "#9ccc9c",
    function_name = "#8ab4f8",
    variable = "#d6d6d6",
    parameter = "#c7b0e8",
    constant = "#f7b267",
    string = "#b8d68c",
    comment = "#7f8c8d",
    macro = "#f0c674",
  }

  local function set(groups, spec)
    for _, group in ipairs(groups) do
      vim.api.nvim_set_hl(0, group, spec)
    end
  end

  set({
    "rustKeyword",
    "rustConditional",
    "rustRepeat",
    "rustOperator",
    "@keyword.rust",
    "@keyword.conditional.rust",
    "@keyword.repeat.rust",
    "@keyword.return.rust",
    "@keyword.operator.rust",
    "@operator.rust",
    "@lsp.type.keyword.rust",
  }, { fg = palette.keyword })

  set({
    "rustAttribute",
    "@attribute.rust",
    "@keyword.directive.rust",
  }, { fg = palette.attribute })

  set({
    "rustType",
    "rustStructure",
    "@type.rust",
    "@type.builtin.rust",
    "@type.definition.rust",
    "@constructor.rust",
    "@lsp.type.type.rust",
    "@lsp.type.struct.rust",
    "@lsp.type.enum.rust",
    "@lsp.type.interface.rust",
    "@lsp.type.typeParameter.rust",
  }, { fg = palette.type })

  set({
    "rustFuncName",
    "@function.rust",
    "@function.call.rust",
    "@function.method.rust",
    "@function.method.call.rust",
    "@lsp.type.function.rust",
    "@lsp.type.method.rust",
  }, { fg = palette.function_name })

  set({
    "@variable.rust",
    "@variable.member.rust",
    "@property.rust",
    "@lsp.type.variable.rust",
    "@lsp.type.property.rust",
  }, { fg = palette.variable })

  set({
    "@variable.parameter.rust",
    "@lsp.type.parameter.rust",
  }, { fg = palette.parameter, italic = true })

  set({
    "rustConstant",
    "@constant.rust",
    "@constant.builtin.rust",
    "@number.rust",
    "@boolean.rust",
    "@lsp.type.enumMember.rust",
  }, { fg = palette.constant })

  set({
    "rustString",
    "@string.rust",
    "@character.rust",
  }, { fg = palette.string })

  set({
    "rustCommentLine",
    "rustCommentBlock",
    "@comment.rust",
    "@comment.todo.rust",
  }, { fg = palette.comment, italic = true })

  set({
    "rustMacro",
    "@function.macro.rust",
    "@lsp.type.macro.rust",
  }, { fg = palette.macro })
end

local function start_treesitter(bufnr)
  if pcall(vim.treesitter.start, bufnr, "rust") then
    return
  end

  vim.bo[bufnr].syntax = "rust"
end

local function lsp_can_format(bufnr)
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    if client:supports_method("textDocument/formatting", bufnr) then
      return true
    end
  end

  return false
end

local function rustfmt_buffer()
  local formatted = vim.fn.systemlist({ "rustfmt", "--emit", "stdout" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))

  if vim.v.shell_error ~= 0 then
    vim.notify("rustfmt failed: " .. table.concat(formatted, "\n"), vim.log.levels.ERROR)
    return
  end

  vim.api.nvim_buf_set_lines(0, 0, -1, false, formatted)
end

format_buffer = function()
  local bufnr = vim.api.nvim_get_current_buf()

  if lsp_can_format(bufnr) then
    vim.lsp.buf.format({ bufnr = bufnr, async = false })
    return
  end

  if vim.fn.executable("rustfmt") == 1 then
    rustfmt_buffer()
    return
  end

  vim.notify("No LSP formatter or rustfmt found for Rust", vim.log.levels.WARN)
end

local function escape_rust_string(text)
  return text:gsub("\\", "\\\\"):gsub('"', '\\"')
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

local function rust_debug_print_line(expr, indent)
  return indent
    .. 'eprintln!("DEBUG [{}]: '
    .. escape_rust_string(expr)
    .. '={:?}", module_path!(), &('
    .. expr
    .. "));"
end

local function insert_debug_print(expr, line_nr)
  expr = trim_text(expr or "")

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

  local debug_line = rust_debug_print_line(expr, indent)

  if replace_line then
    vim.api.nvim_buf_set_lines(0, line_nr - 1, line_nr, false, { debug_line })
  else
    vim.api.nvim_buf_set_lines(0, line_nr, line_nr, false, { debug_line })
  end
end

local function insert_debug_print_word()
  insert_debug_print(vim.fn.expand("<cword>"), vim.api.nvim_win_get_cursor(0)[1])
end

local function insert_debug_print_selection()
  local expr, line_nr = visual_selection_text()

  if not expr then
    return
  end

  insert_debug_print(expr, line_nr)
end

local function is_debug_print_line(line)
  local text = trim_text(line)

  return text:find('eprintln!("DEBUG [{}]:', 1, true) == 1
    and text:find('={:?}", module_path!(),', 1, true) ~= nil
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
    vim.notify("No Rust debug prints found", vim.log.levels.INFO)
    return
  end

  vim.api.nvim_buf_set_lines(0, 0, -1, false, kept)
  vim.notify("Removed " .. removed .. " Rust debug print" .. (removed == 1 and "" or "s"), vim.log.levels.INFO)
end

local function enable_inlay_hints(bufnr)
  if vim.lsp.inlay_hint then
    pcall(vim.lsp.inlay_hint.enable, true, { bufnr = bufnr })
  end
end

local function toggle_inlay_hints()
  if not vim.lsp.inlay_hint then
    vim.notify("Inlay hints are not available", vim.log.levels.WARN)
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr })

  vim.lsp.inlay_hint.enable(not enabled, { bufnr = bufnr })
end

function M.setup()
  local group = vim.api.nvim_create_augroup("rub_rust", { clear = true })

  apply_rust_highlights()

  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = apply_rust_highlights,
  })

  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(event)
      if not rust_filetypes[vim.bo[event.buf].filetype] then
        return
      end

      apply_rust_highlights()
      enable_inlay_hints(event.buf)
    end,
  })

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "rust",
    callback = function(event)
      apply_rust_highlights()
      start_treesitter(event.buf)

    end,
  })

  require("rub.lang.rust").setup({
    nearest = nearest_rust_test,
    format = format_buffer,
    hints = toggle_inlay_hints,
    print = insert_debug_print_word,
    print_visual = insert_debug_print_selection,
    print_remove = remove_debug_prints,
  })
end

return M
