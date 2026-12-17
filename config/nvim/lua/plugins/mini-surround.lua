return {
  "nvim-mini/mini.surround",
  keys = {
    { "gza", mode = { "n", "x" }, desc = "Añadir delimitadores" },
    { "gzd", desc = "Eliminar delimitadores" },
    { "gzr", desc = "Cambiar delimitadores" },
    { "gzf", desc = "Buscar delimitador a la derecha" },
    { "gzF", desc = "Buscar delimitador a la izquierda" },
    { "gzh", desc = "Resaltar delimitadores" },
  },
  opts = {
    mappings = {
      add = "gza",
      delete = "gzd",
      replace = "gzr",
      find = "gzf",
      find_left = "gzF",
      highlight = "gzh",
      update_n_lines = "",
      suffix_last = "",
      suffix_next = "",
    },
  },
}
