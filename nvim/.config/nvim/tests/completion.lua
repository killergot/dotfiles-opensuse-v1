local config = vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2)))
vim.opt.runtimepath:prepend(config)
local M = require('rub.editing.completion')
local function item(extra) return vim.tbl_extend('force', { kind = 3, insertText = 'call' }, extra or {}) end
local cases = {
  { 'end of line', 'call', 4, {}, 'call()' },
  { 'method', 'obj.call', 8, { kind = 2 }, 'obj.call()' },
  { 'constructor', 'call', 4, { kind = 4 }, 'call()' },
  { 'trailing space', 'call  ', 4, {}, 'call()  ' },
  { 'closing paren', 'outer(call)', 10, {}, 'outer(call())' },
  { 'comma', 'call, next', 4, {}, 'call(), next' },
  { 'semicolon', 'call;', 4, {}, 'call();' },
  { 'closing bracket', '[call]', 5, {}, '[call()]' },
  { 'closing brace', '{call}', 5, {}, '{call()}' },
  { 'existing empty call', 'call()', 4 },
  { 'existing arguments', 'call(arg)', 4 },
  { 'spaced call', 'call (arg)', 4 },
  { 'adjacent identifier', 'callvalue', 4 },
  { 'adjacent string', 'call"text"', 4 },
  { 'adjacent index', 'call[0]', 4 },
  { 'adjacent member', 'call.member', 4 },
  { 'operator', 'call + other', 4 },
  { 'next token', 'call other', 4 },
  { 'comment', 'call # comment', 4 },
  { 'rust macro', 'call!', 4 },
  { 'generic arguments', 'call::<T>', 4 },
  { 'snippet', 'call', 4, { insertTextFormat = 2 } },
  { 'snippet with args', 'call', 4, { insertTextFormat = 2, insertText = 'call(${1:x})' } },
  { 'plain text with parentheses', 'call()', 6, { insertText = 'call()' } },
  { 'text edit', 'call', 4, { textEdit = { newText = 'call' } }, 'call()' },
  { 'complex text edit', 'call', 4, { textEdit = { newText = 'call(x)' } } },
  { 'additional edits', 'call', 4, { additionalTextEdits = { {} } } },
  { 'server command', 'call', 4, { command = {} } },
  { 'variable', 'call', 4, { kind = 6 } },
  { 'wrong cursor', 'call', 2 },
  { 'identifier suffix', 'recall', 6 },
  { 'unicode prefix', 'я = call', #'я = call', {}, 'я = call()' },
}
for _, c in ipairs(cases) do
  local result, col = M.plan(item(c[4]), 'call', c[2], c[3], 'accept', false)
  assert(result == c[5], c[1] .. ': ' .. tostring(result))
  if result then assert(col == c[3] + 1) end
end
for _, reason in ipairs({ 'cancel', 'discard', '' }) do
  assert(M.plan(item(), 'call', 'call', 4, reason, false) == nil)
end
assert(M.plan(item(), 'call', 'call', 4, 'accept', true) == nil)
assert(M.plan(nil, 'call', 'call', 4, 'accept', false) == nil)

-- Real input requires the event loop: run with -c 'luafile tests/completion.lua'.
local events = {
  { {}, "", "<C-n><C-y>", "call()" },
  { {}, "()", "<C-n><C-y>", "call()" },
  { { insertTextFormat = 2 }, "", "<C-n><C-y>", "call" },
  { {}, "", "<C-n><C-e>", "" },
  { {}, "", "<C-n><C-y>x", "callx" },
  { {}, "", "<C-n><C-y>", "call", "resolve" },
  { {}, "", "<C-n><C-y>", "changed", "changed" },
  { {}, "", "<C-n><C-y>", "call", "cursor" },
}
local function later(fn)
  vim.defer_fn(function()
    local ok, err = pcall(fn)
    if not ok then print(err); vim.cmd('cquit 1') end
  end, 60)
end
local function run(index)
  if not events[index] then
    print('PASS ' .. #cases .. ' completion cases, cancellation/snippet guards and 8 real CompleteDone scenarios')
    vim.cmd('qa!'); return
  end
  local c = events[index]
  local get_client = vim.lsp.get_client_by_id
  if c[5] == "resolve" then
    vim.lsp.get_client_by_id = function(id)
      if id == 999 then return { server_capabilities = { completionProvider = { resolveProvider = true } } } end
      return get_client(id)
    end
  elseif c[5] then
    vim.api.nvim_create_autocmd("CompleteDone", { once = true, callback = function()
      if c[5] == "changed" then vim.api.nvim_set_current_line("changed")
      else vim.api.nvim_win_set_cursor(0, { 1, 2 }) end
    end })
  end
  vim.cmd('enew!')
  vim.opt.completeopt = { 'menu', 'menuone', 'noselect' }
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { c[2] })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.api.nvim_input('i')
  later(function()
    vim.fn.complete(1, { { word = 'call', user_data = { nvim = { lsp = { completion_item = item(c[1]), client_id = c[5] == "resolve" and 999 or nil } } } } })
    vim.api.nvim_input(c[3])
    later(function()
      assert(vim.api.nvim_get_current_line() == c[4], index .. ': ' .. vim.inspect({ vim.api.nvim_get_current_line(), c[4] }))
      vim.lsp.get_client_by_id = get_client
      vim.api.nvim_input('<Esc>')
      later(function() run(index + 1) end)
    end)
  end)
end
later(function() run(1) end)
