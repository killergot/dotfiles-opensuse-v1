vim.keymap.set("n", "q", "ZQ", { noremap = true, silent = true })
vim.keymap.set("t", "<Esc>", [[<C-\><C-n>]], { noremap = true, silent = true })

for _, key in ipairs({ "i", "I", "a", "A", "o", "O" }) do
  vim.keymap.set("n", key, "<Nop>", { noremap = true, silent = true })
end

vim.api.nvim_open_term(0, {})
vim.bo.modified = false
vim.wo.list = false

local line = tonumber(vim.env.KITTY_SCROLLBACK_LINE) or 1
if line < 1 then
  line = 1
end

vim.cmd(tostring(line))
vim.cmd(vim.env.KITTY_SCROLLBACK_SCROLL or "normal! zt")
