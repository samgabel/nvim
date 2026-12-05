local M = {}

local block_id = nil
local block_session = nil -- session the block was opened on
local rex_ratio = "41" -- percent of the split given to opencode
-- a new block starts at 80x24 and only gets its real size once the split has
-- animated in, so hold opencode back until then (gives up after ~1s)
local wait_for_size = [[
i=0
while [ "$(stty size)" = "24 80" ] && [ $i -lt 50 ]; do
    sleep 0.02
    i=$((i + 1))
done
exec "$@"
]]
local opencode_cmd = { "/bin/sh", "-c", wait_for_size, "sh", "mise", "exec", "--", "opencode" }

local function rex(args)
    return vim.system(vim.list_extend({ "rex" }, args), { text = true }):wait()
end

local function get_block_id()
    if block_id and rex({ "block", "inspect", block_id }).code ~= 0 then
        block_id = nil
    end
    return block_id
end

-- newest session for the cwd, matching how opencode.nvim picks where prompts go
local function latest_session_id()
    local path = "/api/session?order=desc&parentID=null&directory=" .. vim.uri_encode(vim.fn.getcwd())
    local res = vim.system({ "opencode", "api", "get", path }, { text = true, timeout = 5000 }):wait()
    local ok, body = pcall(vim.json.decode, res.stdout or "")
    if res.code ~= 0 or not ok then return end
    for _, session in ipairs(body.data or {}) do
        if not (session.time and session.time.archived) then
            return session.id
        end
    end
end

function M.start(session_id)
    if get_block_id() then return end
    session_id = session_id or latest_session_id()
    local args = {
        "split",
        "--block", vim.env.REX_BLOCK, -- split beside nvim, not whatever is focused
        "--split", "right",
        "--ratio", rex_ratio,
        "--focus=false",
        "--cwd", vim.fn.getcwd(),
        "--env", "PATH", -- rex skips interactive shell config, so reuse nvim's PATH
        "--json",
        "--",
    }
    vim.list_extend(args, opencode_cmd)
    if session_id then
        vim.list_extend(args, { "--session", session_id })
    end
    local res = rex(args)
    if res.code ~= 0 then
        vim.notify("rex split failed: " .. vim.trim(res.stderr), vim.log.levels.ERROR)
        return
    end
    block_id = vim.json.decode(res.stdout).block_ids[1]
    block_session = session_id
end

function M.stop()
    if block_id then
        rex({ "block", "close", block_id })
        block_id = nil
    end
end

function M.toggle()
    if get_block_id() then
        M.stop()
    else
        M.start()
        -- connect so nvim hears opencode events (edit diffs, buffer reloads)
        require("opencode.server.discovery").get():catch(function(err)
            vim.notify(err or "opencode: could not connect", vim.log.levels.WARN)
        end)
    end
end

-- open (or re-point) the block so the session receiving a request is on screen
function M.show(session_id)
    if get_block_id() and block_session ~= session_id then
        M.stop()
    end
    M.start(session_id)
end

local diff_active = false     -- a diff is waiting for an answer
local zoomed_for_diff = false -- the zoom is ours to undo

local function is_nvim_zoomed()
    local res = rex({ "window", "inspect", "--json" })
    local ok, window = pcall(vim.json.decode, res.stdout or "")
    if res.code ~= 0 or not ok then return false end
    return window.zoomed_block_id == vim.env.REX_BLOCK
        or window.tiled_zoomed_block_id == vim.env.REX_BLOCK
end

local function zoom_nvim()
    if is_nvim_zoomed() then return end -- if zoomed by hand, leave it that way
    zoomed_for_diff = rex({ "block", "zoom", "--block", vim.env.REX_BLOCK, "--on" }).code == 0
end

-- give a diff the whole window
function M.diff_open()
    diff_active = true
    rex({ "block", "focus", vim.env.REX_BLOCK })
    zoom_nvim()
end

function M.diff_close()
    diff_active = false
    -- unzooming also takes focus, so skip it if the zoom is already gone
    if zoomed_for_diff and is_nvim_zoomed() then
        rex({ "block", "zoom", "--block", vim.env.REX_BLOCK, "--off" })
    end
    zoomed_for_diff = false
end

-- rex drops the zoom when focus moves away (e.g. after switching sessions)
vim.api.nvim_create_autocmd("FocusGained", {
    callback = function()
        if diff_active then zoom_nvim() end
    end,
})

-- the background service is almost always running, so `server.start` rarely
-- fires. Every prompt and command resolves a session first, so hook that.
function M.setup()
    local Server = require("opencode.server")
    local resolve_session = Server.resolve_session
    Server.resolve_session = function(server)
        return resolve_session(server)
            :next(function(session)
                M.show(session.id)
                return session
            end)
            :catch(function(err)
                M.start() -- no session yet: open opencode so one can be started
                return require("opencode.promise").reject(err)
            end)
    end
end

-- clean up rex block on nvim exit
vim.api.nvim_create_autocmd("VimLeavePre", {
    callback = function() pcall(M.stop) end,
})

return M
