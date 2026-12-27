-- Pixel art as text: a terminal cell shows two pixels with a half block
-- (fg = top, bg = bottom), so it scales with the font and needs no images.
-- Shared by the dashboard (onepiece/) and the CP runner's styles (cp/ui/).
--
-- A grid is a list of equally long strings, one character per pixel ('.' is
-- transparent). A "row" is a list of `{ text, hl = group }` chunks.
local M = {}

local defined = {} -- group -> its colors

-- group for a cell with `fg` on `bg` (hex colors, bg may be nil)
function M.pair(fg, bg)
    local name = "Pixel_" .. fg:sub(2) .. (bg and "_" .. bg:sub(2) or "")
    if not defined[name] then
        defined[name] = { fg = fg, bg = bg }
        vim.api.nvim_set_hl(0, name, defined[name])
    end
    return name
end

-- colorschemes clear every group
vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("pixels", { clear = true }),
    callback = function()
        for name, hl in pairs(defined) do
            vim.api.nvim_set_hl(0, name, hl)
        end
    end,
})

local BLANK = ("."):byte()

-- `get(ch, y, x)` gives a pixel's hex color, nil for transparent. Equal
-- neighbors share a chunk (and one `get` call); pixels are compared as bytes,
-- which is a lot cheaper than cutting strings when this runs during startup.
function M.draw(grid, get)
    local rows = {}
    for y = 1, #grid, 2 do
        local top = { grid[y]:byte(1, -1) }
        local bottom = { (grid[y + 1] or ""):byte(1, -1) }
        local row, x, width = {}, 1, #top
        while x <= width do
            local a, b = top[x], bottom[x]
            local stop = x + 1
            while stop <= width and top[stop] == a and bottom[stop] == b do
                stop = stop + 1
            end
            local n = stop - x
            local up = a ~= BLANK and get(string.char(a), y, x) or nil
            local down = b and b ~= BLANK and get(string.char(b), y + 1, x)
                or nil
            if up and down then
                row[#row + 1] = { ("▀"):rep(n), hl = M.pair(up, down) }
            elseif up then
                row[#row + 1] = { ("▀"):rep(n), hl = M.pair(up) }
            elseif down then
                row[#row + 1] = { ("▄"):rep(n), hl = M.pair(down) }
            else
                row[#row + 1] = { (" "):rep(n) }
            end
            x = stop
        end
        rows[#rows + 1] = row
    end
    return rows
end

-- Five pixels tall, rows separated by "|"
-- stylua: ignore
local FONT = {
    A = ".##.|#..#|####|#..#|#..#", B = "###.|#..#|###.|#..#|###.",
    C = ".###|#...|#...|#...|.###", D = "###.|#..#|#..#|#..#|###.",
    E = "####|#...|###.|#...|####", F = "####|#...|###.|#...|#...",
    G = ".###|#...|#.##|#..#|.###", H = "#..#|#..#|####|#..#|#..#",
    I = "###|.#.|.#.|.#.|###",      J = "..##|...#|...#|#..#|.##.",
    K = "#..#|#.#.|##..|#.#.|#..#", L = "#...|#...|#...|#...|####",
    M = "#...#|##.##|#.#.#|#...#|#...#", N = "#..#|##.#|#.##|#..#|#..#",
    O = ".##.|#..#|#..#|#..#|.##.", P = "###.|#..#|###.|#...|#...",
    Q = ".##.|#..#|#..#|#.#.|.#.#", R = "###.|#..#|###.|#.#.|#..#",
    S = ".###|#...|.##.|...#|###.", T = "###|.#.|.#.|.#.|.#.",
    U = "#..#|#..#|#..#|#..#|.##.", V = "#...#|#...#|#...#|.#.#.|..#..",
    W = "#...#|#...#|#.#.#|##.##|#...#", X = "#..#|#..#|.##.|#..#|#..#",
    Y = "#.#|#.#|.#.|.#.|.#.",      Z = "####|..#.|.#..|#...|####",
    ["0"] = "###|#.#|#.#|#.#|###", ["1"] = "##.|.#.|.#.|.#.|###",
    ["2"] = "###|..#|###|#..|###", ["3"] = "###|..#|.##|..#|###",
    ["4"] = "#.#|#.#|###|..#|..#", ["5"] = "###|#..|###|..#|###",
    ["6"] = "###|#..|###|#.#|###", ["7"] = "###|..#|..#|.#.|.#.",
    ["8"] = "###|#.#|###|#.#|###", ["9"] = "###|#.#|###|..#|###",
    ["!"] = "#|#|#|.|#",           ["?"] = "###|..#|.#.|...|.#.",
    [" "] = "..|..|..|..|..",
}

-- `s` (upper case letters, digits, ! and ?) as a grid of "#". With `shadow`,
-- "s" pixels fall one down and right of the text, making it six pixels tall.
function M.text(s, shadow)
    local grid = { {}, {}, {}, {}, {} }
    for ch in s:gmatch(".") do
        local y = 0
        for line in (FONT[ch] or FONT["?"]):gmatch("[^|]+") do
            y = y + 1
            table.insert(grid[y], line)
        end
    end
    for y = 1, 5 do
        grid[y] = table.concat(grid[y], shadow and ".." or ".")
    end
    if not shadow then
        return grid
    end
    local width = #grid[1]
    local ret = {}
    for y = 1, 6 do
        local line = {}
        for x = 1, width + 1 do
            local on = grid[y] and grid[y]:sub(x, x) == "#"
            local above = grid[y - 1]
                and x > 1
                and grid[y - 1]:sub(x - 1, x - 1)
            line[x] = on and "#" or above == "#" and "s" or "."
        end
        ret[y] = table.concat(line)
    end
    return ret
end

return M
