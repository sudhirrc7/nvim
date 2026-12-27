-- The dashboard's pixel art and colors (drawn by config/pixels.lua).
local color = require("config.color")
local pixels = require("config.pixels")
local util = require("config.util")

local M = {}

-- ============================================================
-- HIGHLIGHTS
-- ============================================================

local cache = {} -- rendered art, valid until the colorscheme changes
local pair, draw = pixels.pair, pixels.draw

local function theme_fg(group, fallback)
    local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
    return color.hex(hl.fg) or fallback
end

-- Text groups follow the theme; gold and red are One Piece's own colors,
-- darkened on light themes to stay readable.
function M.set_theme()
    cache = {}
    local light = vim.o.background == "light"
    local text = theme_fg("Normal", light and "#222222" or "#dddddd")
    local muted = theme_fg("Comment", "#808080")
    M.light = light
    M.gold = light and "#96650a" or "#f0bf4c"
    M.red = light and "#b3202e" or "#f0616d"
    M.from = theme_fg("Function", text)
    M.to = theme_fg("Special", text)

    local ink = light and "#ffffff" or "#1b1b26"
    for name, hl in pairs({
        Text = { fg = text },
        Strong = { fg = text, bold = true },
        Muted = { fg = muted },
        Quote = { fg = muted, italic = true },
        Rule = { fg = muted },
        Gold = { fg = M.gold },
        GoldBold = { fg = M.gold, bold = true },
        Red = { fg = M.red, bold = true },
        Accent = { fg = M.from },
        Title = { fg = M.from, bold = true },
        Icon = { fg = M.to },
        Key = { fg = M.gold, bold = true },
        Today = { fg = ink, bg = M.gold, bold = true },
    }) do
        vim.api.nvim_set_hl(0, "OnePiece" .. name, hl)
    end
end

-- ============================================================
-- TEXT
-- ============================================================

-- a number as three rows of big digits, 4 cells per digit minus one
function M.number(n)
    return draw(pixels.text(tostring(n)), function()
        return M.gold
    end)
end

-- NEOVIM, with a straw-hatted skull for the O like the One Piece logo
-- stylua: ignore
local WORDMARK = {
    ".....................YYYY............................",
    "...................YYYYYYYY..........................",
    "##...##..######....rrrrrrrr....##...##..##..##.....##",
    "###..##..##......YYYYYYYYYYYY..##...##..##..###...###",
    "####.##..##........wwwwwwww....##...##..##..####.####",
    "#######..#####....wwkkwwkkww...##...##..##..#########",
    "##.####..##.......wwkkwwkkww...##...##..##..##.###.##",
    "##..###..##........wwwkkwww....##...##..##..##..#..##",
    "##...##..##.........wwwwww......##.##...##..##.....##",
    "##...##..######.....wkwwkw.......###....##..##.....##",
}
M.WORDMARK_WIDTH = #WORDMARK[1]

function M.wordmark()
    if not cache.wordmark then
        local fixed = {
            Y = M.light and "#d99a1c" or "#f0bf4c",
            r = "#d9303e",
            w = M.light and "#b9aea0" or "#f6efe0",
        }
        cache.wordmark = draw(WORDMARK, function(ch, y)
            if ch == "#" then
                return color.blend(M.to, M.from, (y - 3) / 7)
            end
            return fixed[ch]
        end)
    end
    return cache.wordmark
end

-- ============================================================
-- ARTWORK
-- ============================================================

local JOLLY = {
    y = "#f0bf4c",
    Y = "#ffe08a",
    d = "#c98f2b",
    r = "#d9303e",
    R = "#a61e33",
    w = "#f6efe0",
    s = "#cdc3c0",
}

local FRUIT = {
    p = "#9b5de5",
    P = "#6f3bb8",
    l = "#4c2391",
    h = "#e6d0ff",
    g = "#6cc551",
    G = "#3f8f3a",
}

local SHIP = {
    q = "#d9a441",
    Q = "#a87427",
    N = "#6b4614",
    y = "#f0bf4c",
    Y = "#ffd766",
    D = "#6b3f22",
    r = "#d9303e",
    R = "#e8862e",
    w = "#f6efe0",
    s = "#cdc3c0",
    H = "#a8642f",
    L = "#e0b04a",
    T = "#2a2438",
}

-- The sky seen through the porthole, by hour of the day.
-- sky = { top, horizon }, sun = { disc, glow }, sea = near to far
-- stylua: ignore
local SKIES = {
    night = {
        sky = { "#121434", "#6c5896" }, sun = { "#fff3c9", "#5d5490" },
        sea = { "#2b4a80", "#24406f", "#1d345d", "#16294b" },
        cloud = "#8a7fb8", glint = "#d8c89a", foam = "#dfeaf5", wave = "#4a70a8", stars = "#ffffff",
    },
    dawn = {
        sky = { "#4a4a8c", "#ffc2a1" }, sun = { "#fff1c4", "#e6a3a8" },
        sea = { "#7d8fc0", "#5f7ab3", "#4a66a0", "#38528a" },
        cloud = "#ffd9cf", glint = "#ffe3b8", foam = "#fff4ee", wave = "#9db0da",
    },
    day = {
        sky = { "#2f86d6", "#c4ebf7" }, sun = { "#fff2a8", "#9ad4f2" },
        sea = { "#2fa3c7", "#2389b5", "#1b72a0", "#155c87" },
        cloud = "#ffffff", glint = "#d8f6ff", foam = "#ffffff", wave = "#6cc9e2",
    },
    sunset = {
        sky = { "#43245f", "#ff9a52" }, sun = { "#ffe08a", "#e8745a" },
        sea = { "#a34f6b", "#7c3f68", "#5b3160", "#412551" },
        cloud = "#ffb58a", glint = "#ffd27a", foam = "#ffe9d6", wave = "#c9708a",
    },
}

function M.time_of_day(hour)
    return (hour < 5 or hour >= 20) and "night"
        or hour < 8 and "dawn"
        or hour < 17 and "day"
        or "sunset"
end

local function ship_palette(sky)
    local p = setmetatable({}, { __index = SHIP })
    for i = 0, 9 do
        p[("abcdefghij"):sub(i + 1, i + 1)] =
            color.blend(sky.sky[2], sky.sky[1], i / 9)
    end
    for i, hex in ipairs(sky.sea) do
        p[tostring(i)] = hex
    end
    p.o, p.O = sky.sun[1], sky.sun[2]
    p.C, p["5"], p["6"], p["7"] = sky.cloud, sky.glint, sky.foam, sky.wave
    p.S = sky.stars
    return p
end

-- Draws a sprite. Its ink stays see-through on dark themes, where the editor
-- background already outlines the shapes. `edit` can change each pixel row.
local function sprite(name, size, palette, ink, edit)
    local grid = require("onepiece.sprites." .. name)[size]
    if edit then
        grid = vim.tbl_map(edit, grid)
    end
    ink = ink or M.light and "#2a2430" or nil
    return draw(grid, function(ch)
        if ch == "k" then
            return ink
        end
        return palette[ch]
    end)
end

local function centered(text, width)
    local pad = math.max(0, width - vim.api.nvim_strwidth(text))
    local left = math.floor(pad / 2)
    return (" "):rep(left) .. text .. (" "):rep(pad - left)
end

local function commas(n)
    local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (s:gsub("^,", ""))
end

-- A bounty poster around the Jolly Roger. The bounty starts at Luffy's
-- first one and grows by a million with every launch.
local PAPER, PAPER_EDGE, INK = "#e8d3a2", "#c9ad74", "#4a3020"
local function wanted(size)
    local width = size + 6
    local log = require("onepiece.log")
    local ink = pair(INK, PAPER)
    local bold = "OnePiecePoster"
    vim.api.nvim_set_hl(0, bold, { fg = INK, bg = PAPER, bold = true })
    local function line(text, hl)
        return { { centered(text, width), hl = hl or bold } }
    end
    local photo = sprite("jolly", size, JOLLY, "#1f3a5f")
    local navy = pair("#1f3a5f", "#1f3a5f")
    local rows = {
        { { ("▄"):rep(width), hl = pair(PAPER_EDGE) } },
        line("W  A  N  T  E  D"),
    }
    for _, pixels in ipairs(photo) do
        local row = { { "   ", hl = ink } }
        for _, chunk in ipairs(pixels) do
            -- the photo's background replaces see-through pixels
            local fg = chunk.hl and chunk.hl:match("^Pixel_(%x+)$")
            row[#row + 1] = {
                chunk[1],
                hl = fg and pair("#" .. fg, "#1f3a5f") or chunk.hl or navy,
            }
        end
        row[#row + 1] = { "   ", hl = ink }
        rows[#rows + 1] = row
    end
    rows[#rows + 1] = line("DEAD OR ALIVE")
    rows[#rows + 1] = line("CAPTAIN " .. log.captain():upper())
    rows[#rows + 1] = line("\u{f0813} " .. commas(log.bounty()) .. " -")
    rows[#rows + 1] = { { ("▀"):rep(width), hl = pair(PAPER_EDGE) } }
    return rows
end

local styles = {
    {
        name = "Jolly Roger",
        sprite = "jolly",
        render = function(size)
            return sprite("jolly", size, JOLLY)
        end,
    },
    {
        name = "Porthole",
        sprite = "porthole",
        -- redrawn when the sky changes
        key = function()
            return M.time_of_day(tonumber(os.date("%H")))
        end,
        render = function(size, sky)
            return sprite(
                "porthole",
                size,
                ship_palette(SKIES[sky]),
                nil,
                function(row)
                    -- no stars while the sun is up: extend the sky next to them
                    return sky == "night" and row
                        or (
                            row:gsub("([a-j])(S+)", function(band, stars)
                                return band:rep(1 + #stars)
                            end)
                        )
                end
            )
        end,
    },
    {
        name = "Wanted",
        sprite = "jolly",
        frame = { width = 6, rows = 6 },
        render = wanted,
    },
    {
        name = "Devil Fruit",
        sprite = "fruit",
        render = function(size)
            return sprite("fruit", size, FRUIT)
        end,
    },
}

M.styles = util.styles("onepiece_art", styles)
M.SIZES = { 80, 64, 52, 44, 36, 28, 20 }

-- lines the current artwork takes at `size`, 0 when wider than `max_width`
function M.height(size, max_width)
    local style = M.styles.current()
    local frame = style.frame or { width = 0, rows = 0 }
    if size + frame.width > max_width then
        return 0
    end
    local grid = require("onepiece.sprites." .. style.sprite)[size]
    return #grid / 2 + frame.rows
end

-- the current artwork at `size` pixels wide: its rows and width in cells,
-- nil when it is wider than `max_width`
function M.render(size, max_width)
    local style = M.styles.current()
    local frame = style.frame or { width = 0 }
    if size + frame.width > max_width then
        return nil
    end
    local variant = style.key and style.key() or ""
    local id = ("%s/%d/%s"):format(style.name, size, variant)
    cache[id] = cache[id] or style.render(size, variant)
    return cache[id], size + frame.width
end

-- one artwork by name, whichever one the dashboard is showing
function M.picture(name, size)
    for _, style in ipairs(styles) do
        if style.name == name then
            return style.render(size, style.key and style.key() or "")
        end
    end
end

M.set_theme()
vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("onepiece_theme", { clear = true }),
    callback = function()
        M.set_theme()
        vim.schedule(Snacks.dashboard.update)
    end,
})

return M
