-- keeps nvim connected to opencode, so edit diffs keep arriving
-- opencode.nvim drops the connection when the event stream stalls or errors (the
-- mac sleeping, the opencode service restarting) and never connects again on its
-- own, so every later edit request goes unheard
local M = {}

local RETRY_MS = 15000

function M.setup()
    local Server = require("opencode.server")
    local discovery = require("opencode.server.discovery")
    local was_connected = false -- only nvims that have used opencode reconnect
    local connecting = false
    local timer = vim.uv.new_timer()

    -- connect to the registered service directly, not `discovery.get()`, which
    -- would open a new opencode pane if none is running
    local function reconnect()
        if Server.connected or connecting or not was_connected then return end
        connecting = true
        local registrations = discovery.registrations()
        local function try(i)
            local registration = registrations[i]
            if not registration then
                connecting = false
                return
            end
            Server.new(registration.url, { password = registration.password })
                :next(function(server) return server:connect() end)
                :next(function() connecting = false end)
                :catch(function() try(i + 1) end)
        end
        try(1)
    end

    vim.api.nvim_create_autocmd("User", {
        pattern = "OpencodeEvent:server.connected",
        callback = function()
            was_connected = true
            if not timer:is_active() then
                timer:start(RETRY_MS, RETRY_MS, vim.schedule_wrap(reconnect))
            end
        end,
    })

    -- reconnect right away when the connection drops, rather than at the next retry
    local disconnect = Server.disconnect
    Server.disconnect = function(self)
        local dropped = Server.connected == self
        disconnect(self)
        if dropped then vim.defer_fn(reconnect, 1000) end
    end

    -- coming back to nvim (e.g. after the mac wakes) is a good moment to check
    vim.api.nvim_create_autocmd("FocusGained", {
        callback = function() reconnect() end,
    })
end

return M
