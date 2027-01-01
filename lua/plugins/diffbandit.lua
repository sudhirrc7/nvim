-- Closes the DiffBandit view (diff, merge, folder or panel) in the current tab,
-- or opens the changed files with the diff of the first one. `:DiffBandit
-- commit` would open the list alone, with no file selected.
local function toggle()
    local diffbandit = require("diffbandit")
    if diffbandit.is_running({ panel = true }) then
        diffbandit.close()
        return
    end
    local view, err = diffbandit.git_panel({})
    if not view and err then
        vim.notify(err, vim.log.levels.WARN, { title = "DiffBandit" })
    end
end

return {
    "CoreyKaylor/diffbandit.nvim",
    build = ":DiffBandit native install", -- optional Rust core, else pure Lua
    cmd = { "DiffBandit", "DiffBanditLaunch" },
    keys = {
        { "<leader>gz", toggle, desc = "DiffBandit (Toggle)" },
    },
    -- DiffBandit maps <Space> with `nowait` by default. It is the leader here,
    -- so that would block every <leader> key, including the toggle above.
    opts = {
        -- its own stage and apply keys still run the deprecated commands
        deprecation_warnings = false,
        actions = { keys = { toggle_stage = "-" } },
        git = {
            panel = { keys = { toggle_stage = "-", toggle_amend = "<C-a>" } },
        },
        folder = { keys = { toggle_expand = "za" } },
    },
}
