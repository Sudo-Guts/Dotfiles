-- ============================================================
-- Catppuccin Configuration
-- ============================================================
--
-- GUTS Dotfiles
-- Theme: Catppuccin Mocha
--
-- ============================================================

return {
  "catppuccin/nvim",
  name = "catppuccin",
  lazy = false,
  priority = 1000,

  opts = {
    -- ========================================================
    -- Appearance
    -- ========================================================

    flavour = "mocha",
    transparent_background = true,

    -- ========================================================
    -- Integrations
    -- ========================================================

    integrations = {
      cmp = true,
      gitsigns = true,
      treesitter = true,
      notify = true,
      mason = true,
      which_key = true,
      dap = true,
      dap_ui = true,
      render_markdown = true,
      telescope = { enabled = true },
      native_lsp = { enabled = true },
      mini = { enabled = true },
    },

    -- ========================================================
    -- GUTS Mocha Highlights
    -- ========================================================

    custom_highlights = function(colors)
      return {
        -- Numero de linea actual.
        CursorLineNr = {
          fg = colors.mauve,
          bold = true,
        },

        Whitespace = { fg = colors.surface2 },

        -- Separadores de ventanas.
        WinSeparator = {
          fg = colors.surface1,
        },

        -- Ventanas flotantes.
        NormalFloat = {
          fg = colors.text,
          bg = colors.mantle,
        },

        FloatBorder = {
          fg = colors.surface2,
          bg = colors.mantle,
        },

        FloatTitle = {
          fg = colors.mauve,
          bg = colors.mantle,
          bold = true,
        },

        -- Dashboard.
        AlphaHeaderLabel = {
          fg = colors.mauve,
          bold = true,
        },
      }
    end,
  },

  -- ==========================================================
  -- Initialization
  -- ==========================================================

  config = function(_, opts)
    require("catppuccin").setup(opts)
    vim.cmd.colorscheme("catppuccin-mocha")
  end,
}
