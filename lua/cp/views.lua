-- CP test views: the panel next to the code + the floating editor. What they
-- look like is up to the current style (cp/ui/), which creates the windows.
--
-- Inside the panel / editor:
--     <Tab>     switch between input and expected output
--     ]t / [t   next / previous test
--     <C-n>     add a new test
--     <C-s>     save input + expected output
--     R         replace this pane with the clipboard
--     <C-x>     delete this test (later tests are renumbered)
--     q         save and close
local files = require("cp.files")
local report = require("cp.report")
local ui = require("cp.ui")

local M = {}

local INFO, WARN = vim.log.levels.INFO, vim.log.levels.WARN

-- wins = { input, expected output }, extras = a style's other windows
local panel = { kind = "panel", wins = {}, extras = {}, bufs = {}, test = 1 }
local editor = {
    kind = "editor",
    wins = {},
    extras = {},
    bufs = {},
    test = 1,
    float = true,
}
M.panel = panel

-- the panel's { dir, test } while it's closed to make room for results
local suspended = nil

-- Panel first so that after a delete the editor (if open) gets focus
local views = { panel, editor }

local VIEW_KEYS = { "q", "<Tab>", "]t", "[t", "<C-n>", "<C-s>", "R", "<C-x>" }

-- Buffers loaded by a view (wiped again once nothing shows them)
local created = {}

local function view_of(win)
    for _, view in ipairs(views) do
        if
            vim.tbl_contains(view.wins, win)
            or vim.tbl_contains(view.extras, win)
        then
            return view
        end
    end

    return nil
end

local function is_open(view)
    return #view.wins == 2
        and vim.iter({ view.wins, view.extras })
            :flatten()
            :all(vim.api.nvim_win_is_valid)
end

-- Test folder: the view's folder when inside one, else the current file's
function M.dir()
    local view = view_of(vim.api.nvim_get_current_win())

    if view then
        return view.dir
    end

    local file = vim.fn.expand("%:p")

    -- from the results: the solution next to them
    if vim.bo.buftype ~= "" then
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            local buf = vim.api.nvim_win_get_buf(win)

            if vim.bo[buf].buftype == "" and not view_of(win) then
                file = vim.api.nvim_buf_get_name(buf)
                break
            end
        end
    end

    if file == "" then
        vim.notify("Please save the file first", WARN)
        return nil
    end

    return vim.fn.fnamemodify(file, ":h")
end

local function load(path)
    local existed = vim.fn.bufnr(path) ~= -1
    local buf = vim.fn.bufadd(path)

    vim.fn.bufload(buf)

    if not existed then
        vim.bo[buf].buflisted = false
        created[buf] = true
    end

    return buf
end

-- Drop keymaps (and loaded buffers) that no view shows anymore
local function release(bufs)
    for _, buf in ipairs(bufs) do
        local shown = vim.iter(views):any(function(view)
            return vim.tbl_contains(view.bufs, buf)
        end)

        if vim.api.nvim_buf_is_valid(buf) and not shown then
            for _, lhs in ipairs(VIEW_KEYS) do
                pcall(vim.keymap.del, "n", lhs, { buffer = buf })
            end

            pcall(vim.keymap.del, "i", "<C-s>", { buffer = buf })

            if created[buf] and #vim.fn.win_findbuf(buf) == 0 then
                pcall(vim.api.nvim_buf_delete, buf, { force = true })
                created[buf] = nil
            end
        end
    end
end

-- Clamp Test N so there are no gaps, create its files if missing
local function prepare_test(dir, n)
    local count = files.count_tests(dir)

    -- The runners stop at the first missing test, so no gaps
    if n > count + 1 then
        vim.notify(
            "Test " .. n .. " would leave a gap · opening Test " .. count + 1,
            WARN
        )
        n = count + 1
    end

    local input, output = files.test_files(dir, n - 1)

    for _, path in ipairs({ input, output }) do
        if vim.fn.filereadable(path) == 0 then
            vim.fn.writefile({}, path)
        end
    end

    return n, math.max(count, n), input, output
end

local function save(view)
    for _, buf in ipairs(view.bufs) do
        files.save_buf(buf)
    end
end

local function close(view)
    view.busy = true
    save(view)

    local bufs = view.bufs
    view.bufs = {}

    for _, win in ipairs(vim.list_extend(view.wins, view.extras)) do
        if vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_close, win, true)
        end
    end

    view.wins, view.extras = {}, {}
    release(bufs)
    view.busy = false
end

function M.close_all()
    for _, view in ipairs(views) do
        close(view)
    end
end

-- Floats can't be split: leave the editor first
local function leave_editor()
    if view_of(vim.api.nvim_get_current_win()) == editor then
        close(editor)
    end
end

local show

local function delete(view)
    local dir, n = view.dir, view.test
    local count = files.count_tests(dir)

    if vim.fn.confirm("Delete Test " .. n .. "?", "&Yes\n&No", 2) ~= 1 then
        return
    end

    -- Files from Test n onwards get renamed: close every view first
    local reopen = {}

    for _, v in ipairs(views) do
        if is_open(v) then
            table.insert(reopen, v)
        end

        close(v)
    end

    for i = n - 1, count - 1 do
        for _, path in ipairs({ files.test_files(dir, i) }) do
            local buf = vim.fn.bufnr(path)

            if buf ~= -1 then
                files.save_buf(buf)
                pcall(vim.api.nvim_buf_delete, buf, { force = true })
                created[buf] = nil
            end
        end
    end

    for _, path in ipairs({ files.test_files(dir, n - 1) }) do
        vim.fn.delete(path)
    end

    -- Shift later tests down so numbering stays consecutive
    for i = n, count - 1 do
        local from_in, from_out = files.test_files(dir, i)
        local to_in, to_out = files.test_files(dir, i - 1)

        vim.fn.rename(from_in, to_in)

        if vim.fn.filereadable(from_out) == 1 then
            vim.fn.rename(from_out, to_out)
        end
    end

    ui.forget(dir)
    vim.notify("Deleted Test " .. n, INFO)

    if count > 1 then
        for _, v in ipairs(reopen) do
            show(v, math.min(n, count - 1), 1, dir)
        end
    end
end

-- Buffer-local keys; they act on whichever view the cursor is in
local function keymaps(buf)
    local function set(lhs, fn, desc, modes)
        vim.keymap.set(modes or "n", lhs, function()
            local win = vim.api.nvim_get_current_win()
            local view = view_of(win)

            if view then
                fn(view, win == view.wins[2] and 2 or 1)
            end
        end, { buffer = buf, nowait = true, desc = desc })
    end

    set("q", close, "Save and close")

    set("<Tab>", function(view, pane)
        local extra =
            vim.tbl_contains(view.extras, vim.api.nvim_get_current_win())

        vim.api.nvim_set_current_win(view.wins[(extra or pane == 2) and 1 or 2])
    end, "Switch input / expected output")

    -- ]t / [t wrap around: last -> first, first -> last
    local function cycle(view, pane, step)
        local count = files.count_tests(view.dir)

        if count <= 1 then
            vim.notify("Only one test · <C-n> adds a new one")
            return
        end

        show(view, (view.test - 1 + step) % count + 1, pane)
    end

    set("]t", function(view, pane)
        cycle(view, pane, 1)
    end, "Next test (wraps)")

    set("[t", function(view, pane)
        cycle(view, pane, -1)
    end, "Previous test (wraps)")

    set("<C-n>", function(view)
        show(view, files.count_tests(view.dir) + 1, 1)
    end, "New test")

    set("<C-s>", function(view)
        save(view)
        vim.notify("Saved Test " .. view.test, INFO)
    end, "Save input + expected output", { "n", "i" })

    set("R", function(view)
        if vim.tbl_contains(view.extras, vim.api.nvim_get_current_win()) then
            return
        end

        local lines = files.split_lines(vim.fn.getreg("+"))

        vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    end, "Replace with clipboard")

    set("<C-x>", delete, "Delete test")
end

-- ============================================================
-- Show Test N in a view (reusing its windows when open)
-- ============================================================

-- Match the windows to the editor's size and the tests, redraw the titles
local function resize(view)
    view.layout.resize(view)
    view.layout.draw(view, view.info)
end

show = function(view, n, pane, dir)
    dir = dir or view.dir

    local inside = view_of(vim.api.nvim_get_current_win()) == view
    local count, input, output
    n, count, input, output = prepare_test(dir, n)

    view.busy = true
    save(view)

    local old = view.bufs
    local bufs = { load(input), load(output) }

    if not is_open(view) then
        for _, win in ipairs(vim.list_extend(view.wins, view.extras)) do
            pcall(vim.api.nvim_win_close, win, true)
        end

        suspended = view ~= panel and suspended or nil
        view.layout = ui.current()[view.kind]
        view.layout.open(view, bufs)
    end

    view.dir = dir
    view.test = n
    view.bufs = bufs
    view.info = {
        test = n,
        count = count,
        input = input,
        output = output,
        status = function(i)
            return ui.result(dir, i)
        end,
    }

    for i, win in ipairs(view.wins) do
        vim.api.nvim_win_set_buf(win, bufs[i])
        keymaps(bufs[i])
    end

    for _, win in ipairs(view.extras) do
        keymaps(vim.api.nvim_win_get_buf(win))
    end

    resize(view)
    release(old)

    -- Floats take focus; the panel only keeps it if you were in it
    if inside or view.float then
        vim.api.nvim_set_current_win(view.wins[pane or 1])
    end

    view.busy = false
end

M.show = show

-- Close a view when one of its windows is closed, and the
-- floating editor when focus leaves it
vim.api.nvim_create_autocmd({ "WinEnter", "WinClosed" }, {
    group = vim.api.nvim_create_augroup("cp_views", { clear = true }),
    callback = function()
        vim.schedule(function()
            local current = view_of(vim.api.nvim_get_current_win())

            for _, view in ipairs(views) do
                if not view.busy and #view.wins > 0 then
                    local leave = view.float and current ~= view

                    if not is_open(view) or leave then
                        close(view)
                    end
                end
            end
        end)
    end,
})

local function each_open(fn)
    for _, view in ipairs(views) do
        if is_open(view) and not view.busy then
            fn(view)
        end
    end
end

-- Zooming or resizing the terminal
vim.api.nvim_create_autocmd("VimResized", {
    group = "cp_views",
    callback = vim.schedule_wrap(function()
        each_open(resize)
    end),
})

-- Layouts that fit their text follow it while you type
vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = "cp_views",
    pattern = { "input*.txt", "output*.txt" },
    callback = function(ev)
        each_open(function(view)
            if view.layout.fit and vim.tbl_contains(view.bufs, ev.buf) then
                view.layout.resize(view)
            end
        end)
    end,
})

function M.is_view(win)
    return view_of(win == 0 and vim.api.nvim_get_current_win() or win) ~= nil
end

-- New results came in
function M.refresh()
    each_open(function(view)
        view.layout.draw(view, view.info)
    end)
end

-- Reopen what is open around `switch()`, which changes the style
function M.restyle(switch)
    local reopen = {}
    local current = vim.api.nvim_get_current_win()

    for _, view in ipairs(views) do
        if is_open(view) then
            table.insert(reopen, {
                view = view,
                pane = view_of(current) == view
                    and (current == view.wins[2] and 2 or 1),
            })
        end

        close(view)
    end

    if suspended then
        table.insert(reopen, 1, { view = panel, pane = false })
    end

    switch()

    for _, r in ipairs(reopen) do
        show(r.view, r.view.test, 1, r.view.dir)

        if r.pane then
            vim.api.nvim_set_current_win(r.view.wins[r.pane])
        end
    end
end

-- Hide the panel for something that needs its place. Returns a function that
-- brings it back.
function M.suspend_panel()
    if is_open(panel) then
        suspended = { dir = panel.dir, test = panel.test }
        close(panel)
    elseif suspended then
        -- still away for results that these replace: now it's up to these
        suspended = { dir = suspended.dir, test = suspended.test }
    end

    local mine = suspended

    return function()
        if
            mine
            and mine == suspended
            and files.count_tests(mine.dir) >= mine.test
        then
            show(panel, mine.test, 1, mine.dir)
        end
    end
end

-- ============================================================
-- Actions
-- ============================================================

-- Open `view` on the last test shown for the same problem, else Test 1
local function open(view, dir)
    local n = dir == view.dir and view.test or 1

    show(view, math.min(n, math.max(1, files.count_tests(dir))), 1, dir)
end

function M.toggle_panel()
    if is_open(panel) then
        close(panel)
        return
    end

    local dir = M.dir()

    if dir then
        leave_editor()
        open(panel, dir)
    end
end

function M.open_editor()
    local dir = M.dir()

    if dir then
        open(editor, dir)
    end
end

-- Test N in the panel if it's open, otherwise in the floating editor.
-- When the panel already shows it, jump into the panel.
function M.show_test(n)
    local view = is_open(panel) and panel or editor
    local dir = M.dir()

    if not dir then
        return
    end

    local again = view == panel and panel.test == n and panel.dir == dir
    show(view, n, 1, dir)

    if again then
        vim.api.nvim_set_current_win(panel.wins[1])
    end
end

function M.save_all()
    local dir = M.dir()

    if not dir then
        return
    end

    local saved = files.save_tests(dir)

    vim.notify(
        saved > 0 and ("Saved " .. saved .. " CP test files")
            or "CP test files already saved",
        INFO
    )
end

-- Delete all CP input/output files
function M.clean()
    local dir = M.dir()

    if not dir then
        return
    end

    -- The panel / editor may show files that are about to go
    M.close_all()

    ui.forget(dir)

    local deleted = files.delete_tests(dir, 0)

    vim.notify(
        deleted > 0 and ("Deleted " .. deleted .. " CP input/output files")
            or "No CP input/output files found",
        INFO
    )
end

-- Preview text with highlighted section headers
local function test_preview(input, output)
    local lines, extmarks = {}, {}

    local function section(title, path)
        local header = report.rule(
            string.format(
                "── %s · %s ",
                title,
                vim.fn.fnamemodify(path, ":t")
            ),
            50
        )

        table.insert(lines, header)
        table.insert(extmarks, {
            row = #lines,
            col = 0,
            end_col = #header,
            hl_group = "Title",
        })

        local content = vim.fn.readfile(path)

        if #content == 0 then
            table.insert(lines, "(empty)")
            table.insert(extmarks, {
                row = #lines,
                col = 0,
                end_col = 7,
                hl_group = "Comment",
            })
        else
            vim.list_extend(lines, content)
        end
    end

    section("Input", input)
    table.insert(lines, "")
    section("Expected output", output)

    return { text = table.concat(lines, "\n"), extmarks = extmarks, loc = false }
end

-- Pick a test with Snacks: preview shows input + expected
-- output, <CR> opens it in the side panel (like <leader>ic)
function M.pick()
    local dir = M.dir()

    if not dir then
        return
    end

    -- Preview what's on screen, not stale files
    files.save_tests(dir)

    local items = {}

    for n = 1, files.count_tests(dir) do
        local input, output = files.test_files(dir, n - 1)
        local input_lines = vim.fn.readfile(input)
        local output_lines = vim.fn.readfile(output)
        local searchable = table.concat(input_lines, " ")
            .. " "
            .. table.concat(output_lines, " ")

        table.insert(items, {
            test = n,
            text = "Test " .. n .. " " .. searchable:sub(1, 500),
            input = input,
            input_count = #input_lines,
            output_count = #output_lines,
            first_line = input_lines[1] or "",
            preview = test_preview(input, output),
        })
    end

    if #items == 0 then
        vim.notify(
            "No test cases found. Press <leader>ic or <leader>ib first.",
            WARN
        )
        return
    end

    Snacks.picker({
        title = "CP Tests · " .. vim.fn.fnamemodify(dir, ":t"),
        items = items,
        preview = "preview",
        format = function(item)
            return {
                { string.format("Test %-3d", item.test), "Title" },
                {
                    string.format(
                        "%-12s",
                        vim.fn.fnamemodify(item.input, ":t")
                    ),
                    "Comment",
                },
                {
                    string.format(
                        "%3d in · %3d out   ",
                        item.input_count,
                        item.output_count
                    ),
                    "Number",
                },
                { item.first_line:sub(1, 60), "Normal" },
            }
        end,
        confirm = function(picker, item)
            picker:close()

            if not item then
                return
            end

            leave_editor()
            show(panel, item.test, 1, dir)
        end,
    })
end

return M
