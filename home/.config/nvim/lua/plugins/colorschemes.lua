-- rose-pine is the main colorscheme (matches the alacritty theme).
-- Others are loaded only when selected with `:colorscheme <name>`.
return {
    {
        "rose-pine/neovim",
        name = "rose-pine",
        lazy = false,
        priority = 1000,
        config = function()
            vim.cmd("colorscheme rose-pine")
        end,
    },
    {
        "vague-theme/vague.nvim",
        lazy = true,
        config = function()
            require("vague").setup({})
        end,
    },
    {
        "catppuccin/nvim",
        name = "catppuccin",
        lazy = true,
    },
}
