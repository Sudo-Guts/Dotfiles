local M = {}

M.enabled = vim.fn.filereadable(vim.fn.expand("~/.local/share/guts-desktop/gks/kitty.conf")) == 1

local function resize()
    local commands = {
        h = "vertical resize -3", l = "vertical resize +3",
        j = "resize +3", k = "resize -3",
    }
    while true do
        vim.api.nvim_echo({ { "Redimensionar con hjkl · Esc para salir" } }, false, {})
        local command = commands[vim.fn.getcharstr()]
        if not command then
            vim.cmd.redraw()
            return
        end
        vim.cmd(command)
        vim.cmd.redraw()
    end
end

function M.setup()
    local function map(key, action, description)
        vim.keymap.set("n", "<leader>" .. key, action, { desc = description })
    end
    for _, key in ipairs({ "h", "j", "k", "l" }) do
        map(key, "<C-w>" .. key, "Enfocar ventana " .. key)
        map(key:upper(), "<C-w>" .. key:upper(), "Mover ventana " .. key)
    end
    map("<CR>", "<Cmd>split<CR>", "Crear vista del buffer")
    map("<Del>", "<Cmd>confirm close<CR>", "Cerrar vista")
    map("x", "<Cmd>vsplit<CR>", "Dividir izquierda/derecha")
    map("y", "<Cmd>split<CR>", "Dividir arriba/abajo")
    map(",", "<Cmd>bprevious<CR>", "Buffer anterior")
    map(".", "<Cmd>bnext<CR>", "Buffer siguiente")
    map("wr", resize, "Redimensionar ventana")
    map("ws", "<Cmd>write<CR>", "Guardar archivo")
    map("w,", "<C-w>h", "Ventana izquierda")
    map("w.", "<C-w>l", "Ventana derecha")
end

return M
