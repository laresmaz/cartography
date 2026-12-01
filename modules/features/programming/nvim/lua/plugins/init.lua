-- Plugins on top of LazyVim: theme, statusline, inline images, formatters and linters, Tailwind, SQL, Obsidian, Claude Code.
return {
  -- Catppuccin Mocha, the same palette as Waybar, Rofi, Ghostty and the
  -- prompt. `flake.lib.palettes.catppuccinMocha` is the Nix-side copy of these
  -- exact colours.
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    opts = {
      flavour = "mocha",
      -- Ghostty is 85% opaque; this lets that show through instead of Neovim
      -- painting its own solid background over it.
      transparent_background = true,
      float = { transparent = true, solid = false },
      integrations = {
        blink_cmp = true,
        gitsigns = true,
        lsp_trouble = true,
        mason = true,
        neotree = true,
        snacks = true,
        treesitter = true,
        which_key = true,
      },
    },
  },

  {
    "LazyVim/LazyVim",
    -- Not "catppuccin": Neovim 0.12 ships a built-in theme by that name that wins and ignores the opts above.
    opts = { colorscheme = "catppuccin-mocha" },
  },

  -- Inline images. Ghostty speaks the kitty graphics protocol, so this works
  -- in the terminal rather than needing a GUI Neovim.
  {
    "folke/snacks.nvim",
    opts = {
      image = { enabled = true },
      -- The explorer previews the hovered file in the main window, to its right.
      picker = { sources = { explorer = { layout = { preview = "main" } } } },
    },
  },

  -- The parsers snacks.image wants for rendering images inside documents.
  -- LazyVim's language extras already cover typescript, python, go and c#.
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "css", "scss" } },
  },

  -- Statusline. Round separators, the same U+E0B4/U+E0B6 pair the shell prompt
  -- uses, so the editor and the terminal agree.
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.options = opts.options or {}
      opts.options.theme = "catppuccin"
      opts.options.section_separators = { left = "", right = "" }
      opts.options.component_separators = { left = "", right = "" }
      -- Let the terminal show through rather than painting a bar.
      opts.options.globalstatus = true
      return opts
    end,
  },

  -- Formatters. LazyVim's language extras set sensible defaults; these are the
  -- deliberate departures — alejandra over nixfmt to match `nix fmt` in this
  -- repo, ruff over black for Python, gofumpt over gofmt for Go.
  {
    "stevearc/conform.nvim",
    optional = true,
    opts = {
      formatters_by_ft = {
        nix = { "alejandra" },
        python = { "ruff_format", "ruff_organize_imports" },
        go = { "gofumpt" },
        cs = { "csharpier" },

        -- Deno formats its own files; everything else goes through prettier.
        javascript = { "prettierd" },
        typescript = { "prettierd" },
        javascriptreact = { "prettierd" },
        typescriptreact = { "prettierd" },
        json = { "prettierd" },
        jsonc = { "prettierd" },
        yaml = { "prettierd" },
        markdown = { "prettierd" },
      },
    },
  },

  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = {
      linters_by_ft = {
        nix = { "statix" },
        go = { "golangcilint" },
      },
    },
  },

  -- Tailwind classes under the cursor, expanded to their CSS. It asks the
  -- tailwindcss server for each class, so that server has to be running.
  {
    "neovim/nvim-lspconfig",
    -- mason = false: the server comes from Nix (typescript.nix), not Mason.
    opts = { servers = { tailwindcss = { mason = false } } },
  },

  -- Nix, C# and Lua tooling comes from Nix: Mason would need cargo, wget and unzip to fetch them, and the binaries it
  -- downloads rarely run on NixOS. nixd (programming/default.nix) replaces the nix extra's nil.
  {
    "neovim/nvim-lspconfig",
    opts = { servers = { nil_ls = { enabled = false }, nixd = { mason = false }, omnisharp = { mason = false } } },
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = vim.tbl_filter(function(tool)
        return tool ~= "stylua"
      end, opts.ensure_installed or {})
    end,
  },
  {
    "ruicsh/tailwind-hover.nvim",
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {},
    keys = {
      { "<leader>ck", "<cmd>TailwindHover<cr>", desc = "Tailwind Hover" },
    },
  },

  -- SQL. The lang.sql extra (lazy.lua) brings vim-dadbod, the dadbod-ui drawer
  -- (<leader>D) and blink completion; sqls adds a language server that can run
  -- queries from any .sql file, against the same connections dadbod-ui sees.
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      -- sqls names drivers its own way; dadbod URLs work as its dataSourceName.
      local drivers = { postgres = "postgresql", postgresql = "postgresql", sqlserver = "mssql" }
      local urls = vim.tbl_values(vim.g.dbs or {})
      for name, url in pairs(vim.fn.environ()) do
        if name:match("^DB_UI_") then
          table.insert(urls, url)
        end
      end
      local connections = {}
      for _, url in ipairs(urls) do
        local driver = drivers[url:match("^(%w+)://")]
        if driver then
          table.insert(connections, { driver = driver, dataSourceName = url })
        end
      end
      -- mason = false: the server comes from Nix (sql.nix), not Mason.
      opts.servers.sqls = { mason = false, settings = { sqls = { connections = connections } } }
    end,
  },
  {
    "nanotee/sqls.nvim",
    ft = { "sql", "mysql", "plsql" },
    keys = {
      { "<leader>cq", "<cmd>SqlsExecuteQuery<cr>", ft = "sql", desc = "Run Query (sqls)" },
      { "<leader>cq", ":SqlsExecuteQuery<cr>", ft = "sql", mode = "v", desc = "Run Selection (sqls)" },
      { "<leader>cQ", "<cmd>SqlsSwitchConnection<cr>", ft = "sql", desc = "Switch Connection (sqls)" },
    },
  },

  -- Obsidian vaults in Neovim: wikilinks, backlinks, daily notes and search, on the same files the Obsidian app uses.
  {
    "obsidian-nvim/obsidian.nvim",
    version = "*",
    ft = "markdown",
    cmd = "Obsidian",
    opts = {
      legacy_commands = false,
      -- The first workspace is the default one.
      workspaces = {
        { name = "second-brain", path = "~/Notes/SecoundBrain" },
        { name = "programing", path = "~/Notes/Programing" },
        { name = "house", path = "~/Notes/House" },
      },
      picker = { name = "snacks.pick" },
      -- The markdown extra's render-markdown already draws checkboxes and headings; two renderers fight.
      ui = { enable = false },
    },
    keys = {
      { "<leader>oo", "<cmd>Obsidian quick_switch<cr>", desc = "Open Note" },
      { "<leader>os", "<cmd>Obsidian search<cr>", desc = "Search Notes" },
      { "<leader>on", "<cmd>Obsidian new<cr>", desc = "New Note" },
      { "<leader>ot", "<cmd>Obsidian today<cr>", desc = "Today's Note" },
      { "<leader>ob", "<cmd>Obsidian backlinks<cr>", desc = "Backlinks" },
      { "<leader>ow", "<cmd>Obsidian workspace<cr>", desc = "Switch Vault" },
    },
  },

  -- Claude Code inside Neovim.
  {
    "coder/claudecode.nvim",
    dependencies = { "folke/snacks.nvim" },
    config = true,
    cmd = {
      "ClaudeCode",
      "ClaudeCodeFocus",
      "ClaudeCodeSelectModel",
      "ClaudeCodeAdd",
      "ClaudeCodeSend",
      "ClaudeCodeTreeAdd",
      "ClaudeCodeStatus",
      "ClaudeCodeStart",
      "ClaudeCodeStop",
      "ClaudeCodeOpen",
      "ClaudeCodeClose",
      "ClaudeCodeDiffAccept",
      "ClaudeCodeDiffDeny",
      "ClaudeCodeCloseAllDiffs",
    },
    keys = {
      { "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude" },
      { "<leader>af", "<cmd>ClaudeCodeFocus<cr>", desc = "Focus Claude" },
      { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send to Claude" },
    },
  },
}
