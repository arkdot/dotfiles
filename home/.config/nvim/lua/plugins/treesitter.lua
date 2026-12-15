-- nvim-treesitter `main` branch: the plugin only installs parsers (requires the
-- tree-sitter CLI). Highlighting and indentation are enabled per buffer below.
local parsers = {
    "bash",
    "c",
    "cpp",
    "cmake",
    "gitcommit",
    "html",
    "javascript",
    "json",
    "lua",
    "markdown",
    "markdown_inline",
    "python",
    "rust",
    "toml",
    "vim",
    "vimdoc",
    "yaml",
}

-- Filetypes for which legacy regex highlighting is kept on top of treesitter.
local additional_regex_highlighting = { markdown = true }

return {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false,
    build = ":TSUpdate",
    config = function()
        -- Asynchronous, no-op for parsers already installed. Building parsers needs the
        -- tree-sitter CLI: without it, every startup would fail with one error per parser.
        if vim.fn.executable("tree-sitter") == 1 then
            require("nvim-treesitter").install(parsers)
        else
            vim.notify("tree-sitter CLI not found: parsers are not installed (see packages.json)", vim.log.levels.WARN)
        end

        vim.api.nvim_create_autocmd("FileType", {
            desc = "Enable treesitter highlighting and indentation",
            group = vim.api.nvim_create_augroup("arkdot/treesitter", { clear = true }),
            callback = function(args)
                -- Fails silently when no parser is installed for the filetype.
                if not pcall(vim.treesitter.start, args.buf) then
                    return
                end
                vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                if additional_regex_highlighting[args.match] then
                    vim.bo[args.buf].syntax = "on"
                end
            end,
        })
    end,
}
