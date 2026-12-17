local M = {}

local function is_editing_window(win)
  local buf = vim.bo[vim.api.nvim_win_get_buf(win)]
  return buf.buftype == ""
    and buf.filetype ~= "alpha"
    and buf.filetype ~= "oil"
    and not vim.startswith(buf.filetype, "Telescope")
end

local function update(win, mode)
  local visible = mode == "n" and is_editing_window(win) and not vim.w[win].guts_whitespace_disabled
  if vim.wo[win].list ~= visible then
    vim.wo[win].list = visible
  end
end

local function refresh(mode)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    update(win, mode)
  end
end

function M.toggle()
  local win = vim.api.nvim_get_current_win()
  if is_editing_window(win) then
    vim.w[win].guts_whitespace_disabled = not vim.w[win].guts_whitespace_disabled
    update(win, vim.api.nvim_get_mode().mode)
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("GutsWhitespace", { clear = true })
  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    callback = function()
      refresh(vim.v.event.new_mode)
    end,
  })
  vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter", "WinEnter", "FileType" }, {
    group = group,
    callback = function()
      refresh(vim.api.nvim_get_mode().mode)
    end,
  })
  refresh(vim.api.nvim_get_mode().mode)
end

return M
