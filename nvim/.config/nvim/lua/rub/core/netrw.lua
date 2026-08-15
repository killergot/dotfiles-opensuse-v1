local dap = require("rub.dap")
local yazi = require("rub.yazi")

vim.keymap.set("n", "-", function()
  dap.close_ui()
  yazi.open()
end, { desc = "Open yazi" })
