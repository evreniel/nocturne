-- Nocturne: Neovim starter configuration.
-- Stow manages this file. Existing files are backed up by ./install.sh.

vim.g.mapleader = " "
vim.g.maplocalleader = " "

local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.termguicolors = true
opt.wrap = false
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.expandtab = true
opt.shiftwidth = 4
opt.tabstop = 4
opt.softtabstop = 4
opt.smartindent = true
opt.ignorecase = true
opt.smartcase = true
opt.incsearch = true
opt.hlsearch = true
opt.splitright = true
opt.splitbelow = true
opt.undofile = true
opt.updatetime = 250
opt.timeoutlen = 300
opt.mouse = "a"
opt.list = false
opt.swapfile = false

local undodir = vim.fn.stdpath("state") .. "/undo"
if vim.fn.isdirectory(undodir) == 0 then
    vim.fn.mkdir(undodir, "p")
end
opt.undodir = undodir

vim.cmd("syntax enable")
vim.cmd("filetype plugin indent on")

local theme_file = vim.fn.expand("~/.local/state/nocturne/theme/nvim.lua")
local function load_nocturne_theme()
    if vim.fn.filereadable(theme_file) == 1 then
        dofile(theme_file)
    else
        vim.o.background = "dark"
        vim.notify("Nocturne theme file not found: " .. theme_file, vim.log.levels.WARN)
    end
end
load_nocturne_theme()

vim.api.nvim_create_user_command("NocturneTheme", load_nocturne_theme, {})

vim.keymap.set("n", "<leader>w", "<cmd>write<cr>", { desc = "Save file" })
vim.keymap.set("n", "<leader>q", "<cmd>quit<cr>", { desc = "Quit window" })
vim.keymap.set("n", "<C-s>", "<cmd>write<cr>", { desc = "Save file" })
vim.keymap.set("i", "<C-s>", "<Esc><cmd>write<cr>", { desc = "Save file" })
vim.keymap.set("n", "<C-h>", "<C-w>h", { desc = "Focus left split" })
vim.keymap.set("n", "<C-j>", "<C-w>j", { desc = "Focus lower split" })
vim.keymap.set("n", "<C-k>", "<C-w>k", { desc = "Focus upper split" })
vim.keymap.set("n", "<C-l>", "<C-w>l", { desc = "Focus right split" })
vim.keymap.set("n", "<leader>f", function()
    vim.lsp.buf.format({ async = true })
end, { desc = "Format buffer" })

if vim.diagnostic then
    vim.diagnostic.config({
        virtual_text = true,
        signs = true,
        underline = true,
        update_in_insert = false,
        severity_sort = true,
    })
end

-- Recommended plugins (install with your plugin manager):
--   folke/tokyonight.nvim            colorscheme support alongside generated Nocturne colors
--   nvim-telescope/telescope.nvim    fuzzy finder
--   nvim-tree/nvim-tree.lua          file explorer
--   neovim/nvim-lspconfig            language server client
--   mason-org/mason.nvim             language server installer
--   nvim-treesitter/nvim-treesitter  parser-based highlighting
--   lewis6991/gitsigns.nvim          git signs in the sign column
--   folke/which-key.nvim             keymap discovery
--   nvim-lualine/lualine.nvim        statusline
