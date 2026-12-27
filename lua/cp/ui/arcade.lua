-- Arcade: every test is a stage. The panel is a dock along the bottom with a
-- stage list, results are a scoreboard in the middle of the screen, and each
-- test is an alien that only goes away once it passes.
local color = require("config.color")
local kit = require("cp.ui.kit")
local pixels = require("config.pixels")
local report = require("cp.report")
local ui = require("cp.ui")

local M = {}

-- ============================================================
-- Look
-- ============================================================

local c = {}

kit.theme("arcade", function(pick)
    c.pink = pick("#ff5fa8", "#c2187a")
    c.cyan = pick("#4be3ff", "#007a99")
    c.yellow = pick("#ffe45c", "#8a6400")
    c.green = pick("#63f596", "#1a7f3c")
    c.red = pick("#ff5470", "#c0143c")
    c.purple = pick("#a77bff", "#6a35c9")
    c.dim = kit.fg("Comment", "#808080")
    c.shadow = pick("#46307a", "#d3c6ee")

    local ink = pick("#14101f", "#ffffff")

    for name, hl in pairs({
        Pink = { fg = c.pink, bold = true },
        Cyan = { fg = c.cyan, bold = true },
        Yellow = { fg = c.yellow, bold = true },
        Green = { fg = c.green, bold = true },
        Red = { fg = c.red, bold = true },
        Purple = { fg = c.purple },
        Dim = { fg = c.dim },
        Shadow = { fg = c.shadow },
        P1 = { fg = ink, bg = c.pink, bold = true },
        P2 = { fg = ink, bg = c.cyan, bold = true },
        Select = { fg = ink, bg = c.yellow, bold = true },
    }) do
        vim.api.nvim_set_hl(0, "CpArcade" .. name, hl)
    end

    -- the colors a banner cycles through when you win
    c.rainbow = {}

    local stops = { c.pink, c.yellow, c.green, c.cyan, c.purple }

    for i, from in ipairs(stops) do
        for step = 0, 3 do
            table.insert(
                c.rainbow,
                color.blend(stops[i % #stops + 1], from, step / 4)
            )
        end
    end
end)

-- status -> { label, highlight, color }
local LABELS = {
    AC = { "CLEAR", "CpArcadeGreen", "green" },
    WA = { "MISS", "CpArcadeRed", "red" },
    RE = { "CRASH", "CpArcadeRed", "red" },
    TLE = { "TIME UP", "CpArcadeYellow", "yellow" },
    OLE = { "OVERFLOW", "CpArcadeYellow", "yellow" },
    ERR = { "NO SIGNAL", "CpArcadeRed", "red" },
}

local ALIEN = {
    "..#...#..",
    "...###...",
    ".#######.",
    "##.###.##",
    "#########",
    "#.#####.#",
    "..#...#..",
    ".##...##.",
}

local BOOM = {
    "....#....",
    ".#..#..#.",
    "..#...#..",
    ".........",
    "##.....##",
    ".........",
    "..#...#..",
    ".#..#..#.",
}

local function sprite(grid, hex)
    return pixels.draw(grid, function()
        return hex
    end)
end

-- Big text as rows, no wider than `width` (without its shadow or as plain text
-- when there is no room). `frame` makes the colors run through it.
local function banner(width, text, from, to, frame)
    local grid = pixels.text(text, true)

    if #grid[1] > width then
        grid = pixels.text(text)
    end

    if #grid[1] > width then
        return { { { text, "CpArcadePink" } } }
    end

    return pixels.draw(grid, function(ch, y, x)
        if ch == "s" then
            return c.shadow
        elseif frame then
            return c.rainbow[(y + frame + math.floor(x / 5)) % #c.rainbow + 1]
        end

        return color.blend(to, from, (y - 1) / 4)
    end)
end

local function add_rows(b, rows, width)
    for _, row in ipairs(rows) do
        b.add(kit.center(row, width))
    end
end

-- One alien (or explosion) per test, when they fit
local function add_aliens(b, results, width)
    if #results * 12 - 3 > width then
        return
    end

    local rows = { {}, {}, {}, {} }

    for i, r in ipairs(results) do
        local art = r.status == "AC" and sprite(BOOM, c.green)
            or sprite(ALIEN, c[LABELS[r.status][3]])

        for y, row in ipairs(rows) do
            if i > 1 then
                table.insert(row, "   ")
            end

            vim.list_extend(row, art[y])
        end
    end

    b.add()
    add_rows(b, rows, width)
end

local function commas(n)
    local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()

    return (s:gsub("^,", ""))
end

-- 1000 for a pass and up to 1000 more for speed
local function points(r)
    return r.status == "AC" and 1000 + math.max(0, 1000 - math.floor(r.time))
        or 0
end

local function score(results)
    local total = 0

    for _, r in ipairs(results) do
        total = total + points(r)
    end

    return total
end

local function rank(time)
    return time < 50 and "S"
        or time < 200 and "A"
        or time < 500 and "B"
        or time < 1000 and "C"
        or "D"
end

-- ============================================================
-- Panel: a dock along the bottom, stages | input | expected
-- ============================================================

M.panel = kit.dock({
    split = "below",
    list = "left",
    list_width = 27,
    list_title = "%#CpArcadeSelect# SELECT STAGE %*",
})

local function draw_stages(win, info)
    local b = report.builder()

    for n = 1, info.count do
        local r = info.status(n)
        local label = r and LABELS[r.status]
        local current = n == info.test

        b.add({
            {
                current and " ▶ " or "   ",
                "CpArcadeYellow",
            },
            {
                string.format("%02d  ", n),
                current and "CpArcadeYellow" or "CpArcadeDim",
            },
            {
                string.format("%-9s", label and label[1] or "· · ·"),
                label and label[2] or "CpArcadeDim",
            },
            {
                r and string.format("%9s", report.time(r)) or "",
                "CpArcadeDim",
            },
        })
    end

    b.add({ { "    +  new stage", "CpArcadePurple" } })
    report.paint(vim.api.nvim_win_get_buf(win), b)
    pcall(vim.api.nvim_win_set_cursor, win, { info.test, 0 })
end

function M.panel.draw(view, info)
    local function name(path)
        return vim.fn.fnamemodify(path, ":t")
    end

    vim.wo[view.wins[1]].winbar = string.format(
        "%%#CpArcadeP1# STAGE %d/%d ▸ INPUT %%#CpArcadeDim# %s",
        info.test,
        info.count,
        name(info.input)
    )
    vim.wo[view.wins[2]].winbar = string.format(
        "%%#CpArcadeP2# EXPECTED %%#CpArcadeDim# %s %%=]t [t  <C-n> new ",
        name(info.output)
    )

    if view.extras[1] then
        draw_stages(view.extras[1], info)
    end
end

-- ============================================================
-- Editor: the whole cabinet, two double-framed screens below a marquee
-- ============================================================

-- rows above the screens: the marquee with a blank line around it
local function marquee_rows()
    return vim.o.lines >= 24 and vim.o.columns >= 60 and 6 or 0
end

M.editor = kit.floats(function()
    local columns, lines = vim.o.columns, vim.o.lines
    local total = math.min(columns - 2, 150)
    local head = marquee_rows()
    local height = math.max(4, math.min(lines - head - 4, 32))
    local row = math.max(0, math.floor((lines - head - height - 3) / 2))
    local col = math.floor((columns - total) / 2)
    local left = math.floor(total / 2) - 2

    local function screen(at, width, hl)
        return {
            row = row + head,
            col = at,
            width = width,
            height = height,
            border = "double",
            number = true,
            zindex = 50,
            winhl = "FloatBorder:" .. hl .. ",LineNr:CpArcadeDim",
        }
    end

    return {
        input = screen(col, left, "CpArcadePink"),
        output = screen(col + left + 2, total - left - 4, "CpArcadeCyan"),
        -- covers the code, the marquee is drawn right above the screens
        header = {
            row = 0,
            col = 0,
            width = columns,
            height = math.max(1, lines - 1),
            focusable = false,
            border = "none",
            zindex = 49,
            winhl = "NormalFloat:Normal",
        },
    }
end)

function M.editor.draw(view, info)
    vim.api.nvim_win_set_config(view.wins[1], {
        title = {
            {
                string.format(" STAGE %d/%d ▸ INPUT ", info.test, info.count),
                "CpArcadeP1",
            },
        },
        title_pos = "left",
        footer = {
            { " <Tab> switch  ]t [t  <C-n> new  <C-s> save ", "CpArcadeDim" },
        },
        footer_pos = "left",
    })
    vim.api.nvim_win_set_config(view.wins[2], {
        title = { { " EXPECTED ", "CpArcadeP2" } },
        title_pos = "right",
        footer = { { " R paste  <C-x> delete  q close ", "CpArcadeDim" } },
        footer_pos = "right",
    })

    local header = view.extras[1]
    local b = report.builder()

    if marquee_rows() == 0 then
        report.paint(vim.api.nvim_win_get_buf(header), b)
        return
    end

    local top = vim.api.nvim_win_get_position(view.wins[1])[1]

    for _ = 1, top - 5 do
        b.add()
    end

    -- alien, STAGE N, alien (the alien is gone if the stage is cleared)
    local r = info.status(info.test)
    local cleared = r and r.status == "AC"
    local hex = r and c[LABELS[r.status][3]] or c.purple
    local alien = sprite(cleared and BOOM or ALIEN, hex)
    local text = banner(
        vim.api.nvim_win_get_width(header) - 30,
        "STAGE " .. info.test,
        c.yellow,
        c.pink
    )
    local rows = {}

    for y = 1, 4 do
        local gap = (" "):rep(5)
        local middle = text[y] or { { (" "):rep(kit.row_width(text[1])) } }

        rows[y] =
            vim.iter({ alien[y], { { gap } }, middle, { { gap } }, alien[y] })
                :flatten(1)
                :totable()
    end

    add_rows(b, rows, vim.o.columns)
    report.paint(vim.api.nvim_win_get_buf(header), b)
end

-- ============================================================
-- Runs: a small screen in the corner
-- ============================================================

local function hud_width()
    return math.min(34, vim.o.columns - 4)
end

local function hud(title, title_hl, lines)
    local b = report.builder()

    for _, line in ipairs(lines) do
        b.add(vim.list_extend({ " " }, line))
    end

    kit.card("run", b, {
        row = 1,
        col = -2,
        width = hud_width(),
        border = "double",
        title = { { " " .. title .. " ", title_hl } },
        winhl = "FloatBorder:CpArcadePurple",
    })
end

-- ■ for every finished stage, in the color of its result
local function pips(tests, results)
    local row = {}
    local fits = math.floor((hud_width() - 2) / 2)

    for i = math.max(1, #results - fits + 2), math.min(#tests, #results + fits) do
        if #row < fits then
            local r = results[i]

            table.insert(row, {
                r and "■ " or "□ ",
                r and LABELS[r.status][2] or "CpArcadeDim",
            })
        end
    end

    return row
end

local function playing(tests, results, note)
    hud(
        string.format("STAGE %d/%d", math.min(#results + 1, #tests), #tests),
        "CpArcadeP2",
        { pips(tests, results), note and { note } or nil }
    )
end

function M.start(ctx, tests)
    if not ctx.lang.build then
        playing(tests, {})
        return
    end

    local width, block = hud_width() - 2, 8

    kit.animate("run", 60, function(frame)
        local span = width - block
        local at = (frame - 1) % (span * 2)
        at = at > span and span * 2 - at or at

        hud("LOADING", "CpArcadeP1", {
            { { ctx.name, "CpArcadeDim" } },
            {
                { ("░"):rep(at), "CpArcadePurple" },
                { ("█"):rep(block), "CpArcadePink" },
                { ("░"):rep(span - at), "CpArcadePurple" },
            },
        })
    end)
end

function M.compiled(_, tests, _, warnings)
    kit.stop("run")
    playing(
        tests,
        {},
        warnings > 0 and { warnings .. " warnings", "CpArcadeYellow" } or nil
    )
end

function M.progress(_, tests, results)
    playing(tests, results)
end

-- ============================================================
-- Results
-- ============================================================

-- A screen in the middle. It takes the keyboard so you can scroll and q it,
-- and goes away when you leave it.
local function open_screen(border)
    return kit.screen({
        border = "double",
        winhl = "FloatBorder:" .. border,
        footer = { { " q close  <leader>iR play again ", "CpArcadeDim" } },
    })
end

local function board_width()
    return math.min(92, vim.o.columns - 6)
end

local function scoreboard(b, results, stats)
    local slowest = math.max(stats.max, 0.001)
    local room = b.width - 44

    for i, r in ipairs(results) do
        local label = LABELS[r.status]
        local bar = room >= 8 and room or 0
        local full = math.floor(bar * r.time / slowest + 0.5)
        full = math.min(bar, math.max(1, full))

        b.add(kit.fit({
            { string.format("  STAGE %-3d ", i), "CpArcadeCyan" },
            { string.format("%-10s", label[1]), label[2] },
            { ("▄"):rep(full), "CpArcadePink" },
            { ("▄"):rep(bar - full), "CpArcadeShadow" },
            { string.format("%11s", report.time(r)), "Normal" },
            {
                string.format(
                    "%9s",
                    points(r) > 0 and "+" .. commas(points(r)) or "0"
                ),
                points(r) > 0 and "CpArcadeYellow" or "CpArcadeDim",
            },
        }, b.width + 2))
    end
end

local function outcome(results, stats)
    if stats.failed == 0 then
        return "STAGE CLEAR", c.green, c.cyan, "CpArcadeGreen"
    end

    local only = {}

    for _, r in ipairs(results) do
        if r.status ~= "AC" then
            only[r.status] = true
        end
    end

    if vim.tbl_count(only) == 1 and only.TLE then
        return "TIME UP", c.yellow, c.red, "CpArcadeYellow"
    elseif vim.tbl_count(only) == 1 and only.RE then
        return "CRASHED", c.red, c.purple, "CpArcadeRed"
    elseif stats.passed > 0 then
        return "SO CLOSE", c.yellow, c.pink, "CpArcadePink"
    end

    return "GAME OVER", c.red, c.pink, "CpArcadeRed"
end

local function totals(results, stats)
    local row = {
        { "SCORE ", "CpArcadeDim" },
        { commas(score(results)), "CpArcadeYellow" },
        { "   SLOWEST ", "CpArcadeDim" },
        { report.ms(stats.max), "Normal" },
    }

    if stats.failed == 0 then
        vim.list_extend(row, {
            { "   RANK ", "CpArcadeDim" },
            { rank(stats.max), "CpArcadePink" },
        })
    end

    if ui.combo > 1 then
        vim.list_extend(row, {
            { "   COMBO ", "CpArcadeDim" },
            { "x" .. ui.combo, "CpArcadeGreen" },
        })
    end

    return row
end

local function show_board(ctx, results, stats)
    local b = report.builder()
    b.width = board_width()

    local text, from, to, border = outcome(results, stats)

    b.add()
    add_rows(b, banner(b.width, text, from, to), b.width)
    b.add(kit.center(
        kit.fit({
            {
                string.format("%d/%d stages cleared", stats.passed, #results),
                border,
            },
            { "  " .. ctx.name, "CpArcadeDim" },
        }, b.width),
        b.width
    ))
    add_aliens(b, results, b.width)
    b.add()
    scoreboard(b, results, stats)
    b.add()
    b.add(kit.center(kit.fit(totals(results, stats), b.width), b.width))

    for i, r in ipairs(results) do
        if r.status ~= "AC" then
            local label = LABELS[r.status]

            b.add()
            b.add(kit.fit({
                { "  ▓▒░ ", label[2] },
                { "STAGE " .. i .. "  ", "CpArcadeCyan" },
                { require("cp.config").STATUS[r.status][2], label[2] },
                { " ░▒▓", label[2] },
                {
                    "  " .. vim.fn.fnamemodify(r.test.input, ":t"),
                    "CpArcadeDim",
                },
            }, b.width + 2))
            report.details(b, r)
        end
    end

    report.show(b, open_screen(border))
end

-- all passed: celebrate for a moment, then get out of the way
local function win(results, stats)
    local text = "YOU WIN!"
    local width = math.min(#pixels.text(text, true)[1] + 24, vim.o.columns - 4)

    kit.toast(
        "win",
        3600,
        {
            border = "double",
            width = width,
            winhl = "FloatBorder:CpArcadeYellow",
        },
        50,
        function(frame)
            local b = report.builder()

            b.add()
            add_rows(b, banner(width, text, nil, nil, frame), width)
            b.add(kit.center({
                {
                    string.format("%d/%d stages cleared", #results, #results),
                    "CpArcadeGreen",
                },
            }, width))
            add_aliens(b, results, width)
            b.add()
            b.add(kit.center(kit.fit(totals(results, stats), width), width))

            return b
        end
    )
end

local function generated(ctx, results)
    local last = results[#results]

    if last.status ~= "AC" then
        show_board(ctx, results, report.stats(results))
        return
    end

    kit.toast(
        "saved",
        2500,
        {
            row = 1,
            col = -2,
            border = "double",
            winhl = "FloatBorder:CpArcadeGreen",
        },
        1,
        function()
            local b = report.builder()

            b.add(kit.fit({
                { " GAME SAVED ", "CpArcadeGreen" },
                { string.format(" %d outputs ", #results), "CpArcadeDim" },
                {
                    "· max " .. report.ms(report.stats(results).max) .. " ",
                    "CpArcadeDim",
                },
            }, vim.o.columns - 2))

            return b
        end
    )
end

function M.finish(ctx, results, kind)
    local stats = report.stats(results)

    -- only seen while you're typing, see kit.when_normal()
    hud("RESULTS", stats.failed == 0 and "CpArcadeP2" or "CpArcadeP1", {
        {
            {
                string.format("%d/%d cleared", stats.passed, #results),
                stats.failed == 0 and "CpArcadeGreen" or "CpArcadeRed",
            },
            { "  <Esc> to see", "CpArcadeDim" },
        },
    })

    kit.when_normal(function()
        kit.clear()

        if kind == "generate" then
            generated(ctx, results)
        elseif kind == "check" and stats.failed == 0 then
            win(results, stats)
        else
            show_board(ctx, results, stats)
        end
    end)
end

function M.compile_error(ctx, res)
    hud("TILT", "CpArcadeP1", {
        {
            { "won't compile", "CpArcadeRed" },
            { "  <Esc> to see", "CpArcadeDim" },
        },
    })

    kit.when_normal(function()
        kit.clear()

        local b = report.builder()
        b.width = board_width()

        b.add()
        add_rows(b, banner(b.width, "TILT!", c.red, c.yellow), b.width)
        b.add(kit.center({
            { ctx.name, "CpArcadeDim" },
            { "  doesn't compile", "CpArcadeRed" },
        }, b.width))
        b.add()
        b.prefix = { "  " }
        report.compiler_output(b, ctx, res)
        b.wrap = true
        report.show(b, open_screen("CpArcadeRed"))
    end)
end

-- <leader>iq in a screen of its own
function M.terminal()
    local width = math.min(110, vim.o.columns - 6)
    local height = math.max(8, math.floor(vim.o.lines * 0.7))
    local win = vim.api.nvim_open_win(kit.scratch(), true, {
        relative = "editor",
        row = math.floor((vim.o.lines - height - 3) / 2),
        col = math.floor((vim.o.columns - width - 2) / 2),
        width = width,
        height = height,
        border = "double",
        title = { { " FREE PLAY ", "CpArcadeP1" } },
        title_pos = "center",
        style = "minimal",
    })

    vim.wo[win].winhighlight = "FloatBorder:CpArcadePink"

    return win
end

return M
