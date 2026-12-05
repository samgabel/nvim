-- customizes the diff opencode.nvim opens for edit requests
local M = {}

local diff_wins = {} -- proposed-change window of each open diff

---@param provider table may define `diff_open` and `diff_close`
function M.setup(provider)
    local edits = require("opencode.events.permissions.edits")
    local diff = edits.diff

    -- forget closed diff windows, and tell the provider once none are left
    local function prune()
        local closed = false
        for win in pairs(diff_wins) do
            if not vim.api.nvim_win_is_valid(win) then
                diff_wins[win] = nil
                closed = true
            end
        end
        if closed and not next(diff_wins) and provider.diff_close then
            provider.diff_close()
        end
    end

    edits.diff = function(event)
        local tab = vim.api.nvim_get_current_tabpage()
        local promise = diff(event)
        -- a reply closes the diff from inside an autocmd, where WinClosed doesn't fire
        if event.type ~= "permission.asked" then
            prune()
            return promise
        end
        -- only a request that produced a preview leaves us in a new diff tab
        if vim.api.nvim_get_current_tabpage() == tab then return promise end

        vim.cmd("wincmd J") -- stack the splits: original on top, proposed below
        local first = not next(diff_wins)
        diff_wins[vim.api.nvim_get_current_win()] = true
        if first and provider.diff_open then provider.diff_open() end
        vim.cmd("wincmd =")

        return promise
    end

    -- opencode doesn't always send the file events the plugin reloads on, so also
    -- check for changed files once any tool (edit, shell, ...) has finished
    vim.api.nvim_create_autocmd("User", {
        pattern = "OpencodeEvent:session.tool.success",
        callback = function()
            vim.schedule(function() vim.cmd("checktime") end)
        end,
    })

    -- closed by hand (`q`, `:tabclose`, `:q`); the window is still valid during the event
    vim.api.nvim_create_autocmd("WinClosed", {
        callback = function() vim.schedule(prune) end,
    })

    -- zooming resizes nvim after the fact, so equalize again once it has
    vim.api.nvim_create_autocmd("VimResized", {
        callback = function()
            if next(diff_wins) and vim.wo.diff then vim.cmd("wincmd =") end
        end,
    })
end

return M
