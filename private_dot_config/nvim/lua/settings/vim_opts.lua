-- @OPTIONS

-- leadermap
vim.g.mapleader = " "

-- indentation
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.expandtab = true
vim.opt.smartindent = true

-- mode
vim.opt.showmode = false

-- fillchars (tilde)
vim.o.fillchars = "eob: "

-- floating windows
vim.o.winborder = "rounded"

-- cursor line
vim.o.cursorline = true

-- relative number
vim.opt.number = true
vim.opt.relativenumber = true

-- split
vim.opt.splitbelow = true
vim.opt.splitright = true

-- clipboard
vim.opt.clipboard = "unnamedplus"

-- scrolling
vim.opt.scrolloff = 999
vim.opt.scrolloffpad = 1 -- keep the cursor centered at the end of the file too

-- v-block
vim.opt.virtualedit = "block"

-- replace split
vim.opt.inccommand = "split"

-- autoread changes
vim.o.autoread = true

-- cmdline
vim.opt.ignorecase = true
vim.opt.signcolumn = "yes"

-- inlay_hint
vim.lsp.inlay_hint.enable(true)

-- undofile/undodir
vim.opt.undofile = true
local undodir = vim.fn.expand("~/.config/nvim/undodir")
if vim.fn.isdirectory(undodir) == 0 then
	vim.fn.mkdir(undodir, "p")
end
vim.opt.undodir = undodir

-- wrapping in normal files
vim.opt.wrap = false
-- spell checker/wrapping in txt/md
vim.api.nvim_create_autocmd("FileType", {
	pattern = { "markdown", "text" },
	callback = function()
		vim.opt_local.spell = true
		vim.opt_local.spelllang = { "es", "en" } -- español/english
		vim.opt_local.wrap = true
		vim.opt_local.linebreak = true
		vim.opt_local.breakindent = true
	end,
})

-- undotree
vim.cmd("packadd nvim.undotree")

-- command menu autocompletion
vim.o.wildmode = "noselect:lastused,full"
vim.o.wildoptions = "pum"
vim.api.nvim_create_autocmd("CmdlineChanged", {
	pattern = { ":", "?" },
	callback = function()
		-- no popup while typing a w*/q* command name (:w, :q, :wq, :qa...)
		if vim.fn.getcmdtype() == ":" and vim.fn.getcmdline():match("^%s*[wq]%a*!?$") then
			return
		end
		vim.fn.wildtrigger()
	end,
})

-- ui
require("vim._core.ui2").enable({ enable = true })

-- highlight yanked/put text
vim.api.nvim_create_autocmd({ "TextYankPost", "TextPutPost" }, {
	desc = "Flash the yanked or put region",
	callback = function()
		vim.hl.hl_op({ higroup = "IncSearch", timeout = 300 })
	end,
})
