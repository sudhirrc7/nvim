-- The Daily Compile: the tests are news, on real paper. The panel is the part
-- above the fold, runs come in over the wire, and the results are the front
-- page, with a headline about what went wrong.
local config = require("cp.config")
local kit = require("cp.ui.kit")
local print_shop = require("cp.ui.print")
local report = require("cp.report")
local util = require("config.util")

local M = {}

-- ============================================================
-- Look: ink on newsprint, whatever the colorscheme
-- ============================================================

local PAPER = kit.skin("CpNews", {
    bg = "#e4dac2",
    fg = "#26211b",
    dim = "#6f6452",
    faint = "#b9ac90",
    line = "#dacfb4",
    select = "#c9ba95",
    good = "#2c5f34",
    bad = "#a3231c",
    warn = "#8a5a00",
})

kit.theme("CpNewsStory", function()
    vim.api.nvim_set_hl(
        0,
        "CpNewsStory",
        { fg = "#4a4237", bg = "#e4dac2", italic = true }
    )
end)

-- status -> { highlight, desk, caption, how the duck is doing }
local DESKS = {
    WA = {
        "CpNewsBad",
        "Fact-Checking",
        "The Duck, looking the other way.",
        { mirror = true },
    },
    RE = {
        "CpNewsBad",
        "Crime & Crashes",
        "The Duck, shortly after the crash.",
        { flip = true },
    },
    TLE = {
        "CpNewsWarn",
        "Slow News",
        "The Duck, still waiting.",
        { sink = 0.75 },
    },
    OLE = {
        "CpNewsWarn",
        "Noise Complaints",
        "The Duck, asking for some quiet.",
        { sink = 0.4 },
    },
    ERR = {
        "CpNewsBad",
        "Missing Programs",
        "The Duck, on an empty launch day.",
        { mirror = true },
    },
}

local ADS = {
    "LOST: one semicolon. Last seen at the end of line 17. Reward.",
    "FOR SALE: O(n²) solution, barely fits, sold as seen.",
    "WANTED: edge cases, dead or alive. Ask for n = 0.",
    "RUBBER DUCK: listens well, never interrupts. By the hour.",
    "FOUND: an int where a long long should have been.",
    "TO LET: array of size n. Tenant keeps asking for index n.",
    "LESSONS: binary search. Half price, then half of that.",
    "SWAP: my greedy for your proof that it works.",
    "MISSING: base case. The family has been calling and calling.",
    "MOVING SALE: everything must go, using std::move.",
    "TUTOR for dynamic programming. You may have met them before.",
    "HELP WANTED: off-by-one counter. Two positions, or three.",
}

-- every run that makes the paper is an edition
local function next_edition()
    local n = (tonumber(util.read_state("cp_edition") or "") or 0) + 1
    util.write_state("cp_edition", tostring(n))

    return n
end

local edition = nil

local function name(path)
    return vim.fn.fnamemodify(path, ":t")
end

local function shorten(s, width)
    s = vim.trim(s)

    return kit.width(s) <= width and s
        or vim.fn.strcharpart(s, 0, width - 1) .. "…"
end

-- ============================================================
-- Typesetting
-- ============================================================

local function rule(b, ch, hl)
    b.add({ { ch:rep(b.width), hl or "CpNewsBase" } })
end

-- a paragraph of `chunks`, wrapped
local function paragraph(b, chunks)
    local text = report.builder()
    text.add(chunks)
    kit.columns(b, { { kit.wrap(text, b.width), b.width } })
end

local function plural(n, word)
    return n .. " " .. word .. (n == 1 and "" or "s")
end

-- a line below a headline
local function deck(b, text)
    if kit.width(text) > b.width then
        paragraph(b, { { text, "CpNewsStory" } })
    else
        b.add(kit.center({ { text, "CpNewsStory" } }, b.width))
    end
end

-- `text` in the headline font, on two lines if it needs them, or in plain
-- capitals if that doesn't fit either
local function headline(b, text, hl, room)
    local function set(s)
        local lines = print_shop.big(s)

        return lines and kit.width(lines[1]) <= b.width and lines or nil
    end

    local parts = { set(text) }

    if #parts == 0 and (room or 2) > 1 then
        -- the most even split
        local best = nil

        for at in text:gmatch("() ") do
            local uneven = math.abs(#text - 2 * at)

            if not best or uneven < best[1] then
                best = { uneven, at }
            end
        end

        if best then
            local first = set(text:sub(1, best[2] - 1))
            local second = set(text:sub(best[2] + 1))
            parts = first and second and { first, second } or {}
        end
    end

    if #parts == 0 then
        paragraph(b, { { text, hl } })
        return
    end

    for _, lines in ipairs(parts) do
        for _, line in ipairs(lines) do
            b.add(kit.center({ { line, hl } }, b.width))
        end
    end
end

-- The name of the paper with the date below. `ears` are the two small texts
-- next to it.
local function masthead(b, ears, price)
    local title = nil

    for _, text in ipairs({ "THE DAILY COMPILE", "DAILY COMPILE" }) do
        local lines = print_shop.big(text)

        if not title and lines and kit.width(lines[1]) <= b.width then
            title = lines
        end
    end

    if title then
        local side = math.floor((b.width - kit.width(title[1])) / 2) - 2

        for y, line in ipairs(title) do
            local left = side >= 16 and ears and ears[1][y] or ""
            local right = side >= 16 and ears and ears[2][y] or ""
            local half = math.floor((b.width - kit.width(line)) / 2)

            b.add(kit.spread({
                { left, "CpNewsStory" },
                (" "):rep(half - kit.width(left)),
                { line, "CpNewsBase" },
            }, { { right, "CpNewsStory" } }, b.width))
        end
    else
        b.add(kit.center({ { "THE DAILY COMPILE", "CpNewsBold" } }, b.width))
    end

    rule(b, "━")

    local left = { { "No. " .. (edition or 1), "CpNewsBase" } }
    local right = { { b.width >= 40 and price or "", "CpNewsBase" } }
    local date = os.date("%A, %B ")
        .. tonumber(os.date("%d"))
        .. os.date(", %Y")
    local middle = b.width - kit.row_width(left) - kit.row_width(right)

    if kit.width(date) + 4 > middle then
        date = os.date("%b ") .. tonumber(os.date("%d"))
    end

    local before = math.floor((b.width - kit.width(date)) / 2)
    table.insert(left, (" "):rep(before - kit.row_width(left)))
    table.insert(left, { date, "CpNewsBase" })
    b.add(kit.spread(left, right, b.width))
    rule(b, "─")
end

-- ============================================================
-- Reporting
-- ============================================================

-- the first line that is wrong, and the words that differ in it
local function mistake(r)
    for i = 1, math.max(#r.expected, #r.actual) do
        local want, got = r.expected[i], r.actual[i]

        if want ~= got then
            local a, b =
                vim.split(want or "", "%s+"), vim.split(got or "", "%s+")

            for j = 1, math.max(#a, #b) do
                if a[j] ~= b[j] then
                    return i, a[j], b[j]
                end
            end

            return i
        end
    end
end

local function story_headline(r, n)
    if r.status == "WA" then
        local _, want, got = mistake(r)

        if #r.actual == 0 then
            return "PROGRAM DECLINES TO COMMENT"
        elseif
            want
            and got
            and want ~= ""
            and got ~= ""
            and #want + #got <= 20
            and print_shop.big(want .. got)
        then
            return ("IT WAS %s, NOT %s"):format(want:upper(), got:upper())
        end

        return "WRONG ANSWER SHOCKS TEST " .. n
    elseif r.status == "RE" then
        return ({
            [6] = "TEST " .. n .. " ENDS IN ABORT",
            [8] = "DIVIDED OVER ZERO",
            [10] = "WRONG BUS IN TEST " .. n,
            [11] = "SEGFAULT ROCKS TEST " .. n,
        })[r.signal] or ("TEST " .. n .. " CRASHES")
    elseif r.status == "TLE" then
        return "TEST " .. n .. " STILL RUNNING"
    elseif r.status == "OLE" then
        return "PROGRAM WON'T STOP TALKING"
    end

    return "PROGRAM NEVER SHOWS UP"
end

-- the first lines of an article, as chunks
local function lead(r)
    if r.status == "WA" then
        local line, want = mistake(r)

        if #r.actual == 0 then
            return {
                "Asked for its answer, the program ",
                { "printed nothing", "CpNewsBad" },
                " and left.",
            }
        elseif r.actual[line] == nil then
            return {
                "The program stopped before line " .. line .. ", where ",
                {
                    "“" .. shorten(r.expected[line], 40) .. "”",
                    "CpNewsGood",
                },
                " was due.",
            }
        elseif r.expected[line] == nil then
            return {
                "Nobody asked for line " .. line .. ", yet there it was: ",
                { "“" .. shorten(r.actual[line], 40) .. "”", "CpNewsBad" },
                ".",
            }
        end

        return {
            "Line " .. line .. " claimed ",
            { "“" .. shorten(r.actual[line], 40) .. "”", "CpNewsBad" },
            ". The record says ",
            { "“" .. shorten(r.expected[line], 40) .. "”", "CpNewsGood" },
            want and "." or ", and the spaces matter.",
        }
    elseif r.status == "RE" then
        return {
            "All was quiet for "
                .. report.ms(r.time)
                .. ". Then the program went down. Its last words are below.",
        }
    elseif r.status == "TLE" then
        return {
            "It was given "
                .. plural(config.TIMEOUT, "second")
                .. ". It wanted more. Residents suspect a loop.",
        }
    elseif r.status == "OLE" then
        return {
            "Neighbors reported output at all hours. It had to be cut off.",
        }
    end

    return { "The stage was set and the input was ready. Nobody came." }
end

local function article(r, n, width)
    local b = report.builder()
    local desk = DESKS[r.status]
    b.width = width

    paragraph(b, {
        { "TEST " .. n .. ": ", "CpNewsBold" },
        { config.STATUS[r.status][2], desk[1] },
    })
    paragraph(b, {
        {
            "By our " .. desk[2] .. " desk · " .. name(r.test.input),
            "CpNewsStory",
        },
    })
    b.add()
    paragraph(b, lead(r))
    b.add()

    local details = report.builder()
    details.width = width
    report.details(details, r)
    kit.columns(b, { { kit.wrap(details, width), width } })
    b.add()

    return b
end

local function photo(b, caption, o, height)
    local width = b.width - 2

    height = math.min(height or 10, math.floor(width / 2.4))
    b.add({ { "┌" .. ("─"):rep(width) .. "┐", "CpNewsDim" } })

    for _, row in ipairs(print_shop.duck(width, height, "CpNewsBase", o)) do
        local line = { { "│", "CpNewsDim" } }
        vim.list_extend(line, row)
        table.insert(line, { "│", "CpNewsDim" })
        b.add(line)
    end

    b.add({ { "└" .. ("─"):rep(width) .. "┘", "CpNewsDim" } })
    paragraph(b, { { caption, "CpNewsStory" } })
end

local function section(b, title)
    b.add({
        { title .. " ", "CpNewsBold" },
        {
            ("─"):rep(math.max(0, b.width - kit.width(title) - 1)),
            "CpNewsBase",
        },
    })
end

local function weather(stats, total)
    local part = stats.passed / total

    return part == 1 and "Clear skies"
        or part >= 0.5 and "Scattered bugs"
        or part > 0 and "Heavy bugs"
        or "Hurricane"
end

-- for narrow columns
local SHORT = {
    AC = "passed",
    WA = "wrong answer",
    RE = "runtime error",
    TLE = "time limit",
    OLE = "output limit",
    ERR = "didn't start",
}

local function box_scores(b, results)
    section(b, "BOX SCORES")

    for n, r in ipairs(results) do
        local status = config.STATUS[r.status]
        local good = r.status == "AC"

        b.add(
            kit.spread(
                kit.fit({
                    { string.format("%2d ", n), "CpNewsDim" },
                    {
                        status[1] .. " ",
                        good and "CpNewsGood" or DESKS[r.status][1],
                    },
                    { SHORT[r.status], "CpNewsBase" },
                }, b.width - #report.time(r) - 1),
                { { report.time(r), "CpNewsBase" } },
                b.width
            )
        )
    end
end

local function classifieds(b, count)
    section(b, "CLASSIFIEDS")

    for i = 0, count - 1 do
        paragraph(b, {
            { ADS[((edition or 1) * 5 + i * 7) % #ADS + 1], "CpNewsStory" },
        })
        b.add()
    end
end

-- ============================================================
-- The front page
-- ============================================================

local EARS = {
    { "“All the bugs", " that are fit", " to print”" },
    { "LATE EDITION", "Final results,", "weather inside" },
}

local function page_width()
    -- up to the edges rather than with a sliver of code on both sides
    return vim.o.columns <= 128 and vim.o.columns - 4 or 116
end

local MARGIN = 3

local open_page = kit.screen({
    border = { " ", " ", " ", " ", " ", " ", " ", " " },
    winhl = PAPER,
    margin = MARGIN,
    footer = {
        { " q close · <leader>iR print the next edition ", "CpNewsDim" },
    },
})

local function new_page()
    local b = report.builder()
    b.width = page_width()
    b.prefix = { " " }

    return b
end

-- a sheet of paper is as long as it is, even if there isn't much news
local function show_page(b)
    while #b.lines < vim.o.lines - MARGIN do
        b.add()
    end

    report.show(b, open_page)
end

local GAP = { " │ ", "CpNewsFaint" }

-- Puts articles and the sidebar into as many columns as fit
local function lay_out(b, articles, sidebar)
    local width = b.width

    if width < 62 then
        for _, write in ipairs(articles) do
            kit.columns(b, { { write(width), width } })
        end

        kit.columns(b, { { sidebar(width), width } })
        return
    end

    local side = width >= 96 and 32 or 26
    local room = width - side - 3
    local count = width >= 96 and #articles > 1 and 2 or 1
    local each = math.floor((room - (count - 1) * 3) / count)
    local columns = {}

    for i = 1, count do
        columns[i] = { report.builder(), each }
    end

    for _, write in ipairs(articles) do
        local shortest = columns[1]

        for _, column in ipairs(columns) do
            if #column[1].lines < #shortest[1].lines then
                shortest = column
            end
        end

        kit.columns(shortest[1], { { write(each), each } })
    end

    -- the last article column takes what rounding left over
    columns[count][2] = room - (count - 1) * (each + 3)
    table.insert(columns, { sidebar(side), side })
    kit.columns(b, columns, GAP)
end

local function front_page(ctx, results, stats)
    local b = new_page()
    local first, first_n = nil, nil

    for n = #results, 1, -1 do
        if results[n].status ~= "AC" then
            first, first_n = results[n], n
        end
    end

    masthead(b, EARS, "Price: " .. report.ms(stats.max))
    b.add()

    if first then
        headline(b, story_headline(first, first_n), "CpNewsBase")

        if stats.failed > 1 then
            deck(
                b,
                string.format(
                    "%d of %d tests fail, reports from the scene",
                    stats.failed,
                    #results
                )
            )
        elseif stats.passed == 0 then
            deck(b, "The only test fails")
        else
            deck(
                b,
                "One test fails, " .. plural(stats.passed, "other") .. " fine"
            )
        end
    else
        headline(
            b,
            #results == 1 and "TEST PASSES"
                or "ALL " .. #results .. " TESTS PASS",
            "CpNewsBase"
        )
        deck(b, ctx.name .. " gets everything right")
    end

    rule(b, "─", "CpNewsFaint")

    local articles = {}

    for n, r in ipairs(results) do
        if r.status ~= "AC" then
            table.insert(articles, function(width)
                return article(r, n, width)
            end)
        end
    end

    if not first then
        table.insert(articles, function(width)
            local a = report.builder()
            a.width = width
            photo(a, "The Duck, who knew all along.", {}, 13)

            return a
        end)
    end

    lay_out(b, articles, function(width)
        local a = report.builder()
        a.width = width
        box_scores(a, results)
        a.add()

        local sky, low = weather(stats, #results), math.huge

        for _, r in ipairs(results) do
            low = math.min(low, r.time)
        end

        section(a, "WEATHER")
        paragraph(a, { { sky .. ".", "CpNewsBold" } })
        paragraph(a, {
            "High "
                .. report.ms(stats.max)
                .. ", low "
                .. report.ms(low)
                .. ".",
        })
        a.add()

        if first then
            local desk = DESKS[first.status]
            photo(a, desk[3], desk[4])
            a.add()
        end

        classifieds(a, first and 2 or 3)

        return a
    end)

    show_page(b)
end

-- ============================================================
-- Panel: above the fold. Question | answer | in this issue
-- ============================================================

M.panel = kit.dock({
    split = "above",
    list = "right",
    list_width = 28,
    list_title = "%#CpNewsHead# IN THIS ISSUE %*",
    winhl = PAPER,
})

function M.panel.draw(view, info)
    vim.wo[view.wins[1]].winbar = string.format(
        "%%#CpNewsHead# TEST %d/%d · THE QUESTION %%#CpNewsStory# %s",
        info.test,
        info.count,
        name(info.input)
    )
    vim.wo[view.wins[2]].winbar = string.format(
        "%%#CpNewsHead# THE ANSWER %%#CpNewsStory# %s %%=%%<]t [t  <C-n> new ",
        name(info.output)
    )

    local list = view.extras[1]

    if not list then
        return
    end

    local b = report.builder()
    b.width = vim.api.nvim_win_get_width(list) - 1

    for n = 1, info.count do
        local r = info.status(n)
        local here = n == info.test
        local label = here and "CpNewsBold" or "CpNewsBase"

        b.add(kit.spread({
            { here and "▶ " or "  ", "CpNewsBold" },
            { "Test " .. n .. " ", label },
            { ("."):rep(b.width - 20 - #tostring(n)) .. " ", "CpNewsFaint" },
            r
                    and {
                        config.STATUS[r.status][1],
                        r.status == "AC" and "CpNewsGood" or DESKS[r.status][1],
                    }
                or { "·", "CpNewsDim" },
        }, { { r and report.time(r) or "", "CpNewsDim" } }, b.width))
    end

    b.add({ { "  Your test here", "CpNewsStory" } })
    report.paint(vim.api.nvim_win_get_buf(list), b)
    pcall(vim.api.nvim_win_set_cursor, list, { info.test, 0 })
end

-- ============================================================
-- Editor: a whole page with two columns
-- ============================================================

-- width, height and position of the page, and the lines its masthead takes
local function sheet()
    local width = vim.o.columns <= 136 and vim.o.columns or 124
    local height = math.min(vim.o.lines - 2, 46)
    local head = height >= 18 and 10 or height >= 10 and 4 or 2

    return {
        width = width,
        height = height,
        row = math.floor((vim.o.lines - 1 - height) / 2),
        col = math.floor((vim.o.columns - width) / 2),
        head = head,
        column = math.floor((width - 7) / 2),
    }
end

M.editor = kit.floats(function()
    local s = sheet()

    local function column(col)
        return {
            row = s.row + s.head,
            col = col,
            width = s.column,
            height = math.max(1, s.height - s.head - 2),
            border = "none",
            number = true,
            zindex = 50,
            winhl = PAPER,
        }
    end

    return {
        header = {
            row = s.row,
            col = s.col,
            width = s.width,
            height = s.height,
            border = "none",
            focusable = false,
            zindex = 49,
            winhl = PAPER,
        },
        input = column(s.col + 2),
        output = column(s.col + s.width - 2 - s.column),
    }
end)

function M.editor.draw(view, info)
    local s = sheet()
    local page = report.builder()
    local r = info.status(info.test)
    page.width = s.width - 4
    page.prefix = { "  " }

    if s.head >= 10 then
        page.add()
        masthead(page, EARS, name(info.input))
        page.add()
    elseif s.head >= 4 then
        page.add(
            kit.center({ { "THE DAILY COMPILE", "CpNewsBold" } }, page.width)
        )
        rule(page, "━")
    end

    local gap = page.width - 2 * s.column
    local titles = {
        { report.builder(), s.column },
        { report.builder(), s.column },
    }
    titles[1][1].add({
        {
            string.format(
                " TEST %d/%d · THE QUESTION ",
                info.test,
                info.count
            ),
            "CpNewsHead",
        },
    })
    titles[2][1].add(kit.fit({
        { " THE ANSWER ", "CpNewsHead" },
        { "  " .. name(info.output), "CpNewsStory" },
        r and {
            "  " .. config.STATUS[r.status][2]:lower(),
            r.status == "AC" and "CpNewsGood" or DESKS[r.status][1],
        } or "",
    }, s.column))

    local bar = {
        (" "):rep(math.floor(gap / 2)) .. "│" .. (" "):rep(
            gap - math.floor(gap / 2) - 1
        ),
        "CpNewsFaint",
    }
    kit.columns(page, titles, bar)

    while #page.lines < s.height - 1 do
        kit.columns(page, {
            { { lines = { "" }, marks = {} }, s.column },
            { { lines = { "" }, marks = {} }, s.column },
        }, bar)
    end

    page.add(kit.center(
        kit.fit({
            { "<Tab> switch · ]t [t · <C-n> new · <C-s> save", "CpNewsDim" },
            { " · R paste · <C-x> delete · q close", "CpNewsDim" },
        }, page.width),
        page.width
    ))
    report.paint(vim.api.nvim_win_get_buf(view.extras[1]), page)
end

-- ============================================================
-- Runs: news over the wire, on a strip above the statusline
-- ============================================================

local function strip(label, chunks, hl)
    local b = report.builder()
    local row = { { " " .. label .. " ", hl or "CpNewsHead" }, " " }

    b.add(kit.fit(vim.list_extend(row, chunks), vim.o.columns))
    kit.card("run", b, {
        row = -1,
        col = 0,
        width = vim.o.columns,
        height = 1,
        border = "none",
        winhl = PAPER,
    })
end

local WIRE = " %s has gone to the compiler · Sources close to the linker "
    .. "expect no problems · The Duck was seen pacing outside the building · "
    .. "Templates deny being the reason for the delay ·"

function M.start(ctx, tests)
    if not ctx.lang.build then
        M.progress(ctx, tests, {})
        return
    end

    local text = WIRE:format(ctx.name)
    local length = vim.fn.strchars(text)
    text = text:rep(math.ceil(vim.o.columns / length) + 1)

    kit.animate("run", 70, function(frame)
        strip("COMPILING", {
            {
                vim.fn.strcharpart(
                    text,
                    frame % length,
                    math.max(1, vim.o.columns - 13)
                ),
                "CpNewsBase",
            },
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

-- " 1 ✓  2 ✗  3 …" for the last tests that fit
local function bulletin(tests, results)
    local fits = math.max(1, math.floor((vim.o.columns - 40) / 6))
    local row = {}

    for n = math.max(1, #results - fits + 1), #results do
        local r = results[n]

        table.insert(row, { n .. " ", "CpNewsDim" })
        table.insert(row, {
            config.STATUS[r.status][1] .. "  ",
            r.status == "AC" and "CpNewsGood" or DESKS[r.status][1],
        })
    end

    if #results < #tests then
        table.insert(row, {
            "Test " .. #results + 1 .. " is being questioned",
            "CpNewsStory",
        })
    end

    return row
end

function M.progress(_, tests, results)
    strip("LIVE", bulletin(tests, results))
end

-- ============================================================
-- All passed: the extra edition comes spinning in, like in the movies
-- ============================================================

local SPIN = 15

-- a page too small to read
local function thumbnail(width, height, frame)
    local b = report.builder()

    for y = 1, height do
        local row = {}

        if y == 1 or height > 6 and (y == 3 or y == 4) then
            row = {
                " ",
                {
                    (y == 1 and "━" or "█"):rep(math.max(0, width - 2)),
                    "CpNewsBase",
                },
            }
        elseif y > 5 or height <= 6 then
            local x = 1

            while x < width - 1 do
                local word =
                    math.min((x * 7 + y * 13 + frame) % 6 + 2, width - 1 - x)
                table.insert(row, { " " .. ("─"):rep(word), "CpNewsFaint" })
                x = x + word + 1
            end
        end

        b.add(row)
    end

    return b
end

local function extra(ctx, results, stats)
    local width = math.min(86, vim.o.columns - 6)
    local page = report.builder()
    page.width = width - 4
    page.prefix = { "  " }

    page.add()
    headline(page, "EXTRA! EXTRA!", "CpNewsBad", 1)
    rule(page, "━")
    page.add(
        kit.spread(
            {
                {
                    (page.width >= 32 and "The Daily Compile · " or "")
                        .. "No. "
                        .. edition,
                    "CpNewsStory",
                },
            },
            { { page.width >= 40 and os.date("%H:%M") or "", "CpNewsStory" } },
            page.width
        )
    )
    rule(page, "─")
    headline(
        page,
        #results == 1 and "TEST PASSES!" or "ALL " .. #results .. " TESTS PASS!",
        "CpNewsBase"
    )

    local story = {
        { ctx.name .. " gets everything right", "CpNewsBold" },
        {
            "The slowest test took "
                .. report.ms(stats.max)
                .. ", all of them "
                .. report.ms(stats.total)
                .. ". Asked for a comment, the Duck said nothing, as usual.",
            "CpNewsBase",
        },
    }

    local function tell(w)
        local text = report.builder()
        text.width = w

        for _, chunk in ipairs(story) do
            paragraph(text, { chunk })
            text.add()
        end

        text.add({ { "ADVERTISEMENT", "CpNewsDim" } })
        paragraph(text, { { ADS[edition % #ADS + 1], "CpNewsStory" } })

        return text
    end

    page.add()

    if page.width >= 60 and vim.o.lines >= 28 then
        local side = 32
        local picture = report.builder()
        picture.width = side
        photo(picture, "The Duck, who knew all along.", {}, 11)
        kit.columns(page, {
            { picture, side },
            { tell(page.width - side - 3), page.width - side - 3 },
        }, { "   " })
    else
        kit.columns(page, { { tell(page.width), page.width } })
    end

    page.add()

    local height = math.min(#page.lines, vim.o.lines - 2)

    -- size of the page while it spins closer
    local function size(frame)
        local t = math.min(1, frame / SPIN)
        local turn = math.abs(math.cos((1 - t) * 3 * math.pi))

        return math.max(2, math.floor(width * t * math.max(0.12, turn))),
            math.max(1, math.floor(height * t))
    end

    kit.toast(
        "extra",
        5200,
        function(frame)
            local w, h = size(frame)

            return { width = w, height = h, border = "none", winhl = PAPER }
        end,
        SPIN,
        function(frame)
            if frame < SPIN then
                local w, h = size(frame)

                return thumbnail(w, h, frame)
            end

            return page
        end
    )
end

local function generated(ctx, results)
    local last = results[#results]
    local stats = report.stats(results)

    if last.status ~= "AC" then
        front_page(ctx, results, stats)
        return
    end

    kit.toast(
        "reprint",
        2800,
        {
            row = -1,
            col = 0,
            width = vim.o.columns,
            height = 1,
            border = "none",
            winhl = PAPER,
        },
        1,
        function()
            local b = report.builder()

            b.add(kit.fit({
                { " REPRINT ", "CpNewsHead" },
                {
                    " " .. plural(#results, "expected output") .. " rewritten",
                    "CpNewsBase",
                },
                { " · max " .. report.ms(stats.max), "CpNewsStory" },
            }, vim.o.columns))

            return b
        end
    )
end

function M.finish(ctx, results, kind)
    local stats = report.stats(results)

    -- only seen while you're typing, see kit.when_normal()
    local wire = bulletin(results, results)
    table.insert(wire, { "<Esc> to read all about it", "CpNewsStory" })
    strip(string.format("%d/%d PASS", stats.passed, #results), wire)

    kit.when_normal(function()
        kit.clear()
        edition = next_edition()

        if kind == "generate" then
            generated(ctx, results)
        elseif kind == "check" and stats.failed == 0 then
            extra(ctx, results, stats)
        else
            front_page(ctx, results, stats)
        end
    end)
end

function M.compile_error(ctx, res)
    kit.stop("run")
    strip("STOP THE PRESSES", { { "<Esc> to read why", "CpNewsStory" } })

    kit.when_normal(function()
        kit.clear()
        edition = next_edition()

        local b = new_page()
        masthead(b, EARS, "Price: a semicolon")
        b.add()
        headline(b, "STOP THE PRESSES!", "CpNewsBad")
        deck(b, ctx.name .. " doesn't compile")
        rule(b, "─", "CpNewsFaint")

        lay_out(b, {
            function(width)
                local a = report.builder()
                a.width = width
                paragraph(a, { { "COMPILATION FAILED", "CpNewsBad" } })
                paragraph(
                    a,
                    { { "In the compiler's own words", "CpNewsStory" } }
                )
                a.add()

                local words = report.builder()
                words.width = width
                report.compiler_output(words, ctx, res)
                kit.columns(a, { { kit.wrap(words, width), width } })

                return a
            end,
        }, function(width)
            local a = report.builder()
            a.width = width
            photo(a, "The Duck, upon reading the first error.", { flip = true })
            a.add()
            classifieds(a, 1)

            return a
        end)

        show_page(b)
    end)
end

-- <leader>iq, printed at the top of the page
function M.terminal()
    vim.cmd("topleft new")
    vim.cmd("resize " .. math.max(10, math.floor(vim.o.lines * 0.4)))

    local win = vim.api.nvim_get_current_win()
    vim.wo[win].winhighlight = PAPER

    return win
end

return M
