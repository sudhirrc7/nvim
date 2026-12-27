-- Classic: the tests in a column on the right, the editor as two large floats
-- and the results in a bottom split. Progress goes through notifications.
local config = require("cp.config")
local report = require("cp.report")

local M = { panel = {}, editor = {} }

local INFO, ERROR = vim.log.levels.INFO, vim.log.levels.ERROR

-- ============================================================
-- Panel: full-height column on the right
-- ============================================================

function M.panel.open(view, bufs)
    local top = vim.api.nvim_open_win(bufs[1], false, {
        split = "right",
        win = -1,
        width = math.floor(vim.o.columns * 0.4),
    })
    local bottom = vim.api.nvim_open_win(bufs[2], false, {
        split = "below",
        win = top,
    })

    for _, win in ipairs({ top, bottom }) do
        vim.wo[win].winfixwidth = true
        vim.wo[win].wrap = false
    end

    view.wins = { top, bottom }
end

-- splits follow the editor's size by themselves
function M.panel.resize() end

function M.panel.draw(view, info)
    vim.wo[view.wins[1]].winbar = string.format(
        "%%#Title# Test %d/%d %%*· Input  %%#Comment#%s",
        info.test,
        info.count,
        vim.fn.fnamemodify(info.input, ":t")
    )
    vim.wo[view.wins[2]].winbar = string.format(
        "%%#Title# Expected output %%#Comment#%s%%=]t [t · <C-n> new · <C-s> save ",
        vim.fn.fnamemodify(info.output, ":t")
    )
end

-- ============================================================
-- Editor: two large floats side by side
-- ============================================================

local function geometry()
    local total = math.min(
        vim.o.columns - 4,
        math.max(60, math.floor(vim.o.columns * 0.94))
    )
    local height = math.max(8, math.floor(vim.o.lines * 0.82))
    local left_width = math.floor(total / 2) - 2
    local row = math.floor((vim.o.lines - height) / 2) - 1
    local col = math.floor((vim.o.columns - total) / 2)

    local function place(left, width)
        return {
            relative = "editor",
            row = row,
            col = left,
            width = width,
            height = height,
        }
    end

    return {
        place(col, left_width),
        place(col + left_width + 2, total - left_width - 4),
    }
end

function M.editor.open(view, bufs)
    view.wins = {}

    for i, place in ipairs(geometry()) do
        local win = vim.api.nvim_open_win(
            bufs[i],
            false,
            vim.tbl_extend("error", place, {
                border = "single",
                title = " ",
                style = "minimal",
            })
        )

        vim.wo[win].number = true
        vim.wo[win].wrap = false

        view.wins[i] = win
    end
end

function M.editor.resize(view)
    for i, place in ipairs(geometry()) do
        vim.api.nvim_win_set_config(view.wins[i], place)
    end
end

function M.editor.draw(view, info)
    vim.api.nvim_win_set_config(view.wins[1], {
        title = string.format(" Test %d/%d · Input ", info.test, info.count),
        title_pos = "center",
        footer = " <Tab> switch · ]t [t · <C-n> new · <C-s> save · R paste · <C-x> delete · q close ",
        footer_pos = "center",
    })
    vim.api.nvim_win_set_config(view.wins[2], {
        title = " Expected output ",
        title_pos = "center",
        footer = " " .. vim.fn.fnamemodify(info.output, ":t") .. " ",
        footer_pos = "center",
    })
end

-- ============================================================
-- Runs
-- ============================================================

function M.start(ctx)
    if ctx.lang.build then
        vim.notify("Compiling " .. ctx.name .. "...", INFO)
    end
end

function M.compiled(_, tests, res, warnings)
    local msg = string.format("Compiled in %.1f s", res.time / 1000)

    if warnings > 0 then
        msg = msg .. string.format(" (%d warnings)", warnings)
    end

    vim.notify(msg .. " · running " .. #tests .. " tests", INFO)
end

function M.progress() end

local function generated(results)
    local last = results[#results]

    if last.status ~= "AC" then
        local b = report.builder()
        report.failure(b, last)
        report.show(b)

        vim.notify(
            last.test.name .. ": " .. config.STATUS[last.status][2],
            ERROR
        )
        return
    end

    vim.notify(
        string.format(
            "Generated %d outputs · max %s",
            #results,
            report.ms(report.stats(results).max)
        ),
        INFO
    )
end

function M.finish(ctx, results, kind)
    if kind == "generate" then
        generated(results)
        return
    end

    local stats = report.stats(results)
    local b = report.builder()

    if kind == "summary" then
        report.summary(b, ctx, results, "CP Summary")
        report.show(b)

        vim.notify(
            string.format(
                "%d/%d passed · max %s",
                stats.passed,
                #results,
                report.ms(stats.max)
            ),
            stats.failed == 0 and INFO or ERROR
        )
        return
    end

    if stats.failed == 0 then
        vim.notify(
            string.format(
                "✓ All %d tests passed · max %s",
                #results,
                report.ms(stats.max)
            ),
            INFO
        )
        return
    end

    report.summary(b, ctx, results, "CP Results")

    for _, r in ipairs(results) do
        if r.status ~= "AC" then
            report.failure(b, r)
        end
    end

    report.show(b)
    vim.notify(string.format("%d/%d passed", stats.passed, #results), ERROR)
end

function M.compile_error(ctx, res)
    local b = report.builder()

    b.add({
        { " COMPILATION FAILED ", "DiagnosticError" },
        { " " .. ctx.name, "Comment" },
    })
    b.add()
    report.compiler_output(b, ctx, res)

    report.show(b)
    vim.notify("Compilation failed", ERROR)
end

-- bottom split
function M.terminal()
    vim.cmd("botright new")
    vim.cmd("resize 15")

    return vim.api.nvim_get_current_win()
end

return M
