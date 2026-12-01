-- Autocmds are loaded on the VeryLazy event.
-- Defaults: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua

-- Transparency.
--
-- catppuccin's `transparent_background` clears Normal, but LazyVim loads a
-- number of plugins that set their own background *after* the colourscheme
-- applies — the dashboard, the file tree, floating windows, the sign column.
-- Clearing them on every ColorScheme event is the only approach that survives
-- a theme reload or a lazy-loaded plugin arriving late.
local transparent = {
  "Normal",
  "NormalNC",
  "NormalFloat",
  "FloatBorder",
  "FloatTitle",
  "SignColumn",
  "LineNr",
  "CursorLineNr",
  "EndOfBuffer",
  "MsgArea",
  "MsgSeparator",
  "VertSplit",
  "WinSeparator",
  "StatusLine",
  "StatusLineNC",
  "TabLine",
  "TabLineFill",
  "WinBar",
  "WinBarNC",
  "Folded",
  -- neo-tree
  "NeoTreeNormal",
  "NeoTreeNormalNC",
  "NeoTreeEndOfBuffer",
  "NeoTreeWinSeparator",
  -- snacks
  "SnacksNormal",
  "SnacksNormalNC",
  "SnacksDashboardNormal",
  "SnacksPickerNormal",
  -- telescope, if the extra is ever enabled
  "TelescopeNormal",
  "TelescopeBorder",
  -- diagnostics gutter
  "DiagnosticSignError",
  "DiagnosticSignWarn",
  "DiagnosticSignInfo",
  "DiagnosticSignHint",
}

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("user_transparency", { clear = true }),
  callback = function()
    for _, group in ipairs(transparent) do
      local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = group })
      if ok then
        hl.bg = nil
        hl.ctermbg = nil
        vim.api.nvim_set_hl(0, group, hl)
      end
    end
  end,
})
