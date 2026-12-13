return {



-- ========================================================================================
-- MARKDOWN
-- ========================================================================================
    {
        -- {
        --     -- Markdown file graphics
        --     "MeanderingProgrammer/render-markdown.nvim",
        --     event = "VeryLazy",
        --     dependencies = { 'nvim-treesitter/nvim-treesitter', 'nvim-tree/nvim-web-devicons' },
        --     config = function()
        --         require("render-markdown").setup({
        --             completions = {
        --                 lsp = {
        --                     enabled = true
        --                 },
        --             }
        --         })
        --     end
        -- },
        {
            -- Markdown table formatting (:TableTidyAll)
            "timantipov/md-table-tidy.nvim",
            ft = "markdown",
            config = function()
                require("md-table-tidy").setup()
            end
        },
        {
            -- Markdown viewer
            "iamcco/markdown-preview.nvim",
            cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
            ft = { "markdown" },
            build = ":call mkdp#util#install()"
        },
        {
            -- Obsidian nvim plugin + lsp
            "obsidian-nvim/obsidian.nvim",
            ft = "markdown",
            config = function()
                require("obsidian").setup({
                    legacy_commands = false,
                    workspaces = {
                        {
                            name = "vault",
                            path = "~/Documents/docs/"
                        }
                    }
                })
            end
        }
    },



-- ========================================================================================
-- CHEZMOI
-- ========================================================================================
    {
        {
            -- Syntax and highlighting
            "alker0/chezmoi.vim",
            init = function()
                vim.g["chezmoi#use_tmp_buffer"] = 1
                vim.g["chezmoi#source_dir_path"] = vim.env.HOME .. "/.local/share/chezmoi"
            end,
        },
        {
            -- Picker list and editing/apply
            "xvzc/chezmoi.nvim",
            cmd = { "ChezmoiEdit", "ChezmoiList" },
            dependencies = { 'nvim-lua/plenary.nvim' },
            config = function ()
                require("chezmoi").setup({})
            end
        }
    },



-- ========================================================================================
-- YAML
-- ========================================================================================
    {
        {
            -- Schemastore catalog for yamlls
            "b0o/schemastore.nvim",
            ft = "yaml",
        },
        {
            -- Syntax for helm templates
            "towolf/vim-helm",
            ft = "helm"
        }
    }



}
