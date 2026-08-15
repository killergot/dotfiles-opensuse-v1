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

local common_lsp_lines = {
  "LSP: навигация и действия",
  "",
  "gd          definition: перейти к определению",
  "gD          declaration: перейти к объявлению",
  "gi          implementation: перейти к реализации",
  "gr          references: найти использования",
  "gy          type definition: перейти к определению типа",
  "K           hover: документация под курсором",
  "<C-k>       signature help: подсказка аргументов",
  "<leader>rn rename symbol",
  "<leader>ca code action / quick fix",
  "<leader>ds document symbols",
  "<leader>ws workspace symbols",
  "<leader>ci incoming calls",
  "<leader>co outgoing calls",
  "<leader>f  format file через LSP",
  "",
  "Diagnostics",
  "<leader>e  показать ошибку под курсором",
  "]d / [d     следующая / предыдущая diagnostic",
  "<leader>q  diagnostics в location list",
  "",
  "Comments",
  "gcc         добавить / убрать comment на текущей строке",
  "gc{motion}  добавить / убрать comment по motion, например gcap",
  "visual gc   добавить / убрать comment в выделении",
  "псс / пс     то же самое на русской раскладке",
  "",
  "Completion",
  "<C-Space>  вручную открыть completion",
  "<C-n>/<C-p> выбрать следующий / предыдущий пункт",
  "<C-y>      подтвердить выбранный пункт",
  "",
}

local language_lsp_help = {
  python = {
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
  },
  c = {
    "C / C++",
    "LSP server: clangd",
    "Подсветка: syntax + Tree-sitter при наличии parser + clangd semantic tokens",
    "<leader>f  format через clangd или clang-format",
    "<leader>dp insert printf debug print с __func__ для слова под курсором",
    "visual <leader>dp insert printf debug print с __func__ для выделения",
    "<leader>df insert printf debug print с выбором format specifier",
    "<leader>dt insert tagged trace A1/B1 + __func__ и перенумеровать traces в функции",
    "<leader>dP remove C/C++ debug prints from file",
    "",
    "Для Pintos лучше добавить compile_commands.json, compile_flags.txt или .clangd",
    "в корень проекта, чтобы clangd видел include paths и compiler flags.",
    "",
  },
  cpp = {
    "C / C++",
    "LSP server: clangd",
    "Подсветка: syntax + Tree-sitter при наличии parser + clangd semantic tokens",
    "<leader>f  format через clangd или clang-format",
    "<leader>dp insert std::cerr debug print с __func__ для слова под курсором",
    "visual <leader>dp insert std::cerr debug print с __func__ для выделения",
    "<leader>dt insert tagged trace A1/B1 + __func__ и перенумеровать traces в функции",
    "<leader>dP remove C/C++ debug prints from file",
    "",
    "Для проектов без compile_commands.json можно добавить compile_flags.txt",
    "или .clangd в корень проекта.",
    "",
  },
  make = {
    "Makefile",
    "Standalone GNU Make LSP в системе не найден; используются Makefile-aware команды.",
    "gd          перейти к target / variable definition",
    "gr          найти references в текущем Makefile",
    "K           hover по target / variable",
    "<leader>ds список targets в quickfix",
    "<leader>f  trim trailing whitespace, не трогает tab indentation",
    "<leader>mc make --dry-run для default target",
    "<leader>mt make --dry-run для target над курсором",
    "<leader>mT make --dry-run для target из prompt",
    "",
    "Для Makefile важны настоящие tab в recipe-строках:",
    "буфер автоматически получает noexpandtab, tabstop=8, shiftwidth=8.",
    "",
  },
}

language_lsp_help.objc = language_lsp_help.c
language_lsp_help.objcpp = language_lsp_help.cpp
language_lsp_help.cuda = language_lsp_help.cpp

local function joined_lines(...)
  local result = {}

  for _, lines in ipairs({ ... }) do
    for _, line in ipairs(lines) do
      table.insert(result, line)
    end
  end

  return result
end

local function open_lsp_help()
  local filetype = vim.bo.filetype
  local language_lines = language_lsp_help[filetype] or {}
  local title = language_lsp_help[filetype] and ("LSP / " .. filetype .. " help") or "LSP / editing help"

  open_help_menu(title, joined_lines(common_lsp_lines, language_lines, {
    "Проверка состояния",
    ":checkhealth vim.lsp",
    ":lua vim.print(vim.lsp.get_clients({bufnr=0}))",
    "",
    "q или Esc закрыть это окно",
  }))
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
    "q или Esc закрыть это окно",
  })
end

vim.keymap.set("n", "<leader>?", open_vim_help, { desc = "Show Vim help" })
vim.keymap.set("n", "<leader>L", open_lsp_help, { desc = "Show LSP/editing help" })
vim.api.nvim_create_user_command("VimHelpMenu", open_vim_help, {})
vim.api.nvim_create_user_command("LspHelpMenu", open_lsp_help, {})
