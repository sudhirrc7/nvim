-- A small drawing surface made of braille characters: every cell has 2x4 dots,
-- so curves and shaded pictures come out fine without images. Text can go on
-- top. Used by the Mission Control and Daily Compile styles.
local M = {}

local BITS = { { 1, 8 }, { 2, 16 }, { 4, 32 }, { 64, 128 } }

-- ordered dithering: a dot is on when its brightness is above this
local BAYER = {
    { 0, 8, 2, 10 },
    { 12, 4, 14, 6 },
    { 3, 11, 1, 9 },
    { 15, 7, 13, 5 },
}

function M.threshold(x, y)
    return (BAYER[y % 4 + 1][x % 4 + 1] + 0.5) / 16
end

-- a number from 0 to 1 that looks random but is always the same for `n`
function M.scatter(n)
    return math.sin(n * 12.9898) * 43758.5453 % 1
end

-- `width` x `height` in cells, dots go from 0 to width * 2 - 1 and
-- height * 4 - 1
function M.new(width, height)
    local c = { width = width, height = height }
    local dots, hls, ranks, text = {}, {}, {}, {}

    -- A cell has one color: the one with the highest `rank` drawn in it
    function c.dot(x, y, hl, rank)
        x, y, rank = math.floor(x), math.floor(y), rank or 0

        if x < 0 or y < 0 or x >= width * 2 or y >= height * 4 then
            return
        end

        local col, row = math.floor(x / 2), math.floor(y / 4)
        local i = row * width + col

        dots[i] = bit.bor(dots[i] or 0, BITS[y - row * 4 + 1][x - col * 2 + 1])

        if rank >= (ranks[i] or -1) then
            hls[i], ranks[i] = hl, rank
        end
    end

    -- `step` > 1 leaves gaps
    function c.line(x1, y1, x2, y2, hl, rank, step)
        local n = math.max(1, math.abs(x2 - x1), math.abs(y2 - y1))

        for i = 0, n, step or 1 do
            c.dot(
                x1 + (x2 - x1) * i / n + 0.5,
                y1 + (y2 - y1) * i / n + 0.5,
                hl,
                rank
            )
        end
    end

    -- characters instead of dots, from cell `col`, `row` (0-based)
    function c.put(col, row, s, hl)
        for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            if col >= 0 and col < width and row >= 0 and row < height then
                text[row * width + col] = { ch, hl }
            end

            col = col + 1
        end
    end

    -- one list of { text, highlight } chunks per row
    function c.rows()
        local rows = {}

        for y = 0, height - 1 do
            local row, part, last = {}, {}, nil

            for x = 0, width - 1 do
                local i = y * width + x
                -- blanks go with what's before them, unless that has a
                -- background of its own
                local ch, hl = " ", last

                if last and last:find("^Pixel_") then
                    hl = nil
                end

                if text[i] then
                    ch, hl = text[i][1], text[i][2]
                elseif dots[i] then
                    local code = dots[i]
                    ch = string.char(
                        0xE2,
                        0xA0 + math.floor(code / 64),
                        0x80 + code % 64
                    )
                    hl = hls[i]
                end

                if hl ~= last and #part > 0 then
                    table.insert(row, { table.concat(part), last })
                    part = {}
                end

                last = hl
                table.insert(part, ch)
            end

            table.insert(row, { table.concat(part), last })
            table.insert(rows, row)
        end

        return rows
    end

    return c
end

return M
