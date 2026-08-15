local M = {}

local go_filetypes = {
  go = true,
  gomod = true,
  gowork = true,
  gotmpl = true,
}

local last_go_test = nil
local format_buffer

local function trim_text(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function current_file()
  local file = vim.api.nvim_buf_get_name(0)

  if file == "" then
    vim.notify("Save the Go file first", vim.log.levels.WARN)
    return
  end

  return file
end

local function project_root(file)
  return vim.fs.root(vim.fs.dirname(file), {
    "go.work",
    "go.mod",
    ".git",
  }) or vim.fs.dirname(file)
end

local function terminal_command(command, cwd)
  vim.cmd("botright 12split")
  vim.cmd("enew")
  vim.bo.bufhidden = "wipe"
  vim.fn.termopen({ "sh", "-lc", command }, {
    cwd = cwd,
  })
  vim.cmd("startinsert")
end

local function shellescape_list(args)
  local escaped = {}

  for _, arg in ipairs(args) do
    table.insert(escaped, vim.fn.shellescape(arg))
  end

  return table.concat(escaped, " ")
end

local function go(args, cwd)
  local command = { "go" }

  vim.list_extend(command, args)
  terminal_command(shellescape_list(command), cwd)
end

local function go_in_project(args)
  local file = current_file()

  if not file then
    return
  end

  go(args, project_root(file))
end

local function go_run_file()
  local file = current_file()

  if not file then
    return
  end

  go({ "run", file }, vim.fs.dirname(file))
end

local function go_build()
  go_in_project({ "build", "./..." })
end

local function go_vet()
  go_in_project({ "vet", "./..." })
end

local function go_mod_tidy()
  go_in_project({ "mod", "tidy" })
end

local function run_go_test(args, cwd)
  last_go_test = {
    args = vim.deepcopy(args),
    cwd = cwd,
  }

  go(args, cwd)
end

local function go_test_all()
  local file = current_file()

  if not file then
    return
  end

  run_go_test({ "test", "./..." }, project_root(file))
end

local function go_test_package()
  local file = current_file()

  if not file then
    return
  end

  run_go_test({ "test", "." }, vim.fs.dirname(file))
end

local function go_test_name(line)
  return line:match("^%s*func%s+(Test[%w_]+)%s*%(")
    or line:match("^%s*func%s+(Example[%w_]*)%s*%(")
    or line:match("^%s*func%s+(Fuzz[%w_]+)%s*%(")
    or line:match("^%s*func%s+(Benchmark[%w_]+)%s*%(")
end

local function nearest_go_test()
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

  for lnum = cursor_line, math.min(#lines, cursor_line + 5) do
    local name = go_test_name(lines[lnum] or "")

    if name then
      return name
    end

    if not (lines[lnum] or ""):match("^%s*$") then
      break
    end
  end

  for lnum = cursor_line, 1, -1 do
    local name = go_test_name(lines[lnum] or "")

    if name then
      return name
    end
  end

  vim.notify("No Go test found near cursor", vim.log.levels.WARN)
end

local function go_test_args_for_name(name)
  if name:match("^Benchmark") then
    return { "test", ".", "-run", "^$", "-bench", "^" .. name .. "$" }
  end

  return { "test", ".", "-run", "^" .. name .. "$" }
end

local function go_test_nearest()
  local file = current_file()
  local test_name = nearest_go_test()

  if not file or not test_name then
    return
  end

  run_go_test(go_test_args_for_name(test_name), vim.fs.dirname(file))
end

local function go_test_last()
  if not last_go_test then
    vim.notify("No previous Go test run", vim.log.levels.WARN)
    return
  end

  run_go_test(last_go_test.args, last_go_test.cwd)
end

local function apply_go_highlights()
  local palette = {
    keyword = "#e78ac3",
    type = "#9ccc9c",
    function_name = "#8ab4f8",
    variable = "#d6d6d6",
    parameter = "#c7b0e8",
    constant = "#f7b267",
    string = "#b8d68c",
    comment = "#7f8c8d",
    package_name = "#f0c674",
  }

  local function set(groups, spec)
    for _, group in ipairs(groups) do
      vim.api.nvim_set_hl(0, group, spec)
    end
  end

  set({
    "goStatement",
    "goConditional",
    "goRepeat",
    "goLabel",
    "goDeclaration",
    "@keyword.go",
    "@keyword.conditional.go",
    "@keyword.repeat.go",
    "@keyword.return.go",
    "@keyword.operator.go",
    "@operator.go",
    "@lsp.type.keyword.go",
  }, { fg = palette.keyword })

  set({
    "goPackage",
    "goImport",
    "goDirective",
    "@module.go",
    "@keyword.import.go",
  }, { fg = palette.package_name })

  set({
    "goType",
    "goBuiltins",
    "@type.go",
    "@type.builtin.go",
    "@type.definition.go",
    "@constructor.go",
    "@lsp.type.type.go",
    "@lsp.type.struct.go",
    "@lsp.type.interface.go",
    "@lsp.type.typeParameter.go",
  }, { fg = palette.type })

  set({
    "goFunction",
    "goFunctionCall",
    "@function.go",
    "@function.call.go",
    "@function.method.go",
    "@function.method.call.go",
    "@lsp.type.function.go",
    "@lsp.type.method.go",
  }, { fg = palette.function_name })

  set({
    "@variable.go",
    "@variable.member.go",
    "@property.go",
    "@lsp.type.variable.go",
    "@lsp.type.property.go",
  }, { fg = palette.variable })

  set({
    "@variable.parameter.go",
    "@lsp.type.parameter.go",
  }, { fg = palette.parameter, italic = true })

  set({
    "goConstants",
    "goBoolean",
    "@constant.go",
    "@constant.builtin.go",
    "@number.go",
    "@boolean.go",
  }, { fg = palette.constant })

  set({
    "goString",
    "goRawString",
    "@string.go",
    "@character.go",
  }, { fg = palette.string })

  set({
    "goComment",
    "@comment.go",
    "@comment.todo.go",
  }, { fg = palette.comment, italic = true })
end

local function start_treesitter(bufnr)
  if pcall(vim.treesitter.start, bufnr, "go") then
    return
  end

  vim.bo[bufnr].syntax = "go"
end

local function lsp_can_format(bufnr)
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    if client:supports_method("textDocument/formatting", bufnr) then
      return true
    end
  end

  return false
end

local function gofmt_buffer()
  local formatted = vim.fn.systemlist({ "gofmt" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))

  if vim.v.shell_error ~= 0 then
    vim.notify("gofmt failed: " .. table.concat(formatted, "\n"), vim.log.levels.ERROR)
    return
  end

  vim.api.nvim_buf_set_lines(0, 0, -1, false, formatted)
end

format_buffer = function()
  local bufnr = vim.api.nvim_get_current_buf()

  if lsp_can_format(bufnr) then
    vim.lsp.buf.format({ bufnr = bufnr, async = false })
    return
  end

  if vim.fn.executable("gofmt") == 1 then
    gofmt_buffer()
    return
  end

  vim.notify("No LSP formatter or gofmt found for Go", vim.log.levels.WARN)
end

local function escape_go_string(text)
  return text:gsub("\\", "\\\\"):gsub('"', '\\"')
end

local function visual_selection_text()
  local start_pos = vim.fn.getpos("'<")
  local end_pos = vim.fn.getpos("'>")
  local start_line = start_pos[2]
  local end_line = end_pos[2]
  local start_col = start_pos[3]
  local end_col = end_pos[3]

  if start_line ~= end_line then
    vim.notify("Debug print selection must be one line", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_buf_get_lines(0, start_line - 1, start_line, false)[1] or ""
  return trim_text(line:sub(start_col, end_col)), end_line
end

local function indent_step()
  local width = vim.bo.shiftwidth

  if width <= 0 then
    width = vim.bo.tabstop
  end

  return vim.bo.expandtab and string.rep(" ", width) or "\t"
end

local function line_opens_block(line)
  return trim_text(line):gsub("%s*//.*$", ""):sub(-1) == "{"
end

local function ensure_fmt_import()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local package_line = nil

  for lnum, line in ipairs(lines) do
    if line:match("^%s*package%s+") then
      package_line = lnum
    end

    if line:match('^%s*"fmt"%s*$') or line:match('^%s*fmt%s+"fmt"%s*$') or line:match('^%s*import%s+"fmt"%s*$') then
      return
    end
  end

  if not package_line then
    return
  end

  for lnum = package_line + 1, #lines do
    local line = lines[lnum]

    if line:match("^%s*import%s*%(") then
      vim.api.nvim_buf_set_lines(0, lnum, lnum, false, { '\t"fmt"' })
      return
    end

    local indent, single_import = line:match("^(%s*)import%s+(.+)$")
    if single_import and not single_import:match("^%(") then
      vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, {
        indent .. "import (",
        indent .. '\t"fmt"',
        indent .. "\t" .. single_import,
        indent .. ")",
      })
      return
    end

    if not line:match("^%s*$") and not line:match("^%s*//") then
      break
    end
  end

  vim.api.nvim_buf_set_lines(0, package_line, package_line, false, {
    "",
    'import "fmt"',
  })
end

local function line_is_import_string(line)
  return line:match('^%s*[%._%w]*%s*"[^"]+"') ~= nil
end

local function remove_fmt_import_if_unused()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

  for _, line in ipairs(lines) do
    if line:find("fmt.", 1, true) then
      return
    end
  end

  for lnum, line in ipairs(lines) do
    if line:match('^%s*import%s+"fmt"%s*$') then
      vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, {})
      return
    end

    if line:match('^%s*"fmt"%s*$') then
      local block_start = nil
      local block_end = nil

      for up = lnum - 1, 1, -1 do
        if lines[up]:match("^%s*import%s*%(") then
          block_start = up
          break
        end
      end

      for down = lnum + 1, #lines do
        if lines[down]:match("^%s*%)") then
          block_end = down
          break
        end
      end

      if not block_start or not block_end then
        return
      end

      vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, {})

      lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
      local has_other_imports = false
      for index = block_start + 1, block_end - 1 do
        if line_is_import_string(lines[index] or "") then
          has_other_imports = true
          break
        end
      end

      if not has_other_imports then
        vim.api.nvim_buf_set_lines(0, block_start - 1, block_end - 1, false, {})
      end

      return
    end
  end
end

local function go_debug_print_line(expr, indent)
  return indent .. 'fmt.Printf("DEBUG: ' .. escape_go_string(expr) .. '=%#v\\n", ' .. expr .. ")"
end

local function insert_debug_print(expr, line_nr)
  expr = trim_text(expr or "")

  if expr == "" then
    vim.notify("No expression for debug print", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_buf_get_lines(0, line_nr - 1, line_nr, false)[1] or ""
  local indent = line:match("^%s*") or ""
  local replace_line = trim_text(line) == expr

  if not replace_line and line_opens_block(line) then
    indent = indent .. indent_step()
  end

  local debug_line = go_debug_print_line(expr, indent)

  if replace_line then
    vim.api.nvim_buf_set_lines(0, line_nr - 1, line_nr, false, { debug_line })
  else
    vim.api.nvim_buf_set_lines(0, line_nr, line_nr, false, { debug_line })
  end

  ensure_fmt_import()
  format_buffer()
end

local function insert_debug_print_word()
  insert_debug_print(vim.fn.expand("<cword>"), vim.api.nvim_win_get_cursor(0)[1])
end

local function insert_debug_print_selection()
  local expr, line_nr = visual_selection_text()

  if not expr then
    return
  end

  insert_debug_print(expr, line_nr)
end

local function is_debug_print_line(line)
  return trim_text(line):match('^fmt%.Printf%("DEBUG: .+=%%#v\\n", .+%)$') ~= nil
end

local function remove_debug_prints()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local kept = {}
  local removed = 0

  for _, line in ipairs(lines) do
    if is_debug_print_line(line) then
      removed = removed + 1
    else
      table.insert(kept, line)
    end
  end

  if removed == 0 then
    vim.notify("No Go debug prints found", vim.log.levels.INFO)
    return
  end

  vim.api.nvim_buf_set_lines(0, 0, -1, false, kept)
  vim.notify("Removed " .. removed .. " Go debug print" .. (removed == 1 and "" or "s"), vim.log.levels.INFO)
  remove_fmt_import_if_unused()
  format_buffer()
end

local function enable_inlay_hints(bufnr)
  if vim.lsp.inlay_hint then
    pcall(vim.lsp.inlay_hint.enable, true, { bufnr = bufnr })
  end
end

local function toggle_inlay_hints()
  if not vim.lsp.inlay_hint then
    vim.notify("Inlay hints are not available", vim.log.levels.WARN)
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr })

  vim.lsp.inlay_hint.enable(not enabled, { bufnr = bufnr })
end

function M.setup()
  local group = vim.api.nvim_create_augroup("rub_go", { clear = true })

  apply_go_highlights()

  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = apply_go_highlights,
  })

  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(event)
      if not go_filetypes[vim.bo[event.buf].filetype] then
        return
      end

      apply_go_highlights()
      enable_inlay_hints(event.buf)
    end,
  })

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "go", "gomod", "gowork", "gotmpl" },
    callback = function(event)
      apply_go_highlights()

      if vim.bo[event.buf].filetype == "go" then
        start_treesitter(event.buf)
      end

      vim.keymap.set("n", "<leader>gr", go_run_file, {
        buffer = event.buf,
        desc = "Go run current file",
      })

      vim.keymap.set("n", "<leader>gb", go_build, {
        buffer = event.buf,
        desc = "Go build all",
      })

      vim.keymap.set("n", "<leader>gv", go_vet, {
        buffer = event.buf,
        desc = "Go vet all",
      })

      vim.keymap.set("n", "<leader>gm", go_mod_tidy, {
        buffer = event.buf,
        desc = "Go mod tidy",
      })

      vim.keymap.set("n", "<leader>ta", go_test_all, {
        buffer = event.buf,
        desc = "Go test all",
      })

      vim.keymap.set("n", "<leader>tf", go_test_package, {
        buffer = event.buf,
        desc = "Go test package",
      })

      vim.keymap.set("n", "<leader>tl", go_test_last, {
        buffer = event.buf,
        desc = "Go test last run",
      })

      vim.keymap.set("n", "<leader>tt", go_test_nearest, {
        buffer = event.buf,
        desc = "Go test nearest",
      })

      vim.keymap.set("n", "<leader>f", format_buffer, {
        buffer = event.buf,
        desc = "Format Go file",
      })

      vim.keymap.set("n", "<leader>lh", toggle_inlay_hints, {
        buffer = event.buf,
        desc = "Toggle Go inlay hints",
      })

      vim.keymap.set("n", "<leader>dp", insert_debug_print_word, {
        buffer = event.buf,
        desc = "Insert Go debug print",
      })

      vim.keymap.set("v", "<leader>dp", insert_debug_print_selection, {
        buffer = event.buf,
        desc = "Insert Go debug print",
      })

      vim.keymap.set("n", "<leader>dP", remove_debug_prints, {
        buffer = event.buf,
        desc = "Remove Go debug prints",
      })
    end,
  })

  vim.api.nvim_create_user_command("GoRunFile", go_run_file, {})
  vim.api.nvim_create_user_command("GoBuild", go_build, {})
  vim.api.nvim_create_user_command("GoVet", go_vet, {})
  vim.api.nvim_create_user_command("GoModTidy", go_mod_tidy, {})
  vim.api.nvim_create_user_command("GoTestAll", go_test_all, {})
  vim.api.nvim_create_user_command("GoTestPackage", go_test_package, {})
  vim.api.nvim_create_user_command("GoTestNearest", go_test_nearest, {})
  vim.api.nvim_create_user_command("GoTestLast", go_test_last, {})
  vim.api.nvim_create_user_command("GoFmt", format_buffer, {})
end

return M
