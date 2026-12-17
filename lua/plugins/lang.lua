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
            cmd = "Obsidian",
            config = function()
                require("obsidian").setup({
                    legacy_commands = false,
                    workspaces = {
                        {
                            name = "vault",
                            path = "~/Documents/docs/"
                        }
                    },
                    -- cache note metadata so `quick_switch` can match aliases, not just filenames
                    -- if cache goes "stale" run `:Obsidian rebuild_cache`
                    cache = {
                        enabled = true,
                    },
                    notes_subdir = "00-Inbox",
                    new_notes_location = "notes_subdir",
                    daily_notes = {
                        folder = "10-Journal",
                        date_format = "YYYY-MM-DD",
                        default_tags = {},
                        workdays_only = false,
                        template = "daily.md",
                    },
                    templates = {
                        folder = "90-System/Templates",
                        substitutions = {
                            -- {{daily:FORMAT}} formats the daily note's own date (from its YYYY-MM-DD id),
                            -- unlike {{date}} which always uses today. Keeps :Obsidian yesterday/tomorrow correct.
                            daily = function(ctx, suffix)
                                local id = ctx.partial_note and ctx.partial_note.id or ""
                                local y, m, d = tostring(id):match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
                                local time = y and os.time({ year = y, month = m, day = d, hour = 12 }) or os.time()
                                return require("obsidian.date").format(time, suffix or "YYYY-MM-DD", 1)
                            end,
                        },
                    },
                    -- journal notes keep their own frontmatter (no injected id/aliases/tags)
                    frontmatter = {
                        enabled = function(fname)
                            -- fname is vault-relative, e.g. "10-Journal/2026-12-12.md"
                            return not (fname and fname:find("^/?10%-Journal/"))
                        end,
                    },
                    attachments = {
                        folder = "/90-System/Attachments",
                    },
                    checkbox = {
                        order = { " ", "x" },
                    },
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
