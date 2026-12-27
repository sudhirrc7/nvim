-- Mission Control: a green CRT console on the left of the code. Every test is
-- a checkpoint on the way to orbit: the rocket climbs along the edge of the
-- screen while they run, and the results are its flight recorder.
local canvas = require("cp.ui.canvas")
local config = require("cp.config")
local kit = require("cp.ui.kit")
local pixels = require("config.pixels")
local report = require("cp.report")

local M = {}

local ROCKET, SATELLITE = "\u{f0463}", "\u{f0471}"

-- ============================================================
-- Look: phosphor on glass, whatever the colorscheme
-- ============================================================

local GLASS = kit.skin("CpCrt", {
    bg = "#07130d",
    fg = "#8fe3ac",
    dim = "#4d8f6a",
    faint = "#234a35",
    line = "#0d2418",
    select = "#1d4a33",
    good = "#d2ffdf",
    bad = "#ff7a66",
    warn = "#ffc05c",
})

-- status -> { what the console says, highlight }
local CALLS = {
    AC = { "GO", "CpCrtGood" },
    WA = { "OFF COURSE", "CpCrtBad" },
    RE = { "ENGINE OUT", "CpCrtBad" },
    TLE = { "NO SIGNAL", "CpCrtWarn" },
    OLE = { "RADIO FLOOD", "CpCrtWarn" },
    ERR = { "NO IGNITION", "CpCrtBad" },
}

local BLANK = "CpCrtDim"

local function call(r)
    return r and CALLS[r.status] or { "STANDBY", BLANK }
end

local function clamp(n, low, high)
    return math.max(low, math.min(high, n))
end

-- ▞▞ TITLE ─────────
local function heading(b, title, width, hl)
    b.add({
        { "▞▞ ", hl or "CpCrtDim" },
        { title .. " ", hl or "CpCrtBold" },
        {
            ("─"):rep(math.max(0, width - kit.width(title) - 4)),
            "CpCrtFaint",
        },
    })
end

-- a bar of dots, `part` of `width` cells
local function gauge(part, width)
    local half = clamp(math.floor(part * width * 2 + 0.5), 1, width * 2)
    local full = math.floor(half / 2)
    local rest = width - full - half % 2

    return {
        { ("⣿"):rep(full) .. (half % 2 == 1 and "⡇" or ""), "CpCrtBase" },
        { ("⣀"):rep(rest), "CpCrtFaint" },
    }
end

-- ============================================================
-- Earth
-- ============================================================

-- 64 x 24, from 180W and 90N
local MAP = {
    "................................................................",
    "................##############.....##............##.............",
    "....##.....##########.#######......###...##....###########.##...",
    "...################....###..##...###############################",
    "...##....######..#####.........#.##.#####################...#...",
    "..........#############.........#########################.......",
    "..........##########...........##.########################......",
    "...........########............###....################.#........",
    "............###..#...........#########################..........",
    ".............###..##.........#############...#######.#..........",
    "................##.###.......#############...##..###..#.........",
    "..................######.........########.....#...####..........",
    "..................########........######..........#.##.###......",
    "..................########........######...........##..#.#......",
    "...................#######........#####.#............######.....",
    "...................######.........####..............########....",
    "...................####............##...............##..###.....",
    "...................##.....................................#...#.",
    "...................#............................................",
    "...................##...........................................",
    ".....................#..........................................",
    "........................###################################.....",
    "################################################################",
    "################################################################",
}

local LAND = ("#"):byte()

-- Draws the planet at dot cx, cy with radius r, turned by `spin` radians and
-- lit from the upper left
local function earth(c, cx, cy, r, spin)
    local tilt_cos, tilt_sin = math.cos(0.4), math.sin(0.4)

    for y = -r, r do
        for x = -r, r do
            local nx, ny = x / r, y / r
            local d = nx * nx + ny * ny

            if d <= 1 then
                local nz = math.sqrt(1 - d)
                local up = ny * tilt_cos - nz * tilt_sin
                local out = ny * tilt_sin + nz * tilt_cos
                local lat = math.asin(clamp(-up, -1, 1)) / math.pi
                local lon = (math.atan2(nx, out) + spin) / (2 * math.pi)
                local row = clamp(math.floor((0.5 - lat) * 24), 0, 23)
                local col = math.floor((lon + 0.5) * 64) % 64
                local land = MAP[row + 1]:byte(col + 1) == LAND
                local light = 0.2 - 0.45 * nx - 0.35 * ny + 0.75 * nz
                local px, py = cx + x, cy + y

                if land and light > canvas.threshold(px, py) then
                    c.dot(px, py, light > 0.5 and "CpCrtBase" or "CpCrtDim", 2)
                elseif light * 0.22 > canvas.threshold(px, py) or d > 0.95 then
                    c.dot(px, py, "CpCrtDim", 1)
                end
            end
        end
    end
end

-- ============================================================
-- Panel and editor
-- ============================================================

-- { ● ● ○ } for the tests around the current one
local function lamps(info, width)
    local fits = math.max(1, math.floor(width / 3))
    local first =
        clamp(info.test - math.floor(fits / 2), 1, info.count - fits + 1)
    first = math.max(1, first)

    local lights, numbers = {}, {}

    for n = first, math.min(info.count, first + fits - 1) do
        local r = info.status(n)
        local here = n == info.test

        table.insert(lights, { (r and "● " or "○ ") .. " ", call(r)[2] })
        table.insert(numbers, {
            string.format("%-3d", n),
            here and "CpCrtGood" or "CpCrtFaint",
        })
    end

    return lights, numbers
end

-- The flight plan: Earth and the current test, then one lamp per test
local function flight_plan(win, info, spin)
    local width, height =
        vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)

    height = height - (vim.wo[win].winbar ~= "" and 1 or 0)
    local b = report.builder()
    local r = info.status(info.test)
    local facts = {
        {
            { "TEST ", "CpCrtDim" },
            { info.test .. "/" .. info.count, "CpCrtGood" },
        },
        { { call(r)[1], call(r)[2] } },
        { { r and report.time(r) or "-- ms", "CpCrtDim" } },
    }
    local lights, numbers = lamps(info, width - 2)

    -- the lamps need 3 lines, the planet at least 5
    local rows = math.min(height - 3, 11, math.floor((width - 14) / 2))

    if rows >= 5 then
        local c = canvas.new(rows * 2 + 1, rows)
        earth(c, rows * 2, rows * 2 - 1, rows * 2 - 1, spin)

        local top = math.floor((rows - #facts) / 2)

        for y, row in ipairs(c.rows()) do
            local line = vim.list_extend({ " " }, row)
            table.insert(line, "  ")
            b.add(vim.list_extend(line, facts[y - top] or {}))
        end

        b.add()
    elseif height >= 3 then
        b.add(kit.fit({
            { " TEST ", "CpCrtDim" },
            { info.test .. "/" .. info.count .. "  ", "CpCrtGood" },
            call(r),
            { "  " .. (r and report.time(r) or ""), "CpCrtDim" },
        }, width))
    end

    if #b.lines + info.count + 2 <= height then
        -- room for the whole checklist
        heading(b, "CHECKLIST", width)

        for n = 1, info.count do
            local status = info.status(n)
            local here = n == info.test

            b.add(kit.spread({
                { here and " ▶ " or "   ", "CpCrtWarn" },
                {
                    string.format("%02d  ", n),
                    here and "CpCrtGood" or "CpCrtDim",
                },
                call(status),
            }, {
                { status and report.time(status) or "", "CpCrtDim" },
                " ",
            }, width))
        end
    else
        b.add(vim.list_extend({ " " }, lights))
        b.add(vim.list_extend({ " " }, numbers))
    end

    report.paint(vim.api.nvim_win_get_buf(win), b)
end

local function name(path)
    return vim.fn.fnamemodify(path, ":t")
end

-- Draws the flight plan. The planet turns to the test you go to.
local function draw_plan(view, info)
    local win = view.extras[1]

    if not win then
        return
    end

    local target = info.test * 1.1
    local from = view.spin or target
    view.spin = target

    if from == target then
        flight_plan(win, info, target)
        return
    end

    kit.animate("spin_" .. view.kind, 40, function(frame)
        if not vim.api.nvim_win_is_valid(win) or view.info ~= info then
            return false
        end

        local t = 1 - (1 - math.min(1, frame / 12)) ^ 3
        flight_plan(win, info, from + (target - from) * t)

        return frame < 12
    end)
end

M.panel = {}

local function size_panel(view)
    local size = vim.o.columns .. "x" .. vim.o.lines

    -- only when the editor changed, so a panel resized by hand stays that way
    if view.panel_size == size then
        return
    end

    view.panel_size = size

    local plan = view.extras[1]
    -- with the planet if there's room, the title takes a line too
    local rows = vim.o.lines >= 32 and 13 or 4
    local tall = vim.o.lines >= 18

    if plan and not tall then
        view.extras = {}
        pcall(vim.api.nvim_win_close, plan, true)
    elseif tall and not plan then
        plan = vim.api.nvim_open_win(kit.scratch(), false, {
            split = "above",
            win = view.wins[1],
            style = "minimal",
        })
        vim.wo[plan].winhighlight = GLASS
        vim.wo[plan].wrap = false
        vim.wo[plan].winfixheight = true
        vim.wo[plan].winbar = "%#CpCrtHead# FLIGHT PLAN %*"
        view.extras = { plan }
    end

    vim.api.nvim_win_set_width(
        view.wins[1],
        clamp(math.floor(vim.o.columns * 0.3), 24, 46)
    )

    if tall then
        vim.api.nvim_win_set_height(plan, rows)
    end

    -- the rest is shared
    local room = vim.api.nvim_win_get_height(view.wins[1])
        + vim.api.nvim_win_get_height(view.wins[2])
    vim.api.nvim_win_set_height(view.wins[1], math.floor(room / 2))
end

function M.panel.open(view, bufs)
    local input = vim.api.nvim_open_win(bufs[1], false, {
        split = "left",
        win = -1,
    })
    local output = vim.api.nvim_open_win(bufs[2], false, {
        split = "below",
        win = input,
    })

    for _, win in ipairs({ input, output }) do
        vim.wo[win].winfixwidth = true
        vim.wo[win].winhighlight = GLASS
        vim.wo[win].wrap = false
    end

    view.wins, view.extras = { input, output }, {}
    view.panel_size, view.spin = nil, nil
    size_panel(view)
end

M.panel.resize = size_panel

function M.panel.draw(view, info)
    vim.wo[view.wins[1]].winbar =
        string.format("%%#CpCrtHead# UPLINK %%#CpCrtDim# %s", name(info.input))
    vim.wo[view.wins[2]].winbar = string.format(
        "%%#CpCrtHead# EXPECTED %%#CpCrtDim# %s %%=%s",
        name(info.output),
        vim.api.nvim_win_get_width(view.wins[2]) >= 32 and "]t [t " or ""
    )
    draw_plan(view, info)
end

-- Three monitors: the flight plan, and the two texts next to it
M.editor = kit.floats(function(view)
    local columns, lines = vim.o.columns, vim.o.lines
    local total = columns <= 140 and columns or 132
    local height = math.min(lines - 3, 44)
    local row = math.max(0, math.floor((lines - height - 2) / 2))
    local col = math.floor((columns - total) / 2)
    local plan = columns >= 80 and lines >= 16 and 38 or 0
    local left = col + (plan > 0 and plan + 2 or 0)
    local width = total - (left - col) - 2
    local upper = math.max(1, math.ceil((height - 2) / 2))

    local function monitor(o)
        return vim.tbl_extend("error", o, {
            border = "rounded",
            zindex = 50,
            winhl = GLASS,
        })
    end

    if view.kind == "editor" and #view.wins == 0 then
        view.spin = nil
    end

    return {
        header = plan > 0 and monitor({
            row = row,
            col = col,
            width = plan,
            height = height,
            focusable = false,
        }) or nil,
        input = monitor({
            row = row,
            col = left,
            width = width,
            height = upper,
            number = true,
        }),
        output = monitor({
            row = row + upper + 2,
            col = left,
            width = width,
            height = math.max(1, height - upper - 2),
            number = true,
        }),
    }
end)

function M.editor.draw(view, info)
    vim.api.nvim_win_set_config(view.wins[1], {
        title = {
            { " UPLINK ", "CpCrtHead" },
            { " " .. name(info.input) .. " ", "CpCrtDim" },
        },
    })
    vim.api.nvim_win_set_config(view.wins[2], {
        title = {
            { " EXPECTED ", "CpCrtHead" },
            { " " .. name(info.output) .. " ", "CpCrtDim" },
        },
        footer = {
            {
                " <Tab> switch  ]t [t  <C-n> new  <C-s> save  R paste  <C-x> delete  q close ",
                "CpCrtDim",
            },
        },
    })

    if view.extras[1] then
        vim.api.nvim_win_set_config(view.extras[1], {
            title = { { " FLIGHT PLAN ", "CpCrtHead" } },
        })
        draw_plan(view, info)
    end
end

-- ============================================================
-- Runs: a camera on the launch tower, along the right edge
-- ============================================================

local SHIP = {
    "..#..",
    ".###.",
    ".#o#.",
    ".###.",
    ".###.",
    "#####",
    "#.#.#",
}

local SHIP_COLORS = { ["#"] = "#d2ffdf", o = "#1f6b4a" }
local TOWER_WIDTH = 12

-- `done` of `total` tests are behind it. `frame` moves the steam while it is
-- still on the ground.
local function tower(title, title_hl, total, results, frame)
    local height = vim.o.lines - 4
    local c = canvas.new(TOWER_WIDTH, height)
    local ground = height - 1
    local climb = ground - 5
    local flown = #results / math.max(1, total)
    local top = math.floor(climb * (1 - flown) + 0.5)

    -- stars, more of them up there
    for i = 1, height * 2 do
        local x = canvas.scatter(i) * TOWER_WIDTH * 2
        local y = canvas.scatter(i + 0.5) ^ 1.7 * height * 4

        if y < (ground - 3) * 4 then
            c.dot(x, y, "CpCrtFaint")
        end
    end

    -- exhaust
    for y = (top + 4) * 4, ground * 4 - 1 do
        local age = (y - (top + 4) * 4) / math.max(1, climb * 4)

        for x = 5, 8 do
            if 0.85 - age > canvas.threshold(x + y * 3, y) then
                c.dot(x, y, age < 0.15 and "CpCrtWarn" or "CpCrtDim", 1)
            end
        end
    end

    -- a lamp at the height of every checkpoint
    local step = math.max(1, math.ceil(total / math.max(1, climb)))

    for n = step, total, step do
        local r = results[n]
        local y = math.floor(climb * (1 - n / total) + 0.5) + 1

        c.put(8, y, string.format("%2d", n), r and "CpCrtDim" or "CpCrtFaint")
        c.put(11, y, r and "●" or "○", r and call(r)[2] or "CpCrtFaint")
    end

    if frame then
        for x = 0, 6 do
            local puff = (x * 31 + frame * 17) % 5

            c.put(
                x,
                ground - 1,
                puff < 2 and "░" or puff == 2 and "▒" or " ",
                "CpCrtDim"
            )
        end
    end

    c.put(0, ground, ("▔"):rep(TOWER_WIDTH), "CpCrtDim")

    for y, row in
        ipairs(pixels.draw(SHIP, function(ch)
            return SHIP_COLORS[ch]
        end))
    do
        local col = 1

        for _, chunk in ipairs(row) do
            if chunk.hl then
                c.put(col, top + y - 1, chunk[1], chunk.hl)
            end

            col = col + kit.width(chunk[1])
        end
    end

    local b = report.builder()

    for _, row in ipairs(c.rows()) do
        b.add(row)
    end

    kit.card("run", b, {
        row = 0,
        col = -1,
        border = "rounded",
        winhl = GLASS,
        title = { { " " .. title .. " ", title_hl or "CpCrtHead" } },
        title_pos = "center",
    })
end

function M.start(ctx, tests)
    if not ctx.lang.build then
        M.progress(ctx, tests, {})
        return
    end

    kit.animate("run", 90, function(frame)
        tower("FUELING", nil, #tests, {}, frame)
    end)
end

function M.compiled(ctx, tests, _, warnings)
    kit.stop("run")

    if warnings > 0 then
        vim.notify(warnings .. " compiler warnings", vim.log.levels.WARN)
    end

    M.progress(ctx, tests, {})
end

function M.progress(_, tests, results)
    tower(
        string.format("TEST %d", math.min(#results + 1, #tests)),
        nil,
        #tests,
        results
    )
end

-- ============================================================
-- Results: the flight recorder, in the place of the panel
-- ============================================================

local function console_width()
    if vim.o.columns < 100 then
        return vim.o.columns
    end

    return clamp(math.floor(vim.o.columns * 0.46), 50, 96)
end

local function show_console(b)
    local restore = require("cp.views").suspend_panel()

    report.show(b, function(buf)
        local wide = vim.o.columns >= 100
        local win = vim.api.nvim_open_win(buf, false, {
            split = wide and "left" or "above",
            win = -1,
            width = wide and console_width() or nil,
            height = not wide and math.floor(vim.o.lines * 0.55) or nil,
            style = "minimal",
        })

        vim.wo[win].winfixwidth = wide
        vim.wo[win].winhighlight = GLASS
        vim.wo[win].fillchars = "eob: "

        return win
    end, restore)
end

-- The planned climb to orbit, how far it went, and where it came down
local function trajectory(b, results)
    local width = b.width - 2
    local height = clamp(math.floor(vim.o.lines / 4), 6, 10)
    local c = canvas.new(width, height)
    local w, h = width * 2 - 1, height * 4 - 1
    local first = #results + 1

    for n = #results, 1, -1 do
        first = results[n].status ~= "AC" and n or first
    end

    local function altitude(t)
        return h - 2 - (h - 5) * (1 - (1 - t) ^ 2.2)
    end

    -- the last checkpoint isn't at the very edge
    local function at(n)
        return n / (#results + 0.35)
    end

    for x = 0, w do
        if x % 4 < 2 then
            c.dot(x, 1, "CpCrtFaint")
        end

        c.dot(x, h, "CpCrtDim")
    end

    local reached = first > #results and 1 or at(first)

    for x = 0, w do
        local t = x / w

        if t <= reached then
            c.line(x, altitude(t), x + 1, altitude(t + 1 / w), "CpCrtGood", 3)
        elseif x % 5 == 0 then
            c.dot(x, altitude(t), "CpCrtDim", 1)
        end
    end

    c.put(1, 0, " ORBIT ", "CpCrtDim")

    if first <= #results then
        -- tumbling down from there
        local x0, y0 = reached * w, altitude(reached)
        local fall = math.max(10, (h - y0) * 0.9)

        for i = 0, 40 do
            local t = i / 40
            local y = y0 - 5 * t + (h - y0 + 5) * t * t

            if i % 2 == 0 and x0 + fall * t < w then
                c.dot(x0 + fall * t, y, "CpCrtBad", 2)
            end
        end

        c.put(
            clamp(math.floor(x0 / 2), 0, width - 1),
            math.floor(y0 / 4),
            "✗",
            call(results[first])[2]
        )
    else
        c.put(width - 3, math.floor(altitude(1) / 4), ROCKET, "CpCrtGood")
    end

    for _, row in ipairs(c.rows()) do
        b.add(vim.list_extend({ " " }, row))
    end

    -- a lamp for every checkpoint, below its place on the curve
    local lights, numbers = canvas.new(width, 1), canvas.new(width, 1)
    local free = 0

    for n, r in ipairs(results) do
        local x = math.floor(at(n) * w / 2)

        lights.put(x, 0, r.status == "AC" and "●" or "✗", call(r)[2])

        if x >= free then
            numbers.put(x, 0, tostring(n), "CpCrtDim")
            free = x + #tostring(n) + 1
        end
    end

    b.add(vim.list_extend({ " " }, lights.rows()[1]))
    b.add(vim.list_extend({ " " }, numbers.rows()[1]))
end

local function telemetry(b, results, stats)
    local bar = b.width - 32

    for n, r in ipairs(results) do
        local row = {
            { string.format("  %02d ", n), "CpCrtDim" },
            { r.status == "AC" and "● " or "✗ ", call(r)[2] },
            { string.format("%-12s", call(r)[1]), call(r)[2] },
        }

        if bar >= 6 then
            vim.list_extend(
                row,
                gauge(r.time / math.max(stats.max, 0.001), bar)
            )
        end

        table.insert(
            row,
            { string.format("%10s", report.time(r)), "CpCrtBase" }
        )
        b.add(row)
    end
end

local function console(ctx, results, stats)
    local b = report.builder()
    local good = stats.failed == 0
    b.width = console_width() - 1

    b.add()
    b.add(kit.spread(
        kit.fit({
            " ",
            { " MISSION CONTROL ", "CpCrtHead" },
            { "  " .. ctx.name, "CpCrtDim" },
        }, b.width - 9),
        {
            {
                string.format("%d/%d GO ", stats.passed, #results),
                good and "CpCrtGood" or "CpCrtBad",
            },
        },
        b.width
    ))
    b.add()
    heading(b, "TRAJECTORY", b.width)
    trajectory(b, results)
    b.add()
    heading(b, "TELEMETRY · slowest " .. report.ms(stats.max), b.width)
    telemetry(b, results, stats)
    b.add()

    local width = b.width

    for n, r in ipairs(results) do
        if r.status ~= "AC" then
            local hl = call(r)[2]

            heading(b, "ANOMALY AT TEST " .. n, width, hl)
            b.prefix, b.width = { { " ▌", hl }, " " }, width - 3
            b.add(kit.fit({
                { config.STATUS[r.status][2], hl },
                { "  " .. name(r.test.input), "CpCrtDim" },
            }, b.width))
            b.add()

            local details = report.builder()
            details.width = b.width
            report.details(details, r)
            kit.columns(b, { { kit.wrap(details, b.width), b.width } })

            b.prefix, b.width = {}, width
            b.add()
        end
    end

    b.add(kit.fit({
        { " FLIGHT DIRECTOR: ", "CpCrtDim" },
        good and { "all stations report GO.", "CpCrtGood" }
            or {
                stats.failed == 1 and "one anomaly. Hold the launch."
                    or stats.failed .. " anomalies. Hold the launch.",
                "CpCrtWarn",
            },
    }, b.width))

    show_console(b)
end

-- All passed: into orbit, around a turning Earth
local function orbit(ctx, results, stats)
    local width = math.min(92, vim.o.columns - 4)
    local height = math.min(26, vim.o.lines - 5)
    local side = width >= 72 and height >= 12
    local space = side and width - 32 or width
    local r = math.floor(math.min(height * 4 / 2.5, space * 2 / 3.3))
    local cx, cy = space, height * 2

    local lines = {
        { "ORBIT ACHIEVED", "CpCrtGood" },
        { ("─"):rep(26), "CpCrtFaint" },
        { "VEHICLE    " .. ctx.name:sub(1, 15), "CpCrtBase" },
        {
            string.format("STATIONS   %d/%d GO", stats.passed, #results),
            "CpCrtBase",
        },
        { "SLOWEST    " .. report.ms(stats.max), "CpCrtBase" },
        { "TOTAL      " .. report.ms(stats.total), "CpCrtBase" },
        { "", "CpCrtBase" },
        { "You are go for submit.", "CpCrtWarn" },
    }

    -- where the ship is: x and y in dots, and whether it is behind the planet
    local function position(angle, reach)
        local x, y = math.cos(angle), math.sin(angle)
        local px = cx + x * r * 1.5 * reach
        local py = cy + (y * 0.42 - x * 0.3) * r * reach
        local dx, dy = (px - cx) / r, (py - cy) / r

        return px, py, y < 0 and dx * dx + dy * dy < 1
    end

    kit.toast(
        "orbit",
        6500,
        {
            border = "rounded",
            winhl = GLASS,
            title = { { " MISSION CONTROL ", "CpCrtHead" } },
            title_pos = "center",
        },
        90,
        function(frame)
            local c = canvas.new(width, height)

            for i = 1, width do
                local x = canvas.scatter(i) * width * 2
                local y = canvas.scatter(i + 0.5) * height * 4

                if (x - cx) ^ 2 + (y - cy) ^ 2 > (r + 2) ^ 2 then
                    c.dot(
                        x,
                        y,
                        (i + frame) % 23 == 0 and "CpCrtGood" or "CpCrtFaint"
                    )
                end
            end

            earth(c, cx, cy, r, frame * 0.05 - 1.5)

            for i = 0, 119 do
                local x, y, hidden = position(i / 120 * 2 * math.pi, 1)

                if not hidden and i % 2 == 0 then
                    c.dot(x, y, "CpCrtDim", 1)
                end
            end

            -- up from the ground first, then round and round with a bright trail
            local reach = 1 - 0.45 * math.max(0, 1 - frame / 16) ^ 2
            local angle = 0.9 + frame * 0.11

            for i = 0, 26 do
                local x, y, hidden = position(angle - i * 0.03, reach)

                if not hidden then
                    c.dot(x, y, i < 14 and "CpCrtWarn" or "CpCrtBase", 5)
                end
            end

            local x, y, hidden = position(angle, reach)

            if not hidden then
                c.put(
                    math.floor(x / 2),
                    math.floor(y / 4),
                    frame < 16 and ROCKET or SATELLITE,
                    "CpCrtGood"
                )
            end

            -- typed out like on a teleprinter
            local typed = frame * 5

            if side then
                local top = math.floor((height - #lines) / 2)

                for i, line in ipairs(lines) do
                    local text =
                        vim.fn.strcharpart(line[1], 0, math.max(0, typed))

                    c.put(space + 2, top + i - 1, text, line[2])
                    typed = typed - kit.width(line[1])
                end
            else
                c.put(1, 0, lines[1][1]:sub(1, typed), lines[1][2])
                c.put(1, height - 1, lines[4][1], lines[4][2])
            end

            local b = report.builder()

            for _, row in ipairs(c.rows()) do
                b.add(row)
            end

            return b
        end
    )
end

local function generated(ctx, results)
    local last = results[#results]
    local stats = report.stats(results)

    if last.status ~= "AC" then
        console(ctx, results, stats)
        return
    end

    kit.toast(
        "recorded",
        2500,
        {
            row = 1,
            col = -2,
            border = "rounded",
            winhl = GLASS,
        },
        1,
        function()
            local b = report.builder()

            b.add(kit.fit({
                { " TELEMETRY RECORDED ", "CpCrtGood" },
                { string.format(" %d outputs ", #results), "CpCrtBase" },
                { "· max " .. report.ms(stats.max) .. " ", "CpCrtDim" },
            }, vim.o.columns - 2))

            return b
        end
    )
end

function M.finish(ctx, results, kind)
    local stats = report.stats(results)

    -- only seen while you're typing, see kit.when_normal()
    tower(
        "<Esc>",
        stats.failed == 0 and "CpCrtGood" or "CpCrtBad",
        #results,
        results
    )

    kit.when_normal(function()
        kit.clear()

        if kind == "generate" then
            generated(ctx, results)
        elseif kind == "check" and stats.failed == 0 then
            orbit(ctx, results, stats)
        else
            console(ctx, results, stats)
        end
    end)
end

function M.compile_error(ctx, res)
    kit.stop("run")
    tower("<Esc>", "CpCrtBad", 1, {})

    kit.when_normal(function()
        kit.clear()

        local b = report.builder()
        b.width = console_width() - 1

        b.add()
        b.add(kit.fit({
            " ",
            { " LAUNCH SCRUBBED ", "CpCrtHead" },
            { "  " .. ctx.name, "CpCrtDim" },
        }, b.width))
        b.add()
        heading(b, "COMPILATION FAILED", b.width, "CpCrtBad")
        b.prefix = { " " }
        report.compiler_output(b, ctx, res)
        b.wrap = true
        show_console(b)
    end)
end

-- <leader>iq on a monitor beside the code
function M.terminal()
    if vim.o.columns < 100 then
        vim.cmd("topleft new")
        vim.cmd("resize " .. math.floor(vim.o.lines * 0.45))
    else
        vim.cmd("topleft vnew")
        vim.cmd("vertical resize " .. console_width())
    end

    local win = vim.api.nvim_get_current_win()
    vim.wo[win].winhighlight = GLASS

    return win
end

return M
