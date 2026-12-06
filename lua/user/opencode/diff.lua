-- customizes the diff opencode.nvim opens for edit requests
local M = {}

local diff_wins = {} -- proposed-change window of each open diff -> { request = id }

-- OpenCode sometimes strips the common indentation from a preview hunk.
-- Only put it back if the original lines agree on the exact missing prefix.
local function restore_hunk(lines, first, last, source, row)
    local prefix
    local start = row
    for i = first, last do
        local kind, body = lines[i]:sub(1, 1), lines[i]:sub(2)
        if kind == " " or kind == "-" then
            local original = source[row]
            if not original then return end
            if body ~= "" then
                local indent = original:sub(1, #original - #body)
                if not indent:match("^[ \t]+$") or indent .. body ~= original then return end
                if prefix and prefix ~= indent then return end
                prefix = indent
            elseif not original:match("^[ \t]*$") then
                return
            end
            row = row + 1
        end
    end
    if not prefix then return end

    row = start
    for i = first, last do
        local kind = lines[i]:sub(1, 1)
        if kind == " " or kind == "-" then
            lines[i] = kind .. source[row]
            row = row + 1
        elseif kind == "+" and #lines[i] > 1 then
            lines[i] = "+" .. prefix .. lines[i]:sub(2)
        end
    end
    return true
end

local function preview_event(event, preview)
    if not preview or not preview.filepath then return event end
    local path = vim.fn.fnamemodify(preview.filepath, ":p")
    local buf = vim.fn.bufnr(path)
    local source
    if buf ~= -1 and vim.api.nvim_buf_is_loaded(buf) then
        source = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    elseif vim.fn.filereadable(path) == 1 then
        source = vim.fn.readfile(path)
    else
        return event
    end

    local lines = vim.split(preview.diff, "\n", { plain = true })
    -- Walk backwards so the end of each hunk is known when we reach its header.
    local last, changed = #lines, false
    for i = #lines, 1, -1 do
        local start = lines[i]:match("^@@ %-(%d+)[, ]")
        if start then
            if restore_hunk(lines, i + 1, last, source, tonumber(start)) then changed = true end
            last = i - 1
        end
    end
    if changed then
        event = vim.deepcopy(event)
        event.data.metadata.files[1].patch = table.concat(lines, "\n")
    end
    return event
end

-- buffers opened on a file that didn't exist yet (e.g. the target of a diff for a
-- new file), until they are read or written
local new_bufs = {}

-- `:checktime` without its "file changed" (W11/W12/W13) confirm prompts. A prompt
-- blocks nvim, so it would hold up every diff, unseen while opencode is zoomed.
-- Unmodified buffers reload; a buffer with unsaved changes is kept as is.
local function checktime()
    -- W13 ("created after editing started") can't be answered from FileChangedShell,
    -- so load those files before `:checktime` gets to them
    for buf in pairs(new_bufs) do
        new_bufs[buf] = nil
        if vim.api.nvim_buf_is_loaded(buf) and not vim.bo[buf].modified
            and vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
        then
            pcall(vim.api.nvim_buf_call, buf, function() vim.cmd("silent edit!") end)
        elseif vim.api.nvim_buf_is_valid(buf) then
            new_bufs[buf] = true
        end
    end

    local group = vim.api.nvim_create_augroup("UserOpencodeChecktime", { clear = true })
    vim.api.nvim_create_autocmd("FileChangedShell", {
        group = group,
        callback = function(args)
            local reason = vim.v.fcs_reason
            if reason == "conflict" then
                vim.v.fcs_choice = ""
                vim.notify(
                    "opencode: " .. vim.fn.fnamemodify(args.file, ":~:.")
                        .. " changed on disk, keeping unsaved changes",
                    vim.log.levels.WARN
                )
            elseif reason == "deleted" or reason == "time" then
                vim.v.fcs_choice = ""
            else
                vim.v.fcs_choice = "reload"
            end
        end,
    })
    pcall(vim.cmd, "checktime")
    vim.api.nvim_del_augroup_by_id(group)
end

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
        local promise = diff(preview_event(event, edits.preview(event)))
        -- only a request that produced a preview leaves us in a new diff tab
        if vim.api.nvim_get_current_tabpage() == tab then return promise end

        -- diffpatch has now named and typed the proposed buffer; draw its winbar
        require("user.breadcrumbs").get_winbar()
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
                -- the diff is built from the buffer, which may not have reloaded an
                -- edit that landed just before this request
                checktime()
                -- another client may have answered before the diff could open
                if not pending_open[request] then return resolve(nil) end
                pending_open[request] = nil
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
            vim.schedule(checktime)
        end,
    })

    vim.api.nvim_create_autocmd("BufNewFile", {
        callback = function(args) new_bufs[args.buf] = true end,
    })
    vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "BufWipeout" }, {
        callback = function(args) new_bufs[args.buf] = nil end,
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
