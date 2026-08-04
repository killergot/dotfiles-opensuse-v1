local function termcodes(keys)
  return vim.api.nvim_replace_termcodes(keys, true, true, true)
end

vim.keymap.set("i", "<CR>", function()
  if vim.fn.pumvisible() == 1 then
    return termcodes("<C-y>")
  end

  return termcodes("<CR>")
end, { expr = true, replace_keycodes = false, desc = "Confirm completion or insert newline" })

local callable_completion_kinds = {
  [vim.lsp.protocol.CompletionItemKind.Method] = true,
  [vim.lsp.protocol.CompletionItemKind.Function] = true,
  [vim.lsp.protocol.CompletionItemKind.Constructor] = true,
}

local function is_expression_start(char)
  return char ~= "" and not char:match("[%s,;:%)%]%}]")
end

local function find_expression_end(line, start_col)
  local quote = nil
  local escaped = false
  local depth = 0

  for col = start_col, #line do
    local char = line:sub(col, col)

    if quote then
      if escaped then
        escaped = false
      elseif char == "\\" then
        escaped = true
      elseif char == quote then
        quote = nil
      end
    elseif char == "'" or char == '"' then
      quote = char
    elseif char == "(" or char == "[" or char == "{" then
      depth = depth + 1
    elseif char == ")" or char == "]" or char == "}" then
      if depth == 0 then
        return col - 1
      end

      depth = depth - 1
    elseif depth == 0 and char:match("[%s,;:]") then
      return col - 1
    end
  end

  return #line
end

local function add_call_parentheses_after_completion()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local row = cursor[1]
  local col = cursor[2]
  local line = vim.api.nvim_get_current_line()
  local next_char = line:sub(col + 1, col + 1)

  if next_char == "(" then
    return
  end

  if is_expression_start(next_char) then
    local expression_end = find_expression_end(line, col + 1)
    local updated_line = line:sub(1, col) .. "(" .. line:sub(col + 1, expression_end) .. ")" .. line:sub(expression_end + 1)

    vim.api.nvim_set_current_line(updated_line)
    vim.api.nvim_win_set_cursor(0, { row, expression_end + 1 })
    return
  end

  vim.api.nvim_set_current_line(line:sub(1, col) .. "()" .. line:sub(col + 1))
  vim.api.nvim_win_set_cursor(0, { row, col + 1 })
end

local completion_helpers_group = vim.api.nvim_create_augroup("rub_completion_helpers", { clear = true })

vim.api.nvim_create_autocmd("CompleteDone", {
  group = completion_helpers_group,
  callback = function()
    local completed_item = vim.v.event.completed_item or vim.v.completed_item or {}
    local completion_item = vim.tbl_get(completed_item, "user_data", "nvim", "lsp", "completion_item")

    if not completion_item or not callable_completion_kinds[completion_item.kind] then
      return
    end

    local bufnr = vim.api.nvim_get_current_buf()

    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == bufnr then
        add_call_parentheses_after_completion()
      end
    end)
  end,
})
