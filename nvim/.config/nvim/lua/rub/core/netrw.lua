local dap = require("rub.dap")
local yazi = require("rub.yazi")

vim.keymap.set("n", "-", function()
  dap.close_ui()
  yazi.open_external()
end, { desc = "Open Yazi in Kitty" })
