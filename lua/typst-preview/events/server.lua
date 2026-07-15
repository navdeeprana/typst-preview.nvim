local servers = require 'typst-preview.servers'
local utils = require 'typst-preview.utils'

local M = {}

-- Namespace used to briefly focus the line we jumped to when following the
-- cursor from the preview back into the editor.
local focus_ns = vim.api.nvim_create_namespace 'typst-preview-focus'

---Highlight the line the cursor currently sits on in the current window, and
---clear it again as soon as the user makes a real cursor move or enters insert
---mode. Call this after the cursor has already been placed on the target line.
local function focus_line()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  -- The position we jumped to; a CursorMoved reporting this exact spot is the
  -- residual event from our own jump, not the user moving, so we ignore it.
  local origin = vim.api.nvim_win_get_cursor(win)

  vim.api.nvim_buf_clear_namespace(buf, focus_ns, 0, -1)
  vim.api.nvim_buf_set_extmark(buf, focus_ns, origin[1] - 1, 0, {
    line_hl_group = 'Visual',
  })

  vim.api.nvim_create_autocmd({ 'CursorMoved', 'InsertEnter' }, {
    buffer = buf,
    callback = function(args)
      if args.event == 'CursorMoved' then
        local pos = vim.api.nvim_win_get_cursor(win)
        if pos[1] == origin[1] and pos[2] == origin[2] then
          return -- our own jump, keep waiting for a real move
        end
      end
      vim.api.nvim_buf_clear_namespace(buf, focus_ns, 0, -1)
      return true -- delete this autocmd
    end,
  })
end

---Register event listener
---@param s Server
function M.add_listeners(s)
  servers.listen_scroll(s, function(event)
    local function editorScrollTo()
      utils.debug(event.end_.row .. ' ' .. event.end_.column)
      s.suppress = true
      local row = event.end_.row + 1
      local max_row = vim.fn.line '$'
      if row < 1 then
        row = 1
      end
      if row > max_row then
        row = max_row
      end
      local column = event.end_.column - 1
      local max_column = vim.fn.col '$' - 1
      if column < 0 then
        column = 0
      end
      if column > max_column then
        column = max_column
      end
      vim.api.nvim_win_set_cursor(0, { row, column })
      -- center the current line in the buffer
      vim.api.nvim_win_call(0, function()
        vim.cmd 'normal! zz'
      end)
      -- briefly highlight the line we landed on; cleared on the next real
      -- cursor move or when entering insert mode
      focus_line()
      vim.defer_fn(function()
        s.suppress = false
      end, 100)
    end

    if event.filepath ~= utils.get_buf_path(0) then
      vim.cmd('e ' .. vim.fn.fnameescape(event.filepath))
      vim.defer_fn(editorScrollTo, 100)
    else
      editorScrollTo()
    end
  end)
end

return M
