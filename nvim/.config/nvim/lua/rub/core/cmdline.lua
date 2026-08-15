vim.opt.history = 1000
vim.opt.wildmenu = true
vim.opt.wildmode = { "longest:full", "full" }
vim.opt.wildoptions = { "pum", "tagfile" }
vim.opt.wildignorecase = true
vim.opt.pumheight = 12

local function cmdline_map(lhs, rhs, desc)
  vim.keymap.set("c", lhs, rhs, {
    desc = desc,
    expr = type(rhs) == "function",
    replace_keycodes = type(rhs) == "function",
  })
end

cmdline_map("<Tab>", function()
  return vim.fn.pumvisible() == 1 and "<C-n>" or "<Tab>"
end, "Next command-line completion")

cmdline_map("<S-Tab>", function()
  return vim.fn.pumvisible() == 1 and "<C-p>" or "<S-Tab>"
end, "Previous command-line completion")

cmdline_map("<C-j>", function()
  return vim.fn.pumvisible() == 1 and "<C-n>" or "<Down>"
end, "Next command-line item")

cmdline_map("<C-k>", function()
  return vim.fn.pumvisible() == 1 and "<C-p>" or "<Up>"
end, "Previous command-line item")

cmdline_map("<C-Space>", "<C-d>", "List command-line completions")
