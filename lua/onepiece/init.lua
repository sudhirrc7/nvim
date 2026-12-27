-- One Piece dashboard, rendered through Snacks (see plugins/snacks.lua).
--
-- Snacks calls sections() again whenever the window changes size, so the
-- layout is picked from the real number of columns and rows each time:
-- three panes, two panes or one, then blocks shrink or drop out (see the
-- SHRINK lists) until everything fits without scrolling.
local art = require("onepiece.art")
local log = require("onepiece.log")

local M = {}

M.week_start = 1 -- 1 = Sunday, 2 = Monday

local CAL_WIDTH, CAL_HEIGHT = 28, 10
local GAP = 4
local strwidth = vim.api.nvim_strwidth

-- ============================================================
-- ROW HELPERS (a row is a list of { text, hl = group })
-- ============================================================

local function width_of(row)
    local width = 0
    for _, chunk in ipairs(row) do
        width = width + strwidth(chunk[1])
    end
    return width
end

-- cuts `s` with "…" to at most `width` cells
local function cut(s, width)
    if strwidth(s) <= width then
        return s
    end
    if width < 1 then
        return ""
    end
    local n = vim.fn.strchars(s)
    while n > 0 and strwidth(vim.fn.strcharpart(s, 0, n)) > width - 1 do
        n = n - 1
    end
    return vim.fn.strcharpart(s, 0, n) .. "…"
end

local function center(row, width)
    local pad = math.floor((width - width_of(row)) / 2)
    return pad > 0 and vim.list_extend({ { (" "):rep(pad) } }, row) or row
end

-- `left` and `right` pushed to the edges; `right` is dropped if they collide
local function spread(left, right, width)
    local free = width - width_of(left) - width_of(right)
    local row = vim.list_extend({}, left)
    if free < 1 then
        free = width - width_of(left)
        right = {}
    end
    row[#row + 1] = { (" "):rep(math.max(0, free)) }
    return vim.list_extend(row, right)
end

-- A row as a Snacks item. Snacks formats every chunk on its own, which adds
-- up with hundreds of pixels, so it gets the line as one string and the
-- colors are added by highlight() afterwards.
local function item(row, extra)
    local texts, marks, col = {}, {}, 0
    for i, chunk in ipairs(row) do
        texts[i] = chunk[1]
        local stop = col + #chunk[1]
        if chunk.hl and stop > col then
            marks[#marks + 1] = { col, stop, chunk.hl }
        end
        col = stop
    end
    local ret = extra or {}
    ret.text, ret.marks = { { table.concat(texts) } }, marks
    return ret
end

local ns = vim.api.nvim_create_namespace("onepiece")

local function highlight(self)
    vim.api.nvim_buf_clear_namespace(self.buf, ns, 0, -1)
    for _, it in ipairs(self.items) do
        local pos = it._
        for _, mark in ipairs(pos and it.marks or {}) do
            vim.api.nvim_buf_set_extmark(
                self.buf,
                ns,
                pos.row - 1,
                pos.col + 1 + mark[1],
                { end_col = pos.col + 1 + mark[2], hl_group = mark[3] }
            )
        end
    end
end

local function heading(icon, title, width)
    local used = strwidth(icon) + strwidth(title) + 3
    return item({
        { icon .. " ", hl = "OnePieceIcon" },
        { title .. " ", hl = "OnePieceTitle" },
        {
            (" "):rep(1) .. ("─"):rep(math.max(0, width - used)),
            hl = "OnePieceRule",
        },
    })
end

-- ============================================================
-- DATA (gathered once per render)
-- ============================================================

local function age(seconds)
    if seconds < 60 then
        return "now"
    elseif seconds < 3600 then
        return math.floor(seconds / 60) .. "m"
    elseif seconds < 86400 then
        return math.floor(seconds / 3600) .. "h"
    elseif seconds < 86400 * 365 then
        return math.floor(seconds / 86400) .. "d"
    end
    return math.floor(seconds / (86400 * 365)) .. "y"
end

-- git root of a directory, remembered since many files share one
local roots = {}
local function git_root(dir)
    if roots[dir] == nil then
        roots[dir] = Snacks.git.get_root(dir) or false
    end
    return roots[dir]
end

-- up to 9 recent files, and the git projects among the last 30
local function recent()
    local files, projects, seen, n = {}, {}, {}, 0
    for file in Snacks.dashboard.oldfiles() do
        n = n + 1
        if n <= 9 then
            files[n] = file
        end
        local root = git_root(vim.fs.dirname(file))
        if root and not seen[root] then
            seen[root] = true
            projects[#projects + 1] = root
        end
        if n >= 30 or (n >= 9 and #projects >= 5) then
            break
        end
    end
    return files, projects
end

local function branch(cwd)
    local root = git_root(cwd)
    local f = root and io.open(root .. "/.git/HEAD", "r")
    if not f then
        return nil
    end
    local head = f:read("*l") or ""
    f:close()
    return head:match("^ref: refs/heads/(.+)$") or head:sub(1, 7)
end

-- ============================================================
-- BLOCKS (each returns a list of Snacks items, one per line)
-- ============================================================

local blocks = {}

function blocks.art(ctx, size)
    local rows, art_width = art.render(size, ctx.width)
    local items = {}
    local pad = rows and (" "):rep(math.floor((ctx.width - art_width) / 2))
    for i, row in ipairs(rows or {}) do
        items[i] = item(vim.list_extend({ { pad } }, row))
    end
    return items
end

function blocks.wordmark(ctx)
    if ctx.width < art.WORDMARK_WIDTH then
        return {
            item(
                center({ { "N E O V I M", hl = "OnePieceTitle" } }, ctx.width)
            ),
        }
    end
    local pad = (" "):rep(math.floor((ctx.width - art.WORDMARK_WIDTH) / 2))
    return vim.tbl_map(function(row)
        return item(vim.list_extend({ { pad } }, row))
    end, art.wordmark())
end

function blocks.quote(ctx)
    local quote, who = log.quote()
    local text = "“" .. quote .. "”"
    local by = "  " .. who
    if strwidth(text) + strwidth(by) <= ctx.width then
        return {
            item(center({
                { text, hl = "OnePieceQuote" },
                { by, hl = "OnePieceGold" },
            }, ctx.width)),
        }
    end
    return {
        item(
            center(
                { { cut(text, ctx.width), hl = "OnePieceQuote" } },
                ctx.width
            )
        ),
        item(center({ { who, hl = "OnePieceGold" } }, ctx.width)),
    }
end

-- working directory, branch and startup time
function blocks.stats(ctx)
    local stats = require("lazy.stats").stats()
    local cwd = vim.fn.fnamemodify(ctx.cwd, ":~")
    local right = {}
    if ctx.branch then
        vim.list_extend(right, {
            { "   \u{e725} ", hl = "OnePieceIcon" },
            { cut(ctx.branch, 20), hl = "OnePieceMuted" },
        })
    end
    if stats.startuptime > 0 then
        vim.list_extend(right, {
            { "   󱐋 ", hl = "OnePieceGold" },
            { ("%.0fms"):format(stats.startuptime), hl = "OnePieceMuted" },
        })
    end
    local row = {
        { "󰉋 ", hl = "OnePieceIcon" },
        { cut(cwd, ctx.width - width_of(right) - 2), hl = "OnePieceMuted" },
    }
    return { item(center(vim.list_extend(row, right), ctx.width)) }
end

-- big day number, weekday and clock; "full" adds the year as a voyage to
-- Laugh Tale
function blocks.date(ctx, style)
    if ctx.width < CAL_WIDTH then
        return { item({ { os.date("%a %d %b"), hl = "OnePieceStrong" } }) }
    end
    local now = os.date("*t")
    local days = os.date(
        "*t",
        os.time({ year = now.year, month = 12, day = 31, hour = 12 })
    ).yday
    local name, away = log.next_birthday()
    local party = away == 0
            and {
                { "󰃫 Happy birthday, " .. name .. "!", hl = "OnePieceRed" },
            }
        or {
            { "󰃫 ", hl = "OnePieceRed" },
            { name .. "'s birthday in ", hl = "OnePieceMuted" },
            { away .. (away == 1 and " day" or " days"), hl = "OnePieceText" },
        }
    local info = {
        {
            { { os.date("%A"):upper(), hl = "OnePieceStrong" } },
            {
                { "󰥔 ", hl = "OnePieceIcon" },
                { os.date("%H:%M"), hl = "OnePieceStrong" },
            },
        },
        {
            { { os.date("%B %Y"), hl = "OnePieceText" } },
            { { "Week " .. tonumber(os.date("%V")), hl = "OnePieceMuted" } },
        },
        {
            {
                {
                    ("Day %d of %d"):format(now.yday, days),
                    hl = "OnePieceMuted",
                },
            },
            party,
        },
    }
    local items = {}
    for i, digits in ipairs(art.number(now.day)) do
        local left = vim.list_extend(vim.list_extend({}, digits), { { "   " } })
        vim.list_extend(left, info[i][1])
        items[i] = item(spread(left, info[i][2], ctx.width))
    end
    if style == "full" then
        local from, to = "East Blue ", " Laugh Tale"
        local route = ctx.width - #from - #to - 2
        local done = math.floor((route - 1) * now.yday / days + 0.5)
        items[#items + 1] = item({})
        items[#items + 1] = item({
            { from, hl = "OnePieceMuted" },
            { ("━"):rep(done), hl = "OnePieceGold" },
            { "󰻈 ", hl = "OnePieceGoldBold" },
            { ("┄"):rep(route - done), hl = "OnePieceRule" },
            { to, hl = "OnePieceMuted" },
        })
    end
    return items
end

-- the month as ten rows of CAL_WIDTH cells
local function calendar(ctx)
    local title, weeks = log.month(ctx.month, M.week_start)
    local rows = {
        spread(
            { { " ‹", hl = "OnePieceKey" } },
            { { "› ", hl = "OnePieceKey" } },
            CAL_WIDTH
        ),
        {},
    }
    local pad = CAL_WIDTH - 4 - strwidth(title)
    rows[1][2] = { (" "):rep(math.floor(pad / 2)) }
    table.insert(rows[1], 3, { title, hl = "OnePieceTitle" })
    table.insert(rows[1], 4, { (" "):rep(pad - math.floor(pad / 2)) })

    local names = { "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }
    for i = 0, 6 do
        rows[2][i + 1] = {
            " " .. names[(M.week_start - 1 + i) % 7 + 1] .. " ",
            hl = "OnePieceMuted",
        }
    end
    local today = os.date("%Y-%m-%d")
    for _, week in ipairs(weeks) do
        local row = {}
        for i, day in ipairs(week) do
            row[i] = not day and { "    " }
                or {
                    (" %2d "):format(day.day),
                    hl = day.date == today and "OnePieceToday"
                        or log.birthdays[day.date:sub(6)] and "OnePieceRed"
                        or log.sailed(day.date) and "OnePieceGoldBold"
                        or day.weekend and "OnePieceMuted"
                        or "OnePieceText",
                }
        end
        rows[#rows + 1] = row
    end
    local streak = log.streak()
    rows[#rows + 1] = {}
    rows[#rows + 1] = {
        { " ● ", hl = "OnePieceGold" },
        { "at sea " .. streak .. "d", hl = "OnePieceMuted" },
        { "  ● ", hl = "OnePieceRed" },
        { "birthday", hl = "OnePieceMuted" },
    }
    return rows
end

-- Shortcuts, with the calendar on their right ("side") or under them
-- ("below"). `limit` keeps only the first few keys.
function blocks.keys(ctx, cal, limit)
    local width = cal == "side" and ctx.width - CAL_WIDTH - 3 or ctx.width
    local month = (cal == "side" or cal == "below") and calendar(ctx) or {}
    local items = {}
    for i, key in ipairs(ctx.keys) do
        if limit and i > limit then
            -- no room for the line, but the key still works
            items[#items + 1] =
                { hidden = true, key = key.key, action = key.action }
        else
            local row = spread({
                { vim.trim(key.icon) .. "  ", hl = "OnePieceIcon" },
                { cut(key.desc, width - 6), hl = "OnePieceText" },
            }, { { key.key, hl = "OnePieceKey" } }, width)
            if cal == "side" and month[i] then
                row[#row + 1] = { "   " }
                vim.list_extend(row, month[i])
            end
            items[#items + 1] =
                item(row, { key = key.key, action = key.action })
        end
    end
    local pad = (" "):rep(
        cal == "side" and width + 3 or math.floor((width - CAL_WIDTH) / 2)
    )
    if cal == "below" then
        items[#items + 1] = item({})
    end
    for i = cal == "side" and #ctx.keys + 1 or 1, #month do
        items[#items + 1] = item(vim.list_extend({ { pad } }, month[i]))
    end
    return items
end

local function path_row(ctx, path, icon, icon_hl, right)
    local name =
        cut(vim.fn.fnamemodify(path, ":t"), ctx.width - width_of(right) - 4)
    local dir = vim.fn.fnamemodify(path, ":~:h")
    local room = ctx.width - strwidth(name) - width_of(right) - 7
    if strwidth(dir) > room then
        dir = vim.fn.pathshorten(dir)
    end
    return spread({
        { icon .. "  ", hl = icon_hl },
        { name, hl = "OnePieceText" },
        { room > 3 and "  " .. cut(dir, room) or "", hl = "OnePieceMuted" },
    }, right, ctx.width)
end

function blocks.files(ctx, limit)
    local items = { heading("󰋚", "Recent files", ctx.width) }
    for i = 1, math.min(limit, #ctx.files) do
        local file = ctx.files[i]
        local icon, hl = "󰈔", "OnePieceMuted"
        if ctx.icons then
            icon, hl = Snacks.util.icon(file, "file")
        end
        local stat = vim.uv.fs_stat(file)
        items[i + 1] = item(
            path_row(ctx, file, vim.trim(icon), hl, {
                {
                    stat and age(os.time() - stat.mtime.sec) or "",
                    hl = "OnePieceMuted",
                },
                { "  " .. i, hl = "OnePieceKey" },
            }),
            { key = tostring(i), action = ":e " .. vim.fn.fnameescape(file) }
        )
    end
    return #items > 1 and items or {}
end

function blocks.projects(ctx, limit)
    local items = { heading("󰆧", "Projects", ctx.width) }
    for i = 1, math.min(limit, #ctx.projects) do
        local dir = ctx.projects[i]
        items[i + 1] = item(path_row(ctx, dir, "󰉋", "OnePieceIcon", {}), {
            action = function()
                vim.fn.chdir(dir)
                Snacks.dashboard.pick("files", { cwd = dir })
            end,
        })
    end
    return #items > 1 and items or {}
end

-- ============================================================
-- LAYOUT
-- ============================================================

-- How many lines each block takes, so layouts can be compared without
-- drawing them. Has to match what the block returns.
local heights = {
    art = function(ctx, size)
        return art.height(size, ctx.width)
    end,
    wordmark = function(ctx)
        return ctx.width < art.WORDMARK_WIDTH and 1 or 5
    end,
    quote = function(ctx)
        local quote, who = log.quote()
        return strwidth(quote) + strwidth(who) + 4 <= ctx.width and 1 or 2
    end,
    stats = function()
        return 1
    end,
    date = function(ctx, style)
        return ctx.width < CAL_WIDTH and 1 or style == "full" and 5 or 3
    end,
    keys = function(ctx, cal, limit)
        local n = math.min(#ctx.keys, limit or #ctx.keys)
        return cal == "side" and math.max(n, CAL_HEIGHT)
            or cal == "below" and n + 1 + CAL_HEIGHT
            or n
    end,
    files = function(ctx, limit)
        local n = math.min(limit, #ctx.files)
        return n > 0 and n + 1 or 0
    end,
    projects = function(ctx, limit)
        local n = math.min(limit, #ctx.projects)
        return n > 0 and n + 1 or 0
    end,
}

local function measure(ctx, entries, gap)
    local total = 0
    for _, entry in ipairs(entries) do
        local n = entry[2] and heights[entry[1]](ctx, entry[2], entry[3]) or 0
        if n > 0 then
            total = total + n + (total > 0 and (entry.gap or gap) or 0)
        end
    end
    return total
end

-- stacks `{ block, args... }` entries with `gap` blank lines in between
local function stack(ctx, entries, gap)
    local items = {}
    for _, entry in ipairs(entries) do
        local block = entry[2] and blocks[entry[1]](ctx, entry[2], entry[3])
            or {}
        if #block > 0 then
            if #items > 0 then
                for _ = 1, entry.gap or gap do
                    items[#items + 1] = item({})
                end
            end
            vim.list_extend(items, block)
        end
    end
    return items
end

local function height_of(items)
    local n = 0
    for _, it in ipairs(items) do
        n = n + (it.hidden and 0 or 1)
    end
    return n
end

local function with(cfg, step)
    local new = vim.tbl_extend("force", cfg, step)
    for k, v in pairs(step) do
        new[k] = v ~= "off" and v or false
    end
    return new
end

-- Builds a pane from `entries(cfg)`: applies `shrink` steps one by one until
-- it is at most `height` lines tall, then keeps every `grow` step that still
-- fits (dropping a big block can leave room for a smaller one).
local function fit(ctx, height, cfg, entries, shrink, grow)
    local function fits(c)
        return measure(ctx, entries(c), c.gap or 1) <= height
    end
    if not fits(cfg) then
        for _, step in ipairs(shrink) do
            cfg = with(cfg, step)
            if fits(cfg) then
                break
            end
        end
        for _, step in ipairs(grow or {}) do
            local bigger = with(cfg, step)
            cfg = fits(bigger) and bigger or cfg
        end
    end
    return stack(ctx, entries(cfg), cfg.gap or 1)
end

local function hero(cfg)
    return {
        { "art", cfg.art },
        { "wordmark", cfg.wordmark },
        { "quote", cfg.quote },
        { "stats", cfg.stats, gap = cfg.quote and 0 },
    }
end

local HERO_SHRINK = {
    { art = 64 },
    { art = 52 },
    { art = 44 },
    { art = 36 },
    { quote = "off" },
    { stats = "off" },
    { art = 28 },
    { wordmark = "off" },
    { art = 20 },
    { art = "off", wordmark = true },
    { wordmark = "off" },
}

local HERO_GROW = { { stats = true }, { quote = true } }

local function desk_shrink(rows)
    return {
        { projects = 3 },
        { files = 7 },
        { projects = "off" },
        { files = 5 },
        { files = 3 },
        { date = "short" },
        { files = "off" },
        { date = "off" },
        { keys = "bare" },
        { limit = math.max(1, rows) },
    }
end

local DESK_GROW = { { files = 3 }, { files = 5 }, { files = 7 }, { files = 9 } }

-- one pane: the wordmark carries the skull once the artwork has to go
local function solo_shrink(rows, wide)
    return {
        { projects = "off" },
        { files = 7 },
        { art = 52 },
        { files = 5 },
        { art = 44 },
        { art = 36 },
        { quote = "off" },
        { files = 3 },
        { keys = wide and "side" or "bare" },
        { art = 28 },
        { stats = "off" },
        { date = "short" },
        { art = "off" },
        { date = "off" },
        { files = "off" },
        { wordmark = "off" },
        { keys = "bare" },
        { gap = 0, limit = math.max(1, rows) },
    }
end

local SOLO_GROW = {
    { wordmark = true },
    { files = 3 },
    { date = "short" },
    { files = 5 },
    { date = "full" },
    { files = 7 },
    { stats = true },
    { quote = true },
}

local function desk(cfg)
    return {
        { "date", cfg.date },
        { "keys", cfg.keys, cfg.limit },
        { "files", cfg.files },
        { "projects", cfg.projects },
    }
end

-- largest artwork that fits the pane's width
local function widest_art(width)
    for _, size in ipairs(art.SIZES) do
        if art.height(size, width) > 0 then
            return size
        end
    end
    return false
end

-- drops the shrink steps that would make the artwork bigger again
local function from_size(steps, size)
    return vim.tbl_filter(function(step)
        return type(step.art) ~= "number" or (size and step.art < size)
    end, steps)
end

local function layout(ctx, columns, rows)
    local function artwork()
        local size = widest_art(ctx.width)
        local cfg = { art = size, wordmark = true, quote = true, stats = true }
        return fit(
            ctx,
            rows,
            cfg,
            hero,
            from_size(HERO_SHRINK, size),
            HERO_GROW
        )
    end

    -- three panes: desk | artwork | files
    if columns >= 3 * 54 + 2 * GAP + 4 and rows >= 24 then
        local max = (columns >= 260 and rows >= 56) and 80 or 64
        ctx.width = math.min(max, math.floor((columns - 2 * GAP - 4) / 3))
        return {
            fit(
                ctx,
                rows,
                { date = "full", keys = "side" },
                desk,
                desk_shrink(rows)
            ),
            artwork(),
            fit(
                ctx,
                rows,
                { files = 9, projects = 5 },
                desk,
                desk_shrink(rows)
            ),
        }
    end

    -- two panes: artwork | desk
    if columns >= 2 * 51 + GAP + 2 then
        ctx.width = math.min(64, math.floor((columns - GAP - 2) / 2))
        local cfg = { date = "full", keys = "side", files = 9, projects = 5 }
        return {
            artwork(),
            fit(ctx, rows, cfg, desk, desk_shrink(rows), DESK_GROW),
        }
    end

    -- one pane
    ctx.width = math.max(20, math.min(64, columns - 4))
    local size = widest_art(ctx.width)
    local wide = ctx.width >= CAL_WIDTH + 3 + 20
    local function solo(cfg)
        local entries = { { "art", cfg.art }, { "wordmark", cfg.wordmark } }
        vim.list_extend(entries, desk(cfg))
        return vim.list_extend(entries, {
            { "quote", cfg.quote },
            { "stats", cfg.stats, gap = cfg.quote and 0 },
        })
    end
    return {
        fit(ctx, rows, {
            art = size,
            wordmark = true,
            quote = true,
            stats = true,
            date = "full",
            keys = wide and "side"
                or ctx.width >= CAL_WIDTH and "below"
                or "bare",
            files = 9,
            projects = 3,
        }, solo, from_size(solo_shrink(rows, wide), size), SOLO_GROW),
    }
end

-- ============================================================
-- SNACKS
-- ============================================================

-- buffer keymaps and the clock, once per dashboard
local function attach(self)
    local files, projects = recent()
    self.onepiece = {
        month = 0,
        files = files,
        projects = projects,
        icons = vim.g.did_very_lazy,
    }
    -- file icons load a plugin, so at startup they follow the first paint
    if not vim.g.did_very_lazy then
        vim.api.nvim_create_autocmd("User", {
            group = self.augroup,
            pattern = "VeryLazy",
            once = true,
            callback = vim.schedule_wrap(function()
                self.onepiece.icons = true
                self:update()
            end),
        })
    end
    local function map(lhs, desc, fn)
        vim.keymap.set("n", lhs, function()
            fn()
            self:update()
        end, { buffer = self.buf, nowait = true, desc = desc })
    end
    map("a", "Next artwork", art.styles.next)
    map("<", "Previous month", function()
        self.onepiece.month = self.onepiece.month - 1
    end)
    map(">", "Next month", function()
        self.onepiece.month = self.onepiece.month + 1
    end)
    map("=", "This month", function()
        self.onepiece.month = 0
    end)

    -- redraw on the minute
    local timer = assert(vim.uv.new_timer())
    timer:start(
        (60 - os.date("*t").sec) * 1000,
        60000,
        vim.schedule_wrap(function()
            if
                not timer:is_closing()
                and vim.api.nvim_win_is_valid(self.win or -1)
            then
                self:update()
            end
        end)
    )
    self.on("UpdatePost", function()
        highlight(self)
    end, self.augroup)
    self.on("Closed", function()
        if not timer:is_closing() then
            timer:close()
        end
    end, self.augroup)
end

-- LazyVim's preset keys with their actions resolved
local function shortcuts(self)
    local keys = {}
    for _, key in ipairs(vim.deepcopy(self.opts.preset.keys)) do
        if key.section == "session" then
            key = Snacks.dashboard.sections.session(key)
        end
        if key and key.enabled ~= false then
            keys[#keys + 1] = key
        end
    end
    return keys
end

function M.sections(self)
    if not self.onepiece then
        attach(self)
    end
    local cwd = vim.fn.getcwd()
    local state = self.onepiece
    local ctx = {
        cwd = cwd,
        branch = branch(cwd),
        month = state.month,
        icons = state.icons,
        files = state.files,
        projects = state.projects,
        keys = shortcuts(self),
    }
    -- one line is left for the statusline, which appears after startup, and
    -- taller windows get a margin
    local rows = self._size.height - 1
    local panes = layout(ctx, self._size.width, rows >= 30 and rows - 2 or rows)
    self.opts.width = ctx.width
    self.opts.pane_gap = GAP

    local tallest = 0
    for _, pane in ipairs(panes) do
        tallest = math.max(tallest, height_of(pane))
    end
    local items = {}
    for p, pane in ipairs(panes) do
        for _ = 1, math.floor((tallest - height_of(pane)) / 2) do
            items[#items + 1] = item({}, { pane = p })
        end
        for _, it in ipairs(pane) do
            it.pane = p
            items[#items + 1] = it
        end
    end
    return items
end

return M
