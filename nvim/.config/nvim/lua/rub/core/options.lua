vim.g.mapleader = " "

-- Use real tabs, displayed as four columns, unless a project overrides the style.
vim.g.python_recommended_style = 0
vim.g.rust_recommended_style = 0
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.expandtab = false

vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.signcolumn = "no"
vim.opt.clipboard = "unnamedplus"
vim.opt.completeopt = { "menu", "menuone", "noselect", "popup" }
vim.opt.scrolloff = 7
