local function termcodes(keys)
  return vim.api.nvim_replace_termcodes(keys, true, true, true)
end

local autopairs = {
  ["("] = ")",
  ["["] = "]",
  ["{"] = "}",
  ['"'] = '"',
  ["'"] = "'",
}

local function char_before_cursor()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local col = cursor[2]

  if col == 0 then
    return ""
  end

  return vim.api.nvim_get_current_line():sub(col, col)
end

local function char_after_cursor()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local col = cursor[2]

  return vim.api.nvim_get_current_line():sub(col + 1, col + 1)
end

local function map_autopair(open, close)
  vim.keymap.set("i", open, function()
    if open == close and char_after_cursor() == close then
      return termcodes("<Right>")
    end

    return termcodes(open .. close .. "<Left>")
  end, { expr = true, replace_keycodes = false, desc = "Insert paired " .. open .. close })

  if open ~= close then
    vim.keymap.set("i", close, function()
      if char_after_cursor() == close then
        return termcodes("<Right>")
      end

      return close
    end, { expr = true, replace_keycodes = false, desc = "Skip paired " .. close })
  end
end

for open, close in pairs(autopairs) do
  map_autopair(open, close)
end

vim.keymap.set("i", "<BS>", function()
  local before = char_before_cursor()
  local after = char_after_cursor()

  if autopairs[before] == after then
    return termcodes("<BS><Del>")
  end

  return termcodes("<BS>")
end, { expr = true, replace_keycodes = false, desc = "Delete paired characters" })
