return {
    {
        "laytan/cloak.nvim",
        lazy = false,
        opts = {
            patterns = {
                {
                    file_pattern = "**/*.vars*",
                    cloak_pattern = "=.+",
                },
                {
                    file_pattern = "**/*.env*",
                    cloak_pattern = "=.+",
                },
                {
                    file_pattern = "**/*.opencode.json",
                    cloak_pattern = '("apiKey":) .+',
                    replace = "%1 ",
                },
                {
                    file_pattern = "**/config.toml",
                    cloak_pattern = "(token =) .+",
                    replace = "%1 ",
                },
            },
        },
        config = function(_, opts)
            local cloak = require("cloak")
            cloak.setup(opts)
            -- cloak scans the whole buffer again on every key. In long files,
            -- wait for a short pause while typing instead
            local scan, timer = cloak.cloak, assert(vim.uv.new_timer())
            cloak.cloak = function(pattern)
                timer:stop()
                local buf = vim.api.nvim_get_current_buf()
                if
                    vim.fn.mode() ~= "i"
                    or vim.api.nvim_buf_line_count(buf) < 2000
                then
                    return scan(pattern)
                end
                local function rescan()
                    if
                        vim.api.nvim_buf_is_valid(buf) and cloak.opts.enabled
                    then
                        vim.api.nvim_buf_call(buf, function()
                            scan(pattern)
                        end)
                    end
                end
                timer:start(150, 0, vim.schedule_wrap(rescan))
            end
        end,
    },
}
