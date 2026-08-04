local ru = [[ёйцукенгшщзхъфывапролджэячсмитьбюЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ]]
local en = [[`qwertyuiop[]asdfghjkl;'zxcvbnm,.~QWERTYUIOP{}ASDFGHJKL:"ZXCVBNM<>]]

local langmap = {}
for i = 1, vim.fn.strchars(ru) do
  local r = vim.fn.strcharpart(ru, i - 1, 1)
  local e = vim.fn.strcharpart(en, i - 1, 1)
  table.insert(langmap, r .. vim.fn.escape(e, [[\,;]]))
end

vim.o.langmap = table.concat(langmap, ",")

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
