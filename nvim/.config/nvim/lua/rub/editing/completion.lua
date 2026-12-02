local function termcodes(keys)
  return vim.api.nvim_replace_termcodes(keys, true, true, true)
end

vim.keymap.set("i", "<CR>", function()
  if vim.fn.pumvisible() == 1 then
    return termcodes("<C-y>")
  end

  return termcodes("<CR>")
end, { expr = true, replace_keycodes = false, desc = "Confirm completion or insert newline" })

local callable_completion_kinds = {
  [vim.lsp.protocol.CompletionItemKind.Method] = true,
  [vim.lsp.protocol.CompletionItemKind.Function] = true,
  [vim.lsp.protocol.CompletionItemKind.Constructor] = true,
}

local M = {}

-- Only a plain, accepted callable at a stable insertion point is safe to augment.
-- Snippets and complex edits belong to the LSP client. Never wrap adjacent code.
function M.plan(item, word, line, col, reason, snippet_active)
  if reason ~= "accept" or snippet_active or not item or not callable_completion_kinds[item.kind] then return end
  if item.insertTextFormat == vim.lsp.protocol.InsertTextFormat.Snippet
      or item.command or (item.additionalTextEdits and #item.additionalTextEdits > 0) then return end
  local inserted = item.textEdit and item.textEdit.newText or item.insertText or word
  if type(inserted) ~= "string" or not inserted:match("^[%a_][%w_]*$") or inserted ~= word then return end
  local prefix, suffix = line:sub(1, col), line:sub(col + 1)
  if prefix:sub(-#word) ~= word then return end
  local before = prefix:sub(1, #prefix - #word)
  if before:match("[%w_]$") then return end
  if not suffix:match("^%s*$") and not suffix:match("^%s*[,;%)%]%}]") then return end
  return prefix .. "()" .. suffix, col + 1
end

function M.on_done(event, completed)
  local item = vim.tbl_get(completed, "user_data", "nvim", "lsp", "completion_item")
  local client_id = vim.tbl_get(completed, "user_data", "nvim", "lsp", "client_id")
  local client = client_id and vim.lsp.get_client_by_id(client_id)
  -- A deferred completionItem/resolve may add imports. Changing changedtick here
  -- would cause Neovim to discard those edits, so leave such items to the server.
  if client and vim.tbl_get(client.server_capabilities, "completionProvider", "resolveProvider") then return end
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local cursor = vim.api.nvim_win_get_cursor(win)
  local line = vim.api.nvim_get_current_line()
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local updated, col = M.plan(item, completed.word, line, cursor[2], event.reason, vim.snippet.active())
  if not updated then return end
  vim.schedule(function()
    if vim.api.nvim_get_current_buf() ~= buf or vim.api.nvim_get_current_win() ~= win
        or vim.api.nvim_buf_get_changedtick(buf) ~= tick
        or not vim.deep_equal(vim.api.nvim_win_get_cursor(win), cursor)
        or vim.api.nvim_get_mode().mode:sub(1, 1) ~= "i" or vim.snippet.active() then return end
    vim.api.nvim_buf_set_lines(buf, cursor[1] - 1, cursor[1], false, { updated })
    vim.api.nvim_win_set_cursor(win, { cursor[1], col })
  end)
end

vim.api.nvim_create_autocmd("CompleteDone", {
  group = vim.api.nvim_create_augroup("rub_completion_helpers", { clear = true }),
  callback = function() M.on_done(vim.v.event, vim.v.completed_item or {}) end,
})
return M
