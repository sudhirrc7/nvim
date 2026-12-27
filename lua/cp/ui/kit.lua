-- Building blocks for the CP styles: small floating cards, animations and
-- highlight groups that survive a colorscheme change.
local color = require("config.color")
local report = require("cp.report")

local M = {}

-- ============================================================
-- Colors
-- ============================================================

-- the foreground of a theme group as hex
function M.fg(group, fallback)
    local hl = vim.api.nvim_get_hl(0, { name = group, link = false })

    return color.hex(hl.fg) or fallback
end

-- Runs `define(pick)` now and on every ColorScheme. pick(dark, light)
-- chooses by 'background'.
function M.theme(name, define)
    local function apply()
        define(function(dark, light)
            return vim.o.background == "light" and light or dark
        end)
    end

    vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("cp_ui_" .. name, { clear = true }),
        callback = apply,
    })
    apply()
end

-- For styles with a surface of their own (glass, paper) that looks the same
-- under every colorscheme. Defines <name>Base, Dim, Faint, Line, Select, Good,
-- Bad and Warn, and returns the 'winhighlight' that puts everything in a
-- window on it, including the diffs of cp/report.lua.
--     c = { bg, fg, dim, faint, line, select, good, bad, warn }
function M.skin(name, c)
    M.theme(name, function()
        for part, hl in pairs({
            Base = { fg = c.fg, bg = c.bg },
            Bold = { fg = c.fg, bg = c.bg, bold = true },
            Dim = { fg = c.dim, bg = c.bg },
            Faint = { fg = c.faint, bg = c.bg },
            Line = { bg = c.line },
            Select = { bg = c.select },
            Good = { fg = c.good, bg = c.bg, bold = true },
            Bad = { fg = c.bad, bg = c.bg, bold = true },
            Warn = { fg = c.warn, bg = c.bg, bold = true },
            Head = { fg = c.bg, bg = c.fg, bold = true },
        }) do
            vim.api.nvim_set_hl(0, name .. part, hl)
        end
    end)

    local map = {}

    for part, groups in pairs({
        Base = "Normal NormalNC NormalFloat SignColumn FoldColumn WinBar WinBarNC FloatTitle FloatFooter MsgArea",
        Bold = "CursorLineNr",
        Dim = "FloatBorder WinSeparator Comment LineNr LineNrAbove LineNrBelow",
        Faint = "EndOfBuffer NonText Whitespace",
        Line = "CursorLine ColorColumn",
        Select = "Visual",
        Good = "DiagnosticOk",
        Bad = "DiagnosticError",
        Warn = "DiagnosticWarn",
    }) do
        for group in groups:gmatch("%S+") do
            table.insert(map, group .. ":" .. name .. part)
        end
    end

    return table.concat(map, ",")
end

-- ============================================================
-- Text
-- ============================================================

M.width = vim.api.nvim_strwidth

function M.row_width(chunks)
    local width = 0

    for _, chunk in ipairs(chunks) do
        width = width + M.width(type(chunk) == "string" and chunk or chunk[1])
    end

    return width
end

-- chunks with spaces in front, so they are centered in `width` cells
function M.center(chunks, width)
    local pad = math.floor((width - M.row_width(chunks)) / 2)

    return vim.list_extend({ (" "):rep(math.max(0, pad)) }, chunks)
end

-- without the last chunks that don't fit in `width` cells
function M.fit(chunks, width)
    while #chunks > 1 and M.row_width(chunks) > width do
        chunks = vim.list_slice(chunks, 1, #chunks - 1)
    end

    return chunks
end

-- `left` and `right` pushed to the edges of `width` cells
function M.spread(left, right, width)
    local free = width - M.row_width(left) - M.row_width(right)
    local row = vim.list_extend({}, left)

    table.insert(row, (" "):rep(math.max(1, free)))

    return vim.list_extend(row, right)
end

-- ============================================================
-- Columns
-- ============================================================

local CHAR = "[%z\1-\127\194-\244][\128-\191]*"

-- A builder's lines broken into pieces of at most `width` cells, between
-- words if possible. Pieces after the first keep the line's indent.
function M.wrap(b, width)
    local ret = report.builder()
    local marks = {}

    for _, m in ipairs(b.marks) do
        marks[m[1] + 1] = marks[m[1] + 1] or {}
        table.insert(marks[m[1] + 1], m)
    end

    for n, line in ipairs(b.lines) do
        line = line:gsub("\t", " ")

        local indent = line:match("^ *")

        if #indent > width / 3 then
            indent = ""
        end

        -- adds bytes from + 1 to `to`
        local function piece(from, to)
            local shift = from > 0 and #indent or 0

            table.insert(
                ret.lines,
                (from > 0 and indent or "") .. line:sub(from + 1, to)
            )

            for _, m in ipairs(marks[n] or {}) do
                local first, last = math.max(m[2], from), math.min(m[3], to)

                if first < last then
                    table.insert(ret.marks, {
                        #ret.lines - 1,
                        first - from + shift,
                        last - from + shift,
                        m[4],
                    })
                end
            end
        end

        local from, at, cells, space = 0, 0, 0, nil

        for ch in line:gmatch(CHAR) do
            local w = M.width(ch)

            if cells + w > width and at > from then
                -- a break near the end of the piece, not one far back
                local word = space and space - from > (at - from) / 2
                local stop = word and space or at

                piece(from, stop)
                from, space = stop, nil
                cells = #indent + M.width(line:sub(from + 1, at))
            end

            at, cells = at + #ch, cells + w

            if ch == " " and at > #indent then
                space = at
            end
        end

        piece(from, #line)
    end

    return ret
end

-- Adds builders next to each other: columns = { { builder, width }, ... },
-- with the chunk `gap` in between
function M.columns(b, columns, gap)
    local height, marks = 0, {}

    for i, column in ipairs(columns) do
        height = math.max(height, #column[1].lines)
        marks[i] = {}

        for _, m in ipairs(column[1].marks) do
            marks[i][m[1] + 1] = marks[i][m[1] + 1] or {}
            table.insert(marks[i][m[1] + 1], m)
        end
    end

    for y = 1, height do
        local row, found, at = {}, {}, 0

        for _, chunk in ipairs(b.prefix) do
            at = at + #(type(chunk) == "string" and chunk or chunk[1])
        end

        for i, column in ipairs(columns) do
            if i > 1 then
                table.insert(row, gap)
                at = at + #gap[1]
            end

            local text = column[1].lines[y] or ""

            for _, m in ipairs(marks[i][y] or {}) do
                table.insert(found, { #b.lines, at + m[2], at + m[3], m[4] })
            end

            if i < #columns then
                text = text .. (" "):rep(column[2] - M.width(text))
            end

            table.insert(row, text)
            at = at + #text
        end

        b.add(row)
        vim.list_extend(b.marks, found)
    end
end

-- ============================================================
-- Cards: floating windows with scratch text, one per name
-- ============================================================

local cards = {}

function M.is_open(name)
    local card = cards[name]

    return card ~= nil and vim.api.nvim_win_is_valid(card.win)
end

function M.close(name)
    local card = cards[name]
    cards[name] = nil

    if card then
        pcall(vim.api.nvim_win_close, card.win, true)
    end
end

-- Opens or updates card `name` with a report.builder(). `opts` is a window
-- config, plus `winhl`. The size defaults to the text's, and the card is
-- centered unless it has a `row` / `col` (negative = from the far edge).
function M.card(name, b, opts)
    opts = vim.deepcopy(opts)
    local winhl = opts.winhl
    opts.winhl = nil

    local width = 1

    for _, line in ipairs(b.lines) do
        width = math.max(width, M.width(line))
    end

    local border = opts.border == "none" and 0 or 2
    opts.relative = "editor"
    opts.style = "minimal"
    opts.focusable = false
    opts.zindex = opts.zindex or 60
    opts.width = math.min(opts.width or width, vim.o.columns - border)
    opts.height = math.min(opts.height or #b.lines, vim.o.lines - border - 1)

    local free_rows = vim.o.lines - opts.height - border - 1
    local free_cols = vim.o.columns - opts.width - border
    opts.row = opts.row or math.floor(free_rows / 2)
    opts.col = opts.col or math.floor(free_cols / 2)
    opts.row =
        math.max(0, opts.row < 0 and free_rows + 1 + opts.row or opts.row)
    opts.col =
        math.max(0, opts.col < 0 and free_cols + 1 + opts.col or opts.col)

    local card = cards[name]

    if card and vim.api.nvim_win_is_valid(card.win) then
        report.paint(card.buf, b)
        vim.api.nvim_win_set_config(card.win, opts)
        return card.win
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    report.paint(buf, b)

    opts.noautocmd = true
    local win = vim.api.nvim_open_win(buf, false, opts)

    vim.wo[win].wrap = false
    vim.wo[win].winhighlight = winhl or ""
    cards[name] = { buf = buf, win = win }

    return win
end

-- ============================================================
-- Animation
-- ============================================================

local running = {} -- name -> timer

function M.stop(name)
    local timer = running[name]
    running[name] = nil

    if timer and not timer:is_closing() then
        timer:stop()
        timer:close()
    end
end

-- Calls fn(frame) every `interval` ms, from frame 1 right away, until it
-- returns false or stop(name) is called
function M.animate(name, interval, fn)
    M.stop(name)

    local frame = 1

    if fn(frame) == false then
        return
    end

    local timer = assert(vim.uv.new_timer())
    running[name] = timer

    timer:start(
        interval,
        interval,
        vim.schedule_wrap(function()
            if running[name] ~= timer then
                return
            end

            frame = frame + 1

            local ok, again = pcall(fn, frame)

            if not ok or again == false then
                M.stop(name)
            end

            if not ok then
                error(again, 0)
            end
        end)
    )
end

-- Shows a card that goes away by itself after `ms`, or as soon as you move
-- or type. draw(frame) returns its builder, for as many `frames` as given.
-- `opts` can be a function(frame) too.
function M.toast(name, ms, opts, frames, draw)
    local interval = 70
    local origin = vim.api.nvim_get_current_win()
    local group =
        vim.api.nvim_create_augroup("cp_toast_" .. name, { clear = true })

    local function dismiss()
        pcall(vim.api.nvim_del_augroup_by_id, group)
        M.stop(name)
        M.close(name)
    end

    M.animate(name, interval, function(frame)
        if frame * interval > ms then
            dismiss()
            return false
        end

        if frame <= frames then
            M.card(
                name,
                draw(frame),
                type(opts) == "function" and opts(frame) or opts
            )
        end
    end)

    -- moves that were already on their way don't count
    vim.defer_fn(function()
        if not M.is_open(name) then
            return
        end

        local ok, cursor = pcall(vim.api.nvim_win_get_cursor, origin)

        vim.api.nvim_create_autocmd(
            { "CursorMoved", "InsertEnter", "TextChangedI", "WinEnter" },
            {
                group = group,
                callback = function(ev)
                    local moved = ev.event ~= "CursorMoved"
                        or not ok
                        or vim.api.nvim_get_current_win() ~= origin
                        or not vim.deep_equal(
                            cursor,
                            vim.api.nvim_win_get_cursor(origin)
                        )

                    if moved then
                        vim.schedule(dismiss)
                        return true
                    end
                end,
            }
        )
    end, 150)
end

-- Everything a run may have left on screen
function M.clear()
    for name in pairs(vim.tbl_extend("keep", {}, running, cards)) do
        M.stop(name)
        M.close(name)
    end

    pcall(vim.api.nvim_del_augroup_by_name, "cp_when_normal")
end

-- Runs fn() once you're in normal mode in the code or a test, so results never
-- take the keyboard mid-word or from a picker or terminal
function M.when_normal(fn)
    local function ready()
        local float = vim.api.nvim_win_get_config(0).relative ~= ""

        return vim.api.nvim_get_mode().mode == "n"
            and vim.bo.buftype ~= "terminal"
            and (not float or require("cp.views").is_view(0))
    end

    if ready() then
        fn()
        return
    end

    local group =
        vim.api.nvim_create_augroup("cp_when_normal", { clear = true })

    vim.api.nvim_create_autocmd({ "ModeChanged", "WinEnter" }, {
        group = group,
        callback = vim.schedule_wrap(function()
            -- cleared when a new run starts
            local waiting = pcall(vim.api.nvim_get_autocmds, { group = group })

            if waiting and ready() then
                pcall(vim.api.nvim_del_augroup_by_id, group)
                fn()
            end
        end),
    })
end

-- Opens the results in a float in the middle, for report.show(). It takes the
-- keyboard so you can scroll and close it, and goes away when you leave it.
--     o.border, o.winhl, o.footer    chunks
--     o.margin                       lines to leave free, 5 by default
function M.screen(o)
    return function(buf, b)
        local width = math.min(b.width + 2, vim.o.columns - 2)
        local most = vim.o.lines - (o.margin or 5)
        local height = math.min(#b.lines, most)

        local function place(rows)
            return {
                relative = "editor",
                row = math.max(0, math.floor((vim.o.lines - rows - 3) / 2)),
                col = math.floor((vim.o.columns - width - 2) / 2),
                width = width,
                height = rows,
            }
        end

        local win = vim.api.nvim_open_win(
            buf,
            true,
            vim.tbl_extend("error", place(height), {
                border = o.border,
                footer = o.footer,
                footer_pos = "center",
                zindex = 45,
            })
        )

        vim.wo[win].winhighlight = o.winhl
        vim.keymap.set("n", "<Esc>", report.close, { buffer = buf })

        -- compiler messages are often long
        if b.wrap then
            vim.wo[win].wrap = true
            height = vim.api.nvim_win_text_height(win, {}).all
            vim.api.nvim_win_set_config(win, place(math.min(height, most)))
        end

        vim.api.nvim_create_autocmd("WinLeave", {
            buffer = buf,
            once = true,
            callback = vim.schedule_wrap(function()
                -- not the results that may have replaced these
                if vim.api.nvim_win_is_valid(win) then
                    report.close()
                end
            end),
        })

        return win
    end
end

-- ============================================================
-- Floating panels and editors
-- ============================================================

local function open_float(buf, config)
    local winhl, number = config.winhl, config.number
    local cfg = vim.deepcopy(config)
    cfg.winhl, cfg.number = nil, nil
    cfg.relative, cfg.style = "editor", "minimal"

    local win = vim.api.nvim_open_win(buf, false, cfg)

    vim.wo[win].wrap = false
    vim.wo[win].winhighlight = winhl or ""

    if number then
        vim.wo[win].number = true
        vim.wo[win].numberwidth = 3
    end

    return win
end

function M.scratch()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"

    return buf
end

-- A panel across the whole editor: input | expected, and on one side a list of
-- the tests where <CR> opens one, if there's room for it
--     o.split                  "above" | "below" the code
--     o.list                   "left" | "right"
--     o.list_width, o.list_title (a winbar), o.winhl
function M.dock(o)
    local layout = {}

    local function setup(win)
        vim.wo[win].winfixheight = true
        vim.wo[win].wrap = false

        if o.winhl then
            vim.wo[win].winhighlight = o.winhl
        end
    end

    local function open_list(view)
        local buf = M.scratch()
        local win = vim.api.nvim_open_win(buf, false, {
            split = o.list,
            win = view.wins[o.list == "left" and 1 or 2],
            width = o.list_width,
            style = "minimal",
        })

        setup(win)
        vim.wo[win].winfixwidth = true
        vim.wo[win].winbar = o.list_title

        vim.keymap.set("n", "<CR>", function()
            local n = vim.api.nvim_win_get_cursor(0)[1]
            require("cp.views").show(view, n, 1)
        end, { buffer = buf, nowait = true, desc = "Open test" })

        view.extras = { win }
    end

    function layout.resize(view)
        local size = vim.o.columns .. "x" .. vim.o.lines

        -- only when the editor changed, so a dock resized by hand stays so
        if view.dock_size == size then
            return
        end

        view.dock_size = size

        local list = view.extras[1]
        local wide = vim.o.columns >= 92

        if list and not wide then
            view.extras = {}
            pcall(vim.api.nvim_win_close, list, true)
        elseif wide and not list then
            open_list(view)
        end

        local height = math.max(6, math.min(14, math.floor(vim.o.lines * 0.3)))
        local room = vim.o.columns - (wide and o.list_width + 1 or 0)

        for _, win in ipairs(view.wins) do
            vim.api.nvim_win_set_height(win, height)
        end

        if wide then
            vim.api.nvim_win_set_width(view.extras[1], o.list_width)
        end

        vim.api.nvim_win_set_width(view.wins[1], math.floor(room / 2))
    end

    function layout.open(view, bufs)
        local input = vim.api.nvim_open_win(bufs[1], false, {
            split = o.split,
            win = -1,
        })
        local output = vim.api.nvim_open_win(bufs[2], false, {
            split = "right",
            win = input,
        })

        setup(input)
        setup(output)

        view.wins, view.extras = { input, output }, {}
        view.dock_size = nil
        layout.resize(view)
    end

    return layout
end

-- A view made of floats. places(view, bufs) returns the window configs
-- { input, output, header? }; it is asked again when the window is resized,
-- and with `fit` when the text changes, so the floats always match.
function M.floats(places, fit)
    local layout = { fit = fit }

    function layout.open(view, bufs)
        local p = places(view, bufs)

        view.extras = p.header and { open_float(M.scratch(), p.header) } or {}
        view.wins =
            { open_float(bufs[1], p.input), open_float(bufs[2], p.output) }
    end

    function layout.resize(view)
        local p = places(view, view.bufs)

        local function place(win, config)
            vim.api.nvim_win_set_config(win, {
                relative = "editor",
                row = config.row,
                col = config.col,
                width = config.width,
                height = config.height,
            })
        end

        place(view.wins[1], p.input)
        place(view.wins[2], p.output)

        local header = view.extras[1]

        if header and p.header then
            place(header, p.header)
        elseif header then
            view.extras = {}
            pcall(vim.api.nvim_win_close, header, true)
        elseif p.header then
            view.extras = { open_float(M.scratch(), p.header) }
        end
    end

    return layout
end

return M
