-- Keeps typing fast in large files that stay below Snacks' bigfile size
-- (1.5 MB), so treesitter and LSP are still on. Loaded from autocmds.lua.
local LINES = 5000 -- a buffer with more lines than this is "large"
local LONG_LINE = 50000 -- bytes, a single longer line makes a file a "bigfile"

-- Snacks only looks at the average line length, which misses files with a few
-- huge lines (inlined data, base64) between normal ones
vim.filetype.add({
    pattern = {
        [".+"] = function(path, buf)
            if
                not buf
                or vim.bo[buf].filetype == "bigfile"
                or path ~= vim.fs.normalize(vim.api.nvim_buf_get_name(buf))
                or vim.fn.getfsize(path) < LONG_LINE
            then
                return
            end
            for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
                if #line > LONG_LINE then
                    return "bigfile"
                end
            end
        end,
    },
})

-- Treesitter's indentexpr queries the whole file again for every new line
-- (50 ms and up), so go back to the indent script that ships with Neovim
local function use_builtin_indent(buf)
    vim.api.nvim_buf_call(buf, function()
        vim.bo.indentexpr = ""
        vim.b.did_indent = nil
        vim.cmd.runtime({
            "indent/" .. vim.bo.filetype .. ".vim",
            bang = true,
        })
    end)
end

vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("large_file", { clear = true }),
    callback = function(args)
        local buf = args.buf
        if
            args.match == "bigfile"
            or vim.bo[buf].buftype ~= ""
            or vim.api.nvim_buf_line_count(buf) <= LINES
        then
            return
        end
        -- prettier + markdownlint block every save for about a second;
        -- <leader>cf still formats
        if args.match == "markdown" then
            vim.b[buf].autoformat = false
        end
        -- after LazyVim's own FileType autocmd has set the treesitter one
        vim.schedule(function()
            if vim.api.nvim_buf_is_valid(buf) then
                use_builtin_indent(buf)
            end
        end)
    end,
})
