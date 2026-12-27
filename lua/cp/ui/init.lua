-- How the CP runner looks. Every style is a module that provides:
--
--     panel, editor   = { open(view, bufs), draw(view, info), resize(view) }
--         open() creates the input and expected output windows in `view.wins`
--         and optional extra ones in `view.extras`; draw() fills in titles.
--         info = { test, count, input, output, status(n) }
--     start(ctx, tests)               a run begins (compiling, if it has to)
--     compiled(ctx, tests, res, n)    compiled with n warnings
--     progress(ctx, tests, results)   a test finished, more follow
--     finish(ctx, results, kind)      kind = "check" | "summary" | "generate"
--     compile_error(ctx, res)
--     terminal()                      opens the window for <leader>iq
--
-- <leader>iu cycles through them (views.cycle_style), the pick is remembered.
local util = require("config.util")

local M = {}

M.styles = util.styles("cp_ui_style", {
    { name = "Classic", icon = "󰕰", module = "cp.ui.classic" },
    { name = "Arcade", icon = "󰊴", module = "cp.ui.arcade" },
    { name = "Grand Line", icon = "󰻈", module = "cp.ui.grand_line" },
    { name = "Mission Control", icon = "\u{f0463}", module = "cp.ui.mission" },
    { name = "The Daily Compile", icon = "\u{f0395}", module = "cp.ui.daily" },
})

-- the current style's module, loaded on first use
function M.current()
    return require(M.styles.current().module)
end

-- ============================================================
-- Last results, for the styles that show each test's status
-- ============================================================

local last = {} -- dir -> { [n] = { status, time, stamp } }

-- changes whenever one of the test's files does
local function stamp(input, output)
    local parts = {}

    for _, path in ipairs({ input, output }) do
        local stat = vim.uv.fs_stat(path)

        table.insert(
            parts,
            stat and (stat.mtime.sec .. "." .. stat.mtime.nsec) or "-"
        )
    end

    return table.concat(parts, "/")
end

M.combo = 0 -- runs in a row where every test passed

function M.remember(dir, results)
    last[dir] = {}

    local passed = vim.iter(results):all(function(r)
        return r.status == "AC"
    end)
    M.combo = passed and M.combo + 1 or 0

    for n, r in ipairs(results) do
        last[dir][n] = {
            status = r.status,
            time = r.time,
            stamp = stamp(r.test.input, r.test.output),
        }
    end
end

function M.forget(dir)
    last[dir] = nil
end

-- { status, time } of Test n's last run, nil if its files changed since
function M.result(dir, n)
    local r = last[dir] and last[dir][n]
    local input, output = require("cp.files").test_files(dir, n - 1)

    return r and r.stamp == stamp(input, output) and r or nil
end

return M
