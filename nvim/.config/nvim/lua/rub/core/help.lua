local function open_help_menu(title, lines)
  local width = 0
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end

  width = math.min(math.max(width + 4, 46), vim.o.columns - 4)
  local height = math.min(#lines, vim.o.lines - 6)
  local row = math.floor((vim.o.lines - height) / 2 - 1)
  local col = math.floor((vim.o.columns - width) / 2)

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    row = row,
    col = col,
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
  })

  vim.wo[win].wrap = false
  vim.wo[win].cursorline = true

  local close = function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  vim.keymap.set("n", "q", close, { buffer = buf, nowait = true, desc = "Close help" })
  vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true, desc = "Close help" })
end

local function open_lsp_help()
  open_help_menu("LSP help", {
    "LSP: навигация и действия",
    "",
    "gd          definition: перейти к определению",
    "gD          declaration: перейти к объявлению",
    "gi          implementation: перейти к реализации",
    "gr          references: найти использования",
    "K           hover: документация под курсором",
    "<leader>rn rename symbol",
    "<leader>ca code action / quick fix",
    "<leader>ds document symbols",
    "<leader>f  format file через LSP",
    "",
    "Diagnostics",
    "<leader>e  показать ошибку под курсором",
    "]d / [d     следующая / предыдущая diagnostic",
    "<leader>q  diagnostics в location list",
    "",
    "Completion",
    "<C-Space>  вручную открыть completion",
    "<C-n>/<C-p> выбрать следующий / предыдущий пункт",
    "<C-y>      подтвердить выбранный пункт",
    "",
    "Python pytest",
    "<leader>ta pytest all tests",
    "<leader>tf pytest current file",
    "<leader>tl pytest last run",
    "<leader>tt pytest nearest test under cursor",
    "<leader>dp insert print(f\"{expr=}\")",
    "<leader>dP remove debug prints from file",
    "",
    "Python DAP",
    "<leader>db toggle breakpoint",
    "<leader>dB conditional breakpoint",
    "<leader>dc continue / start debug",
    "<leader>dn step over",
    "<leader>di step into",
    "<leader>do step out",
    ".          repeat last continue / step while debugging",
    "<leader>dr toggle debug REPL",
    "<leader>dq terminate debug",
    "<leader>du toggle debug UI",
    "<leader>de eval expression",
    "<leader>dt debug nearest pytest test",
    "<leader>dC debug pytest class",
    "",
    "Проверка состояния",
    ":checkhealth vim.lsp",
    ":lua vim.print(vim.lsp.get_clients({bufnr=0}))",
    "",
    "q или Esc закрыть это окно",
  })
end

local function open_vim_help()
  open_help_menu("Vim help", {
    "Vim: полезное, что легко забыть",
    "",
    "Macros",
    "qa          начать запись macro в регистр a",
    "q           остановить запись macro",
    "@a          выполнить macro из регистра a",
    "@@          повторить последнюю macro",
    "10@a        выполнить macro 10 раз",
    "",
    "Repeat / undo",
    ".           повторить последнее изменение",
    "u / <C-r>   undo / redo",
    "",
    "Registers",
    "\"0p         вставить последний yank",
    "\"_d         удалить без записи в register",
    "\"+y / \"+p   yank / paste через системный clipboard",
    ":reg        посмотреть registers",
    "",
    "Marks and jumps",
    "ma          поставить mark a",
    "'a / `a     перейти к строке mark / точной позиции",
    "''          вернуться к прошлой позиции",
    "<C-o>/<C-i> назад / вперёд по jump list",
    ":jumps      посмотреть jump list",
    "",
    "Text objects",
    "ci\"         изменить внутри кавычек",
    "da)         удалить скобки вместе с содержимым",
    "vit         выделить внутри HTML/XML tag",
    "",
    "Search / replace",
    "* / #       искать слово под курсором вперёд / назад",
    ":%s/a/b/gc  заменить с подтверждением",
    ":noh        убрать подсветку поиска",
    "",
    "Windows / lists",
    "<C-w>s/v    split horizontal / vertical",
    "<C-w>h/j/k/l перейти между окнами",
    ":copen      quickfix list",
    ":lopen      location list",
    "",
    "Fun",
    "<leader>ap toggle pet",
    ":PetStart / :PetStop",
    "",
    "q или Esc закрыть это окно",
  })
end

vim.keymap.set("n", "<leader>?", open_vim_help, { desc = "Show Vim help" })
vim.keymap.set("n", "<leader>L", open_lsp_help, { desc = "Show LSP help" })
vim.api.nvim_create_user_command("VimHelpMenu", open_vim_help, {})
vim.api.nvim_create_user_command("LspHelpMenu", open_lsp_help, {})
