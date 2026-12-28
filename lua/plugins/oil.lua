local util = require("config.util")

-- `gd` in an oil buffer toggles the details, remembered across restarts
local COLUMNS = { "icon" }
local DETAILS = { "permissions", "size", "mtime", "icon" }
local details = util.read_state("oil_details") == "1"

local function toggle_details()
    local columns = details and COLUMNS or DETAILS
    require("oil").set_columns(columns)
    -- oil refuses (with a warning) while an oil buffer has unsaved changes
    if require("oil.config").columns ~= columns then
        return
    end
    details = not details
    util.write_state("oil_details", details and "1" or "0")
end

return {
    "stevearc/oil.nvim",
    lazy = false,
    enabled = true,
    -- dependencies = {
    --     "nvim-tree/nvim-web-devicons",
    --     optional = true,
    -- },
    opts = {
        columns = details and DETAILS or COLUMNS,
        win_options = {
            wrap = false,
            signcolumn = "no",
            cursorcolumn = false,
            foldcolumn = "0",
            spell = false,
            list = false,
            conceallevel = 3,
            concealcursor = "nvic",
        },
        skip_confirm_for_simple_edits = true,
        prompt_save_on_select_new_entry = false,
        delete_to_trash = true,
        float = {
            max_height = 45,
            max_width = 90,
        },
        keymaps = {
            ["q"] = "actions.close",
            ["gd"] = {
                callback = toggle_details,
                desc = "Toggle details (permissions, size, time)",
                mode = "n",
            },
        },
        view_options = {
            show_hidden = false,
        },
    },
  -- stylua: ignore
  keys = {
    { "-", "<cmd>Oil<cr>", desc = "toggle oil lua" },
    { "<leader>i-", function() require("oil").toggle_float() end, desc = "Toggle Oil" },
  },
}
