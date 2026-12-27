-- Grand Line: the tests are islands on a sea chart. They float in cards over
-- the right side of the code, which keeps its full width, and the results are
-- a captain's log where every problem is told right at its island.
local color = require("config.color")
local config = require("cp.config")
local kit = require("cp.ui.kit")
local pixels = require("config.pixels")
local report = require("cp.report")

local M = {}

local SHIP, TREASURE = "󰻈", "󰜦"

-- ============================================================
-- Look
-- ============================================================

local c = {}

kit.theme("grand_line", function(pick)
    c.gold = pick("#f0bf4c", "#96650a")
    c.red = pick("#f0616d", "#b3202e")
    c.sea = pick("#5fb3e8", "#1f6fa8")
    c.green = pick("#7fd6a0", "#1f7a45")
    c.dim = kit.fg("Comment", "#808080")

    for name, hl in pairs({
        Gold = { fg = c.gold },
        GoldBold = { fg = c.gold, bold = true },
        Red = { fg = c.red, bold = true },
        Green = { fg = c.green, bold = true },
        Water = { fg = c.sea },
        Title = { fg = c.sea, bold = true },
        Dim = { fg = c.dim },
        Story = { fg = c.dim, italic = true },
    }) do
        vim.api.nvim_set_hl(0, "CpSea" .. name, hl)
    end
end)

-- dashed like the edge of a treasure map
local MAP_BORDER = { "╭", "╌", "╮", "╎", "╯", "╌", "╰", "╎" }

-- the crew's route, one stop per test
local ISLANDS = {
    "Foosha Village",
    "Shells Town",
    "Orange Town",
    "Syrup Village",
    "Baratie",
    "Arlong Park",
    "Loguetown",
    "Reverse Mountain",
    "Whisky Peak",
    "Little Garden",
    "Drum Island",
    "Alabasta",
    "Jaya",
    "Skypiea",
    "Water 7",
    "Enies Lobby",
    "Thriller Bark",
    "Sabaody",
    "Marineford",
    "Fish-Man Island",
    "Punk Hazard",
    "Dressrosa",
    "Zou",
    "Whole Cake Island",
    "Wano",
    "Egghead",
    "Elbaph",
}

local function island(n)
    return ISLANDS[(n - 1) % #ISLANDS + 1]
end

-- status -> { mark, highlight, what happened }
local MARKS = {
    AC = { "◉", "CpSeaGreen", "" },
    WA = { "✗", "CpSeaRed", "sailed to the wrong island" },
    RE = { "✗", "CpSeaRed", "shipwrecked" },
    TLE = { "✗", "CpSeaGold", "stuck in the Calm Belt" },
    OLE = { "✗", "CpSeaGold", "sunk by its own cargo" },
    ERR = { "✗", "CpSeaRed", "never left port" },
}

local function clamp(n, low, high)
    return math.max(low, math.min(high, n))
end

local WAVES = "~  ~~   ~ ~~~    ~~  ~   "

-- Four lines of sea chart: ship, route, test numbers, waves.
--     o.count, o.status(n)   the islands
--     o.at                   where the ship is (2.5 = between 2 and 3)
--     o.tide                 moves the waves
local function chart(b, width, o)
    local step = clamp(math.floor((width - 4) / o.count), 4, 9)
    local shown = math.min(o.count, math.max(1, math.floor((width - 4) / step)))
    local first =
        clamp(math.floor(o.at) - math.floor(shown / 2), 1, o.count - shown + 1)
    local last = first + shown - 1
    local left = math.max(0, math.floor((width - shown * step - 1) / 2))

    local ship = clamp(math.floor((o.at - first) * step + 0.5), 0, shown * step)
    local bob = (" "):rep(left + ship)
    b.add({ bob, { SHIP, "CpSeaGoldBold" } })

    local route, numbers = { (" "):rep(left) }, { (" "):rep(left) }

    for n = first, last do
        local r = o.status(n)
        local mark = r and MARKS[r.status]
        local here = n == math.floor(o.at)

        table.insert(route, mark and { mark[1], mark[2] } or {
            here and "◎" or "○",
            here and "CpSeaGold" or "CpSeaDim",
        })
        table.insert(
            route,
            r and r.status == "AC" and { ("━"):rep(step - 1), "CpSeaGreen" }
                or { ("┄"):rep(step - 1), "CpSeaDim" }
        )
        table.insert(numbers, {
            string.format("%-" .. step .. "d", n),
            here and "CpSeaGoldBold" or "CpSeaDim",
        })
    end

    -- more islands past the edge, or the end of the journey
    table.insert(
        route,
        last < o.count and { "›", "CpSeaDim" } or { TREASURE, "CpSeaGold" }
    )
    b.add(route)
    b.add(numbers)

    local waves = WAVES:rep(math.ceil(width / #WAVES) + 1)
    local shift = (o.tide or 0) % #WAVES
    b.add({ { waves:sub(shift + 1, shift + width), "CpSeaWater" } })
end

-- ============================================================
-- Panel and editor: chart, input and expected output as cards
-- ============================================================

local function text_height(buf)
    return vim.api.nvim_buf_line_count(buf)
end

-- shares `room` lines between two texts by how long they are
local function share(room, a, b)
    a, b = math.max(3, a), math.max(3, b)

    if a + b > room then
        a = clamp(
            math.floor(room * a / (a + b) + 0.5),
            1,
            math.max(1, room - 1)
        )
        b = math.max(1, room - a)
    end

    return a, b
end

local function card(row, col, width, height, border, zindex)
    return {
        row = row,
        col = col,
        width = width,
        height = height,
        border = MAP_BORDER,
        number = true,
        zindex = zindex,
        winhl = "FloatBorder:" .. border .. ",LineNr:CpSeaDim",
    }
end

local function stack(row, col, width, bottom, zindex, heights)
    local lines = bottom - row
    local with_chart = lines >= 22
    local head = with_chart and 6 or 0
    local a, b = heights(lines - head - 4)
    local header = nil

    if with_chart then
        header = card(row, col, width, 4, "CpSeaWater", zindex)
        header.number, header.focusable = false, false
    end

    return {
        header = header,
        input = card(row + head, col, width, a, "CpSeaGold", zindex),
        output = card(row + head + a + 2, col, width, b, "CpSeaGreen", zindex),
    }
end

-- as tall as the tests need, below pickers and completion
M.panel = kit.floats(function(_, bufs)
    local width = clamp(math.floor(vim.o.columns * 0.36), 24, 48)
    local col = math.max(0, vim.o.columns - width - 3)

    return stack(1, col, width, vim.o.lines - 1, 30, function(room)
        return share(room, text_height(bufs[1]), text_height(bufs[2]))
    end)
end, true)

-- a page of the logbook in the middle of the screen
M.editor = kit.floats(function()
    local width = math.min(96, vim.o.columns - 6)
    local col = math.floor((vim.o.columns - width - 2) / 2)

    return stack(1, col, width, vim.o.lines - 2, 50, function(room)
        local a = math.max(1, math.ceil(room / 2))

        return a, math.max(1, room - a)
    end)
end)

local function draw(keys)
    return function(view, info)
        local function name(path)
            return vim.fn.fnamemodify(path, ":t")
        end

        local header = view.extras[1]
        local r = info.status(info.test)
        local place = string.format(" Test %d/%d ", info.test, info.count)

        if header then
            local b = report.builder()

            chart(b, vim.api.nvim_win_get_width(header), {
                count = info.count,
                at = info.test,
                status = info.status,
                tide = info.test * 3,
            })
            report.paint(vim.api.nvim_win_get_buf(header), b)

            vim.api.nvim_win_set_config(header, {
                title = {
                    { place, "CpSeaTitle" },
                    { "· " .. island(info.test) .. " ", "CpSeaDim" },
                },
                title_pos = "center",
            })
        end

        vim.api.nvim_win_set_config(view.wins[1], {
            title = {
                { " 󰏗 Input ", "CpSeaGoldBold" },
                {
                    (header and "" or "·" .. place) .. name(info.input) .. " ",
                    "CpSeaDim",
                },
            },
            title_pos = "left",
        })
        vim.api.nvim_win_set_config(view.wins[2], {
            title = {
                { " " .. TREASURE .. " Expected ", "CpSeaGreen" },
                { name(info.output) .. " ", "CpSeaDim" },
                r
                        and {
                            MARKS[r.status][1] .. " " .. report.time(r) .. " ",
                            MARKS[r.status][2],
                        }
                    or { "" },
            },
            title_pos = "left",
            footer = { { keys, "CpSeaDim" } },
            footer_pos = "center",
        })
    end
end

M.panel.draw = draw(" ]t [t  <C-n> new  q close ")
M.editor.draw = draw(
    " <Tab> switch  ]t [t  <C-n> new  <C-s> save  R paste  <C-x> delete  q close "
)

-- ============================================================
-- Runs: the ship sails along the top of the screen
-- ============================================================

local HUD = { row = 0, border = MAP_BORDER, winhl = "FloatBorder:CpSeaWater" }

local function status_of(results)
    return function(n)
        return results[n]
    end
end

local function hud(title, o)
    local cards = require("cp.views").panel.wins[1]
    local room = vim.o.columns
    local width = math.min(50, room - 4)
    local b = report.builder()

    -- next to the cards, if there's room
    if cards and vim.api.nvim_win_is_valid(cards) then
        local col = vim.api.nvim_win_get_position(cards)[2]
        room = col >= width + 4 and col or room
    end

    chart(b, width, o)
    kit.card(
        "run",
        b,
        vim.tbl_extend("error", HUD, {
            width = width,
            col = math.floor((room - width - 2) / 2),
            title = { { " " .. title .. " ", "CpSeaTitle" } },
            title_pos = "center",
        })
    )
end

function M.start(ctx, tests)
    if not ctx.lang.build then
        M.progress(ctx, tests, {})
        return
    end

    -- waiting in the harbour for the compiler
    kit.animate("run", 110, function(frame)
        hud("Raising the sails · " .. ctx.name, {
            count = #tests,
            at = 1,
            status = status_of({}),
            tide = frame,
        })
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
    local n = math.min(#results + 1, #tests)

    hud(string.format("Test %d/%d · %s", n, #tests, island(n)), {
        count = #tests,
        at = n,
        status = status_of(results),
        tide = n * 3,
    })
end

-- ============================================================
-- Results: the captain's log
-- ============================================================

local function log_width()
    if vim.o.columns < 100 then
        return vim.o.columns
    end

    return clamp(math.floor(vim.o.columns * 0.45), 48, 96)
end

-- Opens beside the code, in the place of the cards, which come back when it
-- is closed. Below the code in a narrow window.
local function show_log(b)
    local restore = require("cp.views").suspend_panel()

    report.show(b, function(buf)
        local wide = vim.o.columns >= 100
        local win = vim.api.nvim_open_win(buf, false, {
            split = wide and "right" or "below",
            win = -1,
            width = wide and log_width() or nil,
            height = not wide and math.floor(vim.o.lines * 0.5) or nil,
            style = "minimal",
        })

        vim.wo[win].winfixwidth = wide
        vim.wo[win].fillchars = "eob: "

        return win
    end, restore)
end

local function log_title(b, ctx)
    b.add()
    b.add(
        kit.spread(
            { "  ", { "󰂺 CAPTAIN'S LOG", "CpSeaGoldBold" } },
            { { ctx.name .. "  ", "CpSeaDim" } },
            b.width
        )
    )
    b.add()
end

local function log_results(ctx, results, stats)
    local b = report.builder()
    b.width = log_width() - 1

    log_title(b, ctx)

    -- the ship waits where the journey went wrong first
    local at = #results

    for n = #results, 1, -1 do
        at = results[n].status ~= "AC" and n or at
    end

    chart(b, b.width, {
        count = #results,
        at = at,
        status = status_of(results),
        tide = 0,
    })
    b.add()
    b.add(kit.center(
        kit.fit({
            {
                string.format("%d of %d", stats.passed, #results),
                stats.failed == 0 and "CpSeaGreen" or "CpSeaRed",
            },
            { " islands reached · max ", "CpSeaDim" },
            { report.ms(stats.max), "Normal" },
            { " · total " .. report.ms(stats.total), "CpSeaDim" },
        }, b.width - 2),
        b.width
    ))
    b.add()

    local width = b.width

    for n, r in ipairs(results) do
        local mark = MARKS[r.status]
        local passed = r.status == "AC"

        local time = report.time(r) .. "  "

        b.add(
            kit.spread(
                kit.fit({
                    { "  " .. mark[1], mark[2] },
                    { "  Test " .. n, "CpSeaTitle" },
                    { " · " .. island(n), "CpSeaDim" },
                }, width - #time - 1),
                { { time, passed and "Normal" or mark[2] } },
                width
            )
        )

        -- a passed test is just a stretch of the route
        b.prefix = {
            "  ",
            passed and { "┃", "CpSeaGreen" } or { "┆", mark[2] },
            " ",
        }
        b.width = width - 4

        if not passed then
            b.add(kit.fit({
                { " " .. config.STATUS[r.status][2], mark[2] },
                { "  " .. mark[3], "CpSeaStory" },
            }, b.width))
            b.add()
            report.details(b, r)
        end

        b.add()
        b.prefix, b.width = {}, width
    end

    b.add({
        "  ",
        { TREASURE, stats.failed == 0 and "CpSeaGold" or "CpSeaDim" },
        {
            stats.failed == 0 and "  Laugh Tale, you made it!"
                or "  Laugh Tale is still out there",
            stats.failed == 0 and "CpSeaGoldBold" or "CpSeaStory",
        },
    })

    show_log(b)
end

local function commas(n)
    local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()

    return (s:gsub("^,", ""))
end

-- All passed: the ship sails to the treasure, past a porthole with today's
-- sky when there is room for it
local function land_ho(results, stats)
    local text = pixels.text("LAND HO!")
    local side = math.min(#text[1], vim.o.columns - 2)
    local letters = { { { "LAND HO!", "CpSeaGoldBold" } } }

    if side == #text[1] then
        letters = pixels.draw(text, function(_, y)
            return color.blend(c.red, c.gold, (y - 1) / 5)
        end)
    end

    local picture = vim.o.columns >= side + 40
            and vim.o.lines >= 20
            and require("onepiece.art").picture("Porthole", 28)
        or nil
    local captain = require("onepiece.log")
    local frames = 26

    kit.toast(
        "land_ho",
        4200,
        {
            border = MAP_BORDER,
            winhl = "FloatBorder:CpSeaGold",
        },
        frames,
        function(frame)
            local sailed = math.min(1, (frame - 1) / (frames - 4))
            local at = 1 + sailed * #results
            local right = report.builder()

            for _, row in ipairs(letters) do
                right.add(row)
            end

            right.add()
            chart(right, side, {
                count = #results,
                at = at,
                -- islands light up as the ship passes them
                status = function(n)
                    return n <= at and results[n] or nil
                end,
                tide = frame,
            })
            right.add()
            right.add(kit.fit({
                {
                    #results == 1 and "The island is reached"
                        or "All " .. #results .. " islands reached",
                    "CpSeaGreen",
                },
                { " · max " .. report.ms(stats.max), "CpSeaDim" },
            }, side + 2))
            right.add({
                { "Captain " .. captain.captain(), "CpSeaDim" },
                { "  \u{f0813} " .. commas(captain.bounty()), "CpSeaGold" },
            })

            if not picture then
                return right
            end

            -- the text next to the picture, centered on it
            local b = report.builder()
            local marks = {}

            for _, m in ipairs(right.marks) do
                marks[m[1] + 1] = marks[m[1] + 1] or {}
                table.insert(marks[m[1] + 1], m)
            end

            local top = math.floor((#picture - #right.lines) / 2)

            for y, row in ipairs(picture) do
                local line = right.lines[y - top] or ""
                local from = #table.concat(vim.tbl_map(function(chunk)
                    return chunk[1]
                end, row)) + 5

                b.add(
                    vim.iter({ { "  " }, row, { "   " .. line .. "  " } })
                        :flatten(1)
                        :totable()
                )

                for _, m in ipairs(marks[y - top] or {}) do
                    table.insert(b.marks, {
                        #b.lines - 1,
                        from + m[2],
                        from + m[3],
                        m[4],
                    })
                end
            end

            return b
        end
    )
end

local function generated(ctx, results)
    local last = results[#results]

    if last.status ~= "AC" then
        log_results(ctx, results, report.stats(results))
        return
    end

    kit.toast("generated", 2500, vim.tbl_extend("error", HUD, {}), 1, function()
        local b = report.builder()

        b.add(kit.fit({
            { " " .. TREASURE .. " ", "CpSeaGold" },
            { string.format("%d outputs ", #results), "CpSeaTitle" },
            {
                "· max " .. report.ms(report.stats(results).max) .. " ",
                "CpSeaDim",
            },
            { "· stowed below deck ", "CpSeaStory" },
        }, vim.o.columns - 2))

        return b
    end)
end

function M.finish(ctx, results, kind)
    local stats = report.stats(results)

    -- only seen while you're typing, see kit.when_normal()
    hud(
        string.format(
            "%d of %d islands reached · <Esc> for the log",
            stats.passed,
            #results
        ),
        { count = #results, at = #results, status = status_of(results) }
    )

    kit.when_normal(function()
        kit.clear()

        if kind == "generate" then
            generated(ctx, results)
        elseif kind == "check" and stats.failed == 0 then
            land_ho(results, stats)
        else
            log_results(ctx, results, stats)
        end
    end)
end

function M.compile_error(ctx, res)
    kit.when_normal(function()
        kit.clear()

        local b = report.builder()
        b.width = log_width() - 1

        log_title(b, ctx)
        b.add(kit.fit({
            { "  ✗ COMPILATION FAILED", "CpSeaRed" },
            { "  stuck in the harbour", "CpSeaStory" },
        }, b.width))
        b.add()
        b.prefix = { "  " }
        report.compiler_output(b, ctx, res)
        b.wrap = true
        show_log(b)
    end)
end

-- <leader>iq beside the code
function M.terminal()
    if vim.o.columns < 100 then
        vim.cmd("botright new")
        vim.cmd("resize " .. math.floor(vim.o.lines * 0.45))
    else
        vim.cmd("botright vnew")
        vim.cmd("vertical resize " .. log_width())
    end

    return vim.api.nvim_get_current_win()
end

return M
