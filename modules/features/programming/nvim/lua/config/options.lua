-- Options are loaded before lazy.nvim starts.
-- Defaults: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
vim.opt.relativenumber = false

-- Notes are written in both languages; the Spanish dictionary comes from neovim.nix.
vim.opt.spelllang = { "en", "es" }

-- Database connections for vim-dadbod-ui and sqls. Only the well-known local Supabase default
-- lives here; real ones come from DB_UI_<NAME> environment variables (e.g. a project's direnv)
-- or :DBUIAddConnection, both outside git.
vim.g.dbs = { supabase_local = "postgresql://postgres:postgres@127.0.0.1:54322/postgres" }
