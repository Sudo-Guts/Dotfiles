# N3 · Portapapeles

En Wayland, Neovim utiliza el proveedor nativo de `wl-copy` y `wl-paste`,
incluidos en el módulo base de Dotfiles. `y`, `yy` y los yanks visuales
sin registro explícito conservan sus registros locales y copian también a
`+`, con el tipo de selección original. `p` y `P` sin registro explícito
pegan desde `+`. Los operadores de borrado y cambio conservan sus registros
habituales y dejan intacto el portapapeles. Un borrado explícito a `+` sigue
siendo un corte. Si no hay proveedor, los comandos usan sus registros locales.

Para pegar desde un registro local, indica el nombre, por ejemplo `"0p`,
`"ap` o `""p` para el registro sin nombre. Con `""p` y `""P`, escribe el
recuento antes del prefijo (por ejemplo, `2""p`); Neovim informa el mismo
registro para el prefijo anónimo y para un pegado implícito.
Los atajos de Kitty para el portapapeles siguen disponibles en el terminal.

En una sesión Wayland, comprueba el proveedor con `:checkhealth vim.provider`.
`tests/nvim-runtime.lua` ejecuta junto a N1 y N2 las regresiones de N3 sobre
registro `0`, borrado, registro
explícito, selección visual, recuentos y repetición de pegado.
