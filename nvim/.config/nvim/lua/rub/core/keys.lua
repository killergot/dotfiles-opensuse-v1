local ru = [[ёйцукенгшщзхъфывапролджэячсмитьбюЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ]]
local en = [[`qwertyuiop[]asdfghjkl;'zxcvbnm,.~QWERTYUIOP{}ASDFGHJKL:"ZXCVBNM<>]]

local langmap = {}
for i = 1, vim.fn.strchars(ru) do
  local r = vim.fn.strcharpart(ru, i - 1, 1)
  local e = vim.fn.strcharpart(en, i - 1, 1)
  table.insert(langmap, r .. vim.fn.escape(e, [[\,;]]))
end

vim.o.langmap = table.concat(langmap, ",")

local en_to_ru = {}
for i = 1, vim.fn.strchars(en) do
  local e = vim.fn.strcharpart(en, i - 1, 1)
  local r = vim.fn.strcharpart(ru, i - 1, 1)
  en_to_ru[e] = r
end

local function russian_text(text)
  return (text:gsub(".", function(char)
    return en_to_ru[char] or char
  end))
end

local function russian_lhs(lhs)
  local parts = {}
  local index = 1

  while index <= #lhs do
    local special_start = lhs:find("<", index, true)

    if not special_start then
      table.insert(parts, russian_text(lhs:sub(index)))
      break
    end

    if special_start > index then
      table.insert(parts, russian_text(lhs:sub(index, special_start - 1)))
    end

    local special_end = lhs:find(">", special_start + 1, true)
    if not special_end then
      table.insert(parts, russian_text(lhs:sub(special_start)))
      break
    end

    table.insert(parts, lhs:sub(special_start, special_end))
    index = special_end + 1
  end

  return table.concat(parts)
end

local function has_mode(mode, target)
  if type(mode) == "string" then
    return mode:find(target, 1, true) ~= nil
  end

  if type(mode) == "table" then
    for _, item in ipairs(mode) do
      if has_mode(item, target) then
        return true
      end
    end
  end

  return false
end

vim.keymap._rub_original_set = vim.keymap._rub_original_set or vim.keymap.set
vim.keymap.set = function(mode, lhs, rhs, opts)
  vim.keymap._rub_original_set(mode, lhs, rhs, opts)

  if type(lhs) ~= "string" then
    return
  end

  if not (has_mode(mode, "n") or has_mode(mode, "v") or has_mode(mode, "x") or has_mode(mode, "o")) then
    return
  end

  local ru_lhs = russian_lhs(lhs)
  if ru_lhs ~= lhs then
    vim.keymap._rub_original_set(mode, ru_lhs, rhs, opts)
  end
end

vim.keymap._rub_original_set({ "n", "x" }, "пс", "gc", { remap = true, desc = "Toggle comment" })
vim.keymap._rub_original_set("n", "псс", "gcc", { remap = true, desc = "Toggle comment line" })

local cmd_aliases = {
  ["ц"] = "w",
  ["цй"] = "wq",
  ["й"] = "q",
  ["йа"] = "qa",
  ["у"] = "e",
  ["бн"] = "bn",
  ["бп"] = "bp",
}

for ru_cmd, en_cmd in pairs(cmd_aliases) do
  vim.cmd(string.format(
    [[cnoreabbrev <expr> %s getcmdtype() ==# ':' && getcmdline() ==# '%s' ? '%s' : '%s']],
    ru_cmd,
    ru_cmd,
    en_cmd,
    ru_cmd
  ))
end
