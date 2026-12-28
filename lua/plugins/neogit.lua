local prefix = "<leader>gn"

-- Neogit submits a commit or rebase with <C-c><C-c> and aborts it with
-- <C-c><C-k>. Both are easy to miss: in insert mode the second key has to come
-- within 'timeoutlen', and in normal mode which-key waits for it with
-- getcharstr(), which a second <C-c> interrupts. So map <C-c> itself and wait
-- for the second key here, without a time limit.
local function fix_chords(buf)
    for _, mode in ipairs({ "n", "i" }) do
        local function action(lhs)
            return vim.fn.maparg(lhs, mode, false, true).callback
        end
        local submit, abort = action("<C-c><C-c>"), action("<C-c><C-k>")
        if submit and abort then -- not set outside of Neogit
            vim.keymap.set(mode, "<C-c>", function()
                local ok, key = pcall(vim.fn.getcharstr)
                if not ok or key == vim.keycode("<C-c>") then
                    submit()
                elseif key == vim.keycode("<C-k>") then
                    abort()
                else -- act like a plain <C-c>, then the key
                    vim.cmd.stopinsert()
                    vim.api.nvim_feedkeys(key, "m", false)
                end
            end, {
                buffer = buf,
                nowait = true,
                desc = "Submit (<C-c>) or abort (<C-k>)",
            })
        end
    end
end

return {
    {
        "NeogitOrg/neogit",
        cmd = "Neogit",
        opts = {},
        init = function()
            vim.api.nvim_create_autocmd("FileType", {
                group = vim.api.nvim_create_augroup(
                    "neogit_chords",
                    { clear = true }
                ),
                pattern = { "gitcommit", "gitrebase" },
                callback = function(args)
                    fix_chords(args.buf)
                end,
            })
        end,
        keys = {
            { prefix .. "n", "<cmd>Neogit<cr>", desc = "Neogit (Root Dir)" },
            { prefix .. "c", "<cmd>Neogit commit<cr>", desc = "Commit" },
            { prefix .. "p", "<cmd>Neogit pull<cr>", desc = "Pull" },
            { prefix .. "P", "<cmd>Neogit push<cr>", desc = "Push" },
            { prefix .. "f", "<cmd>Neogit fetch<cr>", desc = "Fetch" },
        },
    },
    {
        "folke/which-key.nvim",
        opts = {
            spec = {
                { prefix, group = "neogit", icon = " " },
            },
        },
    },
}
