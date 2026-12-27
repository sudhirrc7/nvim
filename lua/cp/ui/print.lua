-- The Daily Compile's print shop: a serif headline font and its photographer
local canvas = require("cp.ui.canvas")

local M = {}

-- ============================================================
-- Headlines
-- ============================================================

-- 6 dots tall, drawn with quarter blocks: 3 rows of text, 2 dots per cell.
-- Thick stems and thin serifs, like the real thing.
local FONT = {
    A = "...##...|..#.##..|..#.##..|.######.|.#...##.|###.####",
    B = "######.|.##..##|.#####.|.##..##|.##..##|######.",
    C = "..###.#|.##..##|##....#|##.....|.##...#|..####.",
    D = "######..|.##..##.|.##...##|.##...##|.##..##.|######..",
    E = "#######|.##...#|.##.#..|.####..|.##.#.#|#######",
    F = "#######|.##...#|.##.#..|.####..|.##.#..|####...",
    G = "..###.#.|.##..##.|##......|##..####|.##..##.|..#####.",
    H = "####.####|.##...##.|.##...##.|.#######.|.##...##.|####.####",
    I = "####|.##.|.##.|.##.|.##.|####",
    J = "..####|...##.|...##.|##.##.|##.##.|.###..",
    K = "####.###|.##..#..|.##.#...|.#####..|.##.##..|####.###",
    L = "####...|.##....|.##....|.##....|.##...#|#######",
    M = "###...####|.##...###.|.###.####.|.#.###.##.|.#..#..##.|###....###",
    N = "###..###|.###..#.|.####.#.|.#.####.|.#..###.|###..##.",
    O = "..####..|.##..##.|##....##|##....##|.##..##.|..####..",
    P = "######.|.##..##|.##..##|.#####.|.##....|####...",
    Q = "..####..|.##..##.|##....##|##....##|.##.###.|..####.#",
    R = "######..|.##..##.|.##..##.|.#####..|.##.##..|####.###",
    S = ".####.#|##...##|####...|..#####|##...##|#.####.",
    T = "########|#..##..#|...##...|...##...|...##...|..####..",
    U = "####.###|.##...#.|.##...#.|.##...#.|.##...#.|..####..",
    V = "####.###|.##...#.|.##...#.|..##.#..|..##.#..|...##...",
    W = "####.###.###|.##...##..#.|.##..###..#.|..##.#.##.#.|..####.###..|...##...##..",
    X = "####.###|.##...#.|..###...|...###..|.#...##.|###.####",
    Y = "####.###|.##...#.|..##.#..|...##...|...##...|..####..",
    Z = "#######|#...##.|...##..|..##...|.##...#|#######",
    ["0"] = ".####.|##..##|##..##|##..##|##..##|.####.",
    ["1"] = "..##..|####..|..##..|..##..|..##..|######",
    ["2"] = ".####.|##..##|...##.|..##..|.##..#|######",
    ["3"] = ".####.|#...##|..###.|....##|#...##|.####.",
    ["4"] = "...##..|..###..|.#.##..|#..##..|#######|...##..",
    ["5"] = "######|##....|#####.|....##|#...##|.####.",
    ["6"] = "..###.|.##...|#####.|##..##|##..##|.####.",
    ["7"] = "######|#...##|...##.|...##.|..##..|..##..",
    ["8"] = ".####.|##..##|.####.|##..##|##..##|.####.",
    ["9"] = ".####.|##..##|##..##|.#####|...##.|.###..",
    ["."] = "..|..|..|..|##|##",
    [","] = "...|...|...|...|.##|##.",
    [":"] = "..|##|##|..|##|##",
    ["!"] = "##|##|##|##|..|##",
    ["?"] = ".####.|#...##|...##.|..##..|......|..##..",
    ["'"] = ".##|##.|...|...|...|...",
    ["-"] = "....|....|####|....|....|....",
    ["+"] = "......|..##..|######|..##..|......|......",
    ["/"] = "....#|...#.|..#..|..#..|.#...|#....",
    [" "] = "....|....|....|....|....|....",
}

local QUARTERS = {
    [0] = " ",
    "▘",
    "▝",
    "▀",
    "▖",
    "▌",
    "▞",
    "▛",
    "▗",
    "▚",
    "▐",
    "▜",
    "▄",
    "▙",
    "▟",
    "█",
}

local HASH = ("#"):byte()

-- `s` in big letters, as 3 lines of the same width. nil if the font has no
-- letter for something in it.
function M.big(s)
    local grid = { {}, {}, {}, {}, {}, {} }

    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local glyph = FONT[ch:upper()]

        if not glyph then
            return nil
        end

        local y = 0

        for line in glyph:gmatch("[^|]+") do
            y = y + 1
            table.insert(grid[y], line)
        end
    end

    for y, parts in ipairs(grid) do
        grid[y] = table.concat(parts, ".")
    end

    local lines = {}

    for y = 1, 6, 2 do
        local line = {}

        for x = 1, #grid[1], 2 do
            local function on(dy, dx)
                return grid[y + dy]:byte(x + dx) == HASH and 1 or 0
            end

            table.insert(
                line,
                QUARTERS[on(0, 0) + on(0, 1) * 2 + on(1, 0) * 4 + on(1, 1) * 8]
            )
        end

        table.insert(lines, table.concat(line))
    end

    return lines
end

-- ============================================================
-- Photos
-- ============================================================

-- x, y, width, height (radii), tone
local BODY = { -0.1, 0.3, 0.66, 0.34, 1 }
local TAIL = { -0.7, 0.08, 0.2, 0.15, 1 }
local HEAD = { 0.3, -0.3, 0.36, 0.34, 1 }
local BEAK = { 0.78, -0.24, 0.24, 0.1, 0.8 }
local WING = { -0.24, 0.24, 0.32, 0.17, 0.95 }

-- how bright a round shape is at x, y, nil outside of it
local function shade(shape, x, y, outline)
    local a, b = (x - shape[1]) / shape[3], (y - shape[2]) / shape[4]
    local d = a * a + b * b

    if d > 1 then
        return nil
    elseif outline and d > 0.8 then
        return 0.15
    end

    local light = 0.75 * math.sqrt(1 - d) - 0.35 * a - 0.65 * b

    return shape[5] * math.min(1, 0.55 + 0.6 * light)
end

-- A rubber duck in halftone, `width` x `height` cells, as rows of chunks.
--     o.flip      upside down
--     o.mirror    looking the other way
--     o.sink      how deep it is in the water, 0 to 1
function M.duck(width, height, hl, o)
    local c = canvas.new(width, height)
    local w, h = width * 2, height * 4
    local unit = math.min(w / 2.3, h / 1.5)
    local water = 0.46 - 0.62 * (o.sink or 0)

    for py = 0, h - 1 do
        for px = 0, w - 1 do
            local x, y = (px - w / 2) / unit, (py - h / 2) / unit

            x = o.mirror and -x or x
            y = o.flip and -y or y

            local tone = nil

            if y > water + 0.025 * math.sin(x * 13) then
                tone = 0.45 + 0.4 * math.sin(y * 30 + math.sin(x * 6))
            else
                local eye = (x - 0.4) ^ 2 + (y + 0.38) ^ 2

                tone = eye < 0.0045 and 0
                    or shade(BEAK, x, y, true)
                    or shade(HEAD, x, y)
                    or shade(WING, x, y, true)
                    or shade(BODY, x, y)
                    or shade(TAIL, x, y)
                    or 0.12
            end

            if tone < canvas.threshold(px, py) then
                c.dot(px, py, hl)
            end
        end
    end

    return c.rows()
end

return M
