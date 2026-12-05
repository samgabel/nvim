return {



-- ========================================================================================
-- OPENCODE -> AI CODING AGENT
-- plugin for nvim interface with Opencode
-- ========================================================================================
    {
        "NickvanDyke/opencode.nvim",
        event = "VeryLazy",
        config = function()
            local provider = require("user.opencode.rex-provider")
            -- `server.stop`/`server.toggle`/`server.port` were removed upstream;
            -- OpenCode v2 is discovered through its background service. Toggle is
            -- handled in user-land via the provider (see keymaps `<leader>ht`).
            require("opencode.config").opts.server.start = function() provider.start() end
            -- rex only: also open the pane whenever a prompt or command is sent
            if provider.setup then provider.setup() end
            -- side-by-side diff for edit requests (rex also zooms nvim while it's open)
            require("user.opencode.diff").setup(provider)
        end
    }



}
