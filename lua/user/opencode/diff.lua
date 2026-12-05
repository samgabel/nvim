-- customizes the diff opencode.nvim opens for edit requests
local M = {}

local diff_wins = {} -- proposed-change window of each open diff -> { request = id }

-- `dp`/`do` reject the request but leave the diff open to pick hunks from
local function keep_open_on(key, entry)
    local map = vim.fn.maparg(key, "n", false, true)
    if not map.callback then return end
    vim.keymap.set("n", key, function()
        entry.request = nil
        return map.callback()
    end, { buffer = true, expr = true, desc = map.desc })
end

---@param provider table may define `diff_open` and `diff_close`
function M.setup(provider)
    local edits = require("opencode.events.permissions.edits")
    local diff = edits.diff
    local pending_open = {}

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

    -- the plugin only closes the newest diff, so close whichever was answered
    local function close_answered(request)
        for win, entry in pairs(diff_wins) do
            if entry.request == request and vim.api.nvim_win_is_valid(win) then
                local tab = vim.api.nvim_win_get_tabpage(win)
                pcall(vim.cmd, "tabclose " .. vim.api.nvim_tabpage_get_number(tab))
            end
        end
        if next(diff_wins) and vim.wo.diff then vim.cmd("wincmd =") end
    end

    local function open_diff(event)
        local tab = vim.api.nvim_get_current_tabpage()
        local promise = diff(event)
        -- only a request that produced a preview leaves us in a new diff tab
        if vim.api.nvim_get_current_tabpage() == tab then return promise end

        local first = not next(diff_wins)
        local entry = { request = event.data.id }
        diff_wins[vim.api.nvim_get_current_win()] = entry
        keep_open_on("dp", entry)
        keep_open_on("do", entry)
        if first and provider.diff_open then provider.diff_open() end
        vim.cmd("wincmd =")

        return promise
    end

    edits.diff = function(event)
        -- a reply closes the diff from inside an autocmd, where WinClosed doesn't fire
        if event.type ~= "permission.asked" then
            local promise = diff(event)
            if event.type == "permission.replied" then
                pending_open[event.data.requestID] = nil
                close_answered(event.data.requestID)
            end
            prune()
            return promise
        end
        -- the plugin calls this from an autocmd, where loading a file doesn't fire
        -- BufRead/FileType (no highlighting or title), so open the diff just after
        local request = event.data.id
        pending_open[request] = true
        return require("opencode.promise").new(function(resolve, reject)
            vim.schedule(function()
                -- another client may have answered before the diff could open
                if not pending_open[request] then return resolve(nil) end
                pending_open[request] = nil
                -- the diff is built from the buffer, which may not have reloaded an
                -- edit that landed just before this request
                vim.cmd("checktime")
                local ok, promise = pcall(open_diff, event)
                if not ok then return reject(promise) end
                promise:next(resolve):catch(reject)
            end)
        end)
    end

    -- every connected nvim receives the events of every opencode session, so drop
    -- permission requests belonging to other directories
    local events = require("opencode.events")
    local emit = events.emit
    events.emit = function(event, server)
        local dir = event.location and event.location.directory
        if dir and vim.startswith(event.type, "permission.")
            and vim.fs.normalize(vim.uv.fs_realpath(dir) or dir)
                ~= vim.fs.normalize(vim.uv.fs_realpath(vim.fn.getcwd()) or vim.fn.getcwd())
        then
            return
        end
        return emit(event, server)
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
