local M = {}

local function trim_text(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function current_file_dir()
  local file = vim.api.nvim_buf_get_name(0)

  if file == "" then
    return vim.fn.getcwd()
  end

  return vim.fs.dirname(file)
end

local function target_line(line)
  if line:match("^%s") or line:match("^#") or not line:find(":", 1, true) then
    return
  end

  if line:match("^%s*[%w_%.%-]+%s*[:+?]?=") then
    return
  end

  local before_colon = line:match("^([^:]+):")
  if not before_colon then
    return
  end

  local targets = {}
  for target in before_colon:gmatch("%S+") do
    if not target:match("^%.") then
      table.insert(targets, target)
    end
  end

  if #targets == 0 then
    return
  end

  return targets
end

local function variable_name_at_cursor()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  local before = line:sub(1, col)
  local after = line:sub(col + 1)

  local prefix = before:match("%$%(([%w_%.%-]+)$") or before:match("%${([%w_%.%-]+)$")
  if prefix then
    return prefix .. (after:match("^([%w_%.%-]*)") or "")
  end

  return vim.fn.expand("<cword>")
end

local function variable_definition(line, name)
  return line:match("^%s*" .. vim.pesc(name) .. "%s*[:+?]?=") ~= nil
end

local function target_definition(line, name)
  local targets = target_line(line)

  if not targets then
    return false
  end

  for _, target in ipairs(targets) do
    if target == name then
      return true
    end
  end

  return false
end

local function collect_targets()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local items = {}

  for lnum, line in ipairs(lines) do
    local targets = target_line(line)

    if targets then
      for _, target in ipairs(targets) do
        table.insert(items, {
          filename = vim.api.nvim_buf_get_name(0),
          lnum = lnum,
          col = 1,
          text = target .. "  " .. trim_text(line),
        })
      end
    end
  end

  return items
end

local function show_targets()
  local items = collect_targets()

  if #items == 0 then
    vim.notify("No Makefile targets found", vim.log.levels.INFO)
    return
  end

  vim.fn.setqflist({}, " ", {
    title = "Makefile targets",
    items = items,
  })
  vim.cmd("copen")
end

local function goto_definition()
  local name = variable_name_at_cursor()

  if name == "" then
    return
  end

  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

  for lnum, line in ipairs(lines) do
    if variable_definition(line, name) or target_definition(line, name) then
      vim.api.nvim_win_set_cursor(0, { lnum, 0 })
      return
    end
  end

  vim.notify("No Makefile definition found for " .. name, vim.log.levels.INFO)
end

local function find_references()
  local name = variable_name_at_cursor()

  if name == "" then
    return
  end

  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local items = {}
  local pattern = vim.pesc(name)

  for lnum, line in ipairs(lines) do
    local col = line:find(pattern)

    if col then
      table.insert(items, {
        filename = vim.api.nvim_buf_get_name(0),
        lnum = lnum,
        col = col,
        text = line,
      })
    end
  end

  if #items == 0 then
    vim.notify("No Makefile references found for " .. name, vim.log.levels.INFO)
    return
  end

  vim.fn.setqflist({}, " ", {
    title = "Makefile references: " .. name,
    items = items,
  })
  vim.cmd("copen")
end

local function open_float(title, lines)
  local width = 0
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end

  width = math.min(math.max(width + 4, 40), vim.o.columns - 4)
  local height = math.min(#lines, vim.o.lines - 6)
  local row = math.floor((vim.o.lines - height) / 2 - 1)
  local col = math.floor((vim.o.columns - width) / 2)

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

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

  local close = function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  vim.keymap.set("n", "q", close, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true })
end

local function hover()
  local name = variable_name_at_cursor()

  if name == "" then
    return
  end

  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

  for lnum, line in ipairs(lines) do
    if variable_definition(line, name) then
      open_float("Makefile variable", {
        name,
        "",
        trim_text(line),
      })
      return
    end

    if target_definition(line, name) then
      local details = { name, "", trim_text(line) }

      for index = lnum + 1, #lines do
        local recipe = lines[index]

        if not recipe:match("^%s") or recipe:match("^%s*$") then
          break
        end

        table.insert(details, recipe)
      end

      open_float("Makefile target", details)
      return
    end
  end

  vim.notify("No Makefile info found for " .. name, vim.log.levels.INFO)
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

local function nearest_target()
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

  for lnum = cursor_line, 1, -1 do
    local targets = target_line(lines[lnum] or "")

    if targets then
      return targets[1]
    end
  end
end

local function make_dry_run(target)
  local args = { "make", "--dry-run", "--warn-undefined-variables" }

  if target and target ~= "" then
    table.insert(args, target)
  end

  terminal_command(shellescape_list(args), current_file_dir())
end

local function check_default_target()
  make_dry_run(nil)
end

local function check_nearest_target()
  local target = nearest_target()

  if not target then
    vim.notify("No Makefile target found near cursor", vim.log.levels.WARN)
    return
  end

  make_dry_run(target)
end

local function check_prompt_target()
  local target = vim.fn.input("make target: ")

  if target == "" then
    return
  end

  make_dry_run(target)
end

local function trim_trailing_whitespace()
  local view = vim.fn.winsaveview()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local changed = false

  for index, line in ipairs(lines) do
    local trimmed = line:gsub("%s+$", "")

    if trimmed ~= line then
      lines[index] = trimmed
      changed = true
    end
  end

  if changed then
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  end

  vim.fn.winrestview(view)
end

function M.setup()
  vim.api.nvim_create_autocmd("FileType", {
    pattern = "make",
    callback = function(event)
      vim.bo[event.buf].expandtab = false
      vim.bo[event.buf].tabstop = 4
      vim.bo[event.buf].shiftwidth = 4
      vim.bo[event.buf].softtabstop = 0

      vim.keymap.set("n", "gd", goto_definition, {
        buffer = event.buf,
        desc = "Makefile go to definition",
      })

      vim.keymap.set("n", "gr", find_references, {
        buffer = event.buf,
        desc = "Makefile references",
      })

      vim.keymap.set("n", "K", hover, {
        buffer = event.buf,
        desc = "Makefile hover",
      })

      vim.keymap.set("n", "<leader>ds", show_targets, {
        buffer = event.buf,
        desc = "Makefile targets",
      })

      vim.keymap.set("n", "<leader>f", trim_trailing_whitespace, {
        buffer = event.buf,
        desc = "Format Makefile whitespace",
      })

      vim.keymap.set("n", "<leader>mc", check_default_target, {
        buffer = event.buf,
        desc = "Makefile dry-run default target",
      })

      vim.keymap.set("n", "<leader>mt", check_nearest_target, {
        buffer = event.buf,
        desc = "Makefile dry-run nearest target",
      })

      vim.keymap.set("n", "<leader>mT", check_prompt_target, {
        buffer = event.buf,
        desc = "Makefile dry-run prompted target",
      })
    end,
  })

  vim.api.nvim_create_user_command("MakefileTargets", show_targets, {})
  vim.api.nvim_create_user_command("MakefileCheck", check_default_target, {})
  vim.api.nvim_create_user_command("MakefileCheckTarget", check_prompt_target, {})
end

return M
