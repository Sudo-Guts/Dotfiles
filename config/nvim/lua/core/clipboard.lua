local M = {}

function M.setup()
  vim.api.nvim_create_autocmd("TextYankPost", {
    group = vim.api.nvim_create_augroup("GutsClipboard", { clear = true }),
    callback = function()
      local event = vim.v.event
      if event.operator == "y" and event.regname == "" and vim.fn.has("clipboard") == 1 then
        vim.fn.setreg("+", event.regcontents, event.regtype)
      end
    end,
  })

  for _, key in ipairs({ "p", "P" }) do
    -- v:register reports '"' for both the implicit and the explicit unnamed register.
    vim.keymap.set({ "n", "x" }, '""' .. key, '""' .. key, { desc = "Pegar del registro local sin nombre" })
    vim.keymap.set({ "n", "x" }, key, function()
      if vim.v.register == '"' and vim.fn.has("clipboard") == 1 then
        return '"+' .. key
      end
      return key
    end, { expr = true, desc = "Pegar (portapapeles para el registro implícito)" })
  end
end

return M
