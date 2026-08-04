vim.g.mapleader = " "

vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.signcolumn = "no"
vim.opt.clipboard = "unnamedplus"
vim.opt.completeopt = { "menu", "menuone", "noselect", "popup" }

local scroll_padding = 7
vim.opt.scrolloff = scroll_padding

local scroll_padding_ns = vim.api.nvim_create_namespace("rub_scroll_padding")

local function scroll_padding_lines()
  local lines = {}

  for i = 1, scroll_padding do
    local text = i == 1 and "  ~ virtual scroll padding (not in file)" or "  ~"
    table.insert(lines, { { text, "NonText" } })
  end

  return lines
end

local function should_show_scroll_padding(buf)
  return vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == ""
end

local function update_scroll_padding(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end

  vim.api.nvim_buf_clear_namespace(buf, scroll_padding_ns, 0, -1)

  if not should_show_scroll_padding(buf) then
    return
  end

  local last_line = vim.api.nvim_buf_line_count(buf) - 1

  vim.api.nvim_buf_set_extmark(buf, scroll_padding_ns, last_line, 0, {
    virt_lines = scroll_padding_lines(),
  })
end

local scroll_padding_group = vim.api.nvim_create_augroup("rub_scroll_padding", { clear = true })

vim.api.nvim_create_autocmd({ "BufWinEnter", "TextChanged", "TextChangedI", "TextChangedP" }, {
  group = scroll_padding_group,
  callback = function(event)
    update_scroll_padding(event.buf)
  end,
})
