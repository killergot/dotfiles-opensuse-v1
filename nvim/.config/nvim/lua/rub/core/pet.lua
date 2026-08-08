local M = {}

local ns = vim.api.nvim_create_namespace("rub_pet")

local state = {
  enabled = false,
  timer = nil,
  buf = nil,
  row = nil,
  col = 0,
  dir = 1,
  frame = 1,
  overlay_ticks = 0,
  idle_ticks = 0,
  sleep_ticks = 0,
  tick = 0,
  initialized = false,
  cleanup_registered = false,
}

local animations = {
  walk = { "😺", "😸", "😺", "😼" },
  idle = { "😺", "😽" },
  sleep = { "😴", "💤" },
}

local function clear(buf)
  if buf and vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  end
end

local function pet_width()
  return vim.fn.strdisplaywidth(M.frame())
end

local function usable_buffer(buf)
  if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_is_loaded(buf) then
    return false
  end

  if vim.bo[buf].buftype ~= "" then
    return false
  end

  local filetype = vim.bo[buf].filetype
  if filetype == "help" or filetype == "qf" or filetype:match("^dapui_") or filetype == "dap-repl" then
    return false
  end

  return vim.api.nvim_buf_line_count(buf) < 50000
end

local function visible_range()
  return vim.fn.line("w0") - 1, vim.fn.line("w$") - 1
end

local function reset_position(buf)
  local top, bottom = visible_range()
  local cursor = vim.api.nvim_win_get_cursor(0)

  state.buf = buf
  state.row = math.max(top, math.min(bottom, cursor[1] - 1))
  state.col = math.max(0, cursor[2] + 3)
  state.dir = math.random(0, 1) == 0 and -1 or 1
  state.overlay_ticks = 0
  state.idle_ticks = 0
  state.sleep_ticks = 0
end

local function update_position(buf)
  local top, bottom = visible_range()

  if state.buf ~= buf then
    clear(state.buf)
    reset_position(buf)
  end

  if not state.row or state.row < top or state.row > bottom then
    reset_position(buf)
  end

  if math.random(1, 12) == 1 then
    state.dir = -state.dir
  end

  if state.sleep_ticks > 0 then
    state.sleep_ticks = state.sleep_ticks - 1
    return
  end

  if state.idle_ticks > 0 then
    state.idle_ticks = state.idle_ticks - 1
  elseif math.random(1, 90) == 1 then
    state.sleep_ticks = math.random(8, 18)
    return
  elseif math.random(1, 35) == 1 then
    state.idle_ticks = math.random(4, 10)
  end

  if state.idle_ticks == 0 and state.tick % 7 == 0 then
    local next_row = math.max(top, math.min(bottom, state.row + math.random(-1, 1)))
    local next_line = vim.api.nvim_buf_get_lines(buf, next_row, next_row + 1, false)[1] or ""

    if #next_line >= state.col then
      state.row = next_row
    end
  end

  local line = vim.api.nvim_buf_get_lines(buf, state.row, state.row + 1, false)[1] or ""
  local max_col = math.max(0, #line - pet_width())

  if state.col <= 0 then
    state.dir = 1
  elseif state.col >= max_col then
    state.dir = -1
  end

  if state.idle_ticks == 0 then
    state.col = math.max(0, math.min(max_col, state.col + state.dir))
  end

  if state.overlay_ticks > 0 then
    state.overlay_ticks = state.overlay_ticks - 1
  elseif #line > pet_width() + 6 and state.col < max_col and math.random(1, 16) == 1 then
    state.overlay_ticks = math.random(3, 7)
  end
end

local function ensure_initialized()
  if state.initialized then
    return
  end

  state.initialized = true
  math.randomseed(vim.uv.hrtime())
  vim.api.nvim_set_hl(0, "RubPet", { fg = "#f9e2af", bold = true })
end

local function ensure_cleanup()
  if state.cleanup_registered then
    return
  end

  state.cleanup_registered = true

  local group = vim.api.nvim_create_augroup("rub_pet", { clear = true })

  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      if state.timer then
        state.timer:stop()
        state.timer:close()
        state.timer = nil
      end
    end,
  })
end

function M.frame()
  local frames

  if state.sleep_ticks > 0 then
    frames = animations.sleep
  elseif state.idle_ticks > 0 then
    frames = animations.idle
  else
    frames = animations.walk
  end

  return frames[(state.frame - 1) % #frames + 1]
end

local function render(buf)
  clear(buf)

  local line = vim.api.nvim_buf_get_lines(buf, state.row, state.row + 1, false)[1] or ""
  local frame = M.frame()
  local over_text = state.overlay_ticks > 0 and #line > pet_width()
  local col = math.min(state.col, #line)

  local opts = {
    id = 1,
    virt_text = { { frame, "RubPet" } },
    virt_text_hide = true,
    hl_mode = "combine",
    priority = 220,
    strict = false,
  }

  if over_text then
    opts.virt_text_pos = "overlay"
    vim.api.nvim_buf_set_extmark(buf, ns, state.row, col, opts)
  else
    opts.virt_text_pos = "inline"
    vim.api.nvim_buf_set_extmark(buf, ns, state.row, col, opts)
  end
end

function M.tick()
  if not state.enabled then
    return
  end

  local mode = vim.api.nvim_get_mode().mode
  local buf = vim.api.nvim_get_current_buf()

  if mode:match("^[iR]") or not usable_buffer(buf) then
    clear(state.buf)
    return
  end

  state.tick = state.tick + 1
  state.frame = state.frame + 1

  update_position(buf)
  render(buf)
end

function M.start(opts)
  opts = opts or {}

  if state.enabled then
    return
  end

  ensure_initialized()
  ensure_cleanup()

  state.enabled = true
  state.timer = state.timer or vim.uv.new_timer()
  state.timer:start(0, 180, vim.schedule_wrap(M.tick))

  if not opts.silent then
    vim.notify("Pet started", vim.log.levels.INFO)
  end
end

function M.stop(opts)
  opts = opts or {}

  if not state.enabled then
    return
  end

  state.enabled = false

  if state.timer then
    state.timer:stop()
  end

  clear(state.buf)

  if not opts.silent then
    vim.notify("Pet stopped", vim.log.levels.INFO)
  end
end

function M.toggle()
  if state.enabled then
    M.stop()
  else
    M.start()
  end
end

function M.setup()
  vim.api.nvim_create_user_command("PetStart", function()
    M.start()
  end, {})

  vim.api.nvim_create_user_command("PetStop", function()
    M.stop()
  end, {})

  vim.api.nvim_create_user_command("PetToggle", M.toggle, {})
end

return M
