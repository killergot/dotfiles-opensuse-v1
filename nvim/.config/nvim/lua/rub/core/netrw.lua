local dap = require("rub.dap")

vim.keymap.set("n", "-", function()
  dap.close_ui()
  vim.cmd("Ex")
end, { desc = "Open netrw" })
