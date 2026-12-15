-- Hightlight yanked text.
vim.api.nvim_create_autocmd("TextYankPost", {
    desc = "Hightlight selection on yank",
    group = vim.api.nvim_create_augroup("arkdot/highlight_yank", { clear = true }),
    pattern = "*",
    callback = function()
        vim.hl.on_yank({ timeout = 200 })
    end,
})

-- Indent with 2 spaces for web files.
vim.api.nvim_create_autocmd("FileType", {
    desc = "2-space indentation for web files",
    group = vim.api.nvim_create_augroup("arkdot/web_indent", { clear = true }),
    pattern = { "html", "htmldjango", "css", "javascript" },
    callback = function()
        vim.opt_local.tabstop = 2
        vim.opt_local.shiftwidth = 2
        vim.opt_local.softtabstop = 2
        vim.opt_local.expandtab = true
    end,
})
