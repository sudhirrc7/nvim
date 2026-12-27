-- The captain's log: which days Neovim was opened, the launch count behind
-- the bounty, One Piece dates and the quote of the day.
local util = require("config.util")

local M = {}

local STATE = "onepiece_log" -- first line: launches, then one date per line
local KEEP_DAYS = 400

-- "month-day" -> who it belongs to
M.birthdays = {
    ["01-01"] = "Ace",
    ["02-06"] = "Robin",
    ["03-02"] = "Sanji",
    ["03-09"] = "Franky",
    ["03-20"] = "Sabo",
    ["04-01"] = "Usopp",
    ["04-02"] = "Jinbe",
    ["04-03"] = "Brook",
    ["05-05"] = "Luffy",
    ["07-03"] = "Nami",
    ["10-06"] = "Law",
    ["11-11"] = "Zoro",
    ["12-24"] = "Chopper",
}

local QUOTES = {
    { "I'm gonna be King of the Pirates!", "Luffy" },
    { "Nothing happened.", "Zoro" },
    { "People's dreams never end!", "Marshall D. Teach" },
    { "I want to live!", "Robin" },
    { "The One Piece is real!", "Whitebeard" },
    { "If you don't take risks, you can't create a future.", "Luffy" },
    { "Scars on the back are a swordsman's shame.", "Zoro" },
    { "Miracles only happen to those who never give up.", "Ivankov" },
    { "Thank you for loving me!", "Ace" },
    { "You want my treasure? You can have it!", "Gol D. Roger" },
    { "When do people die? When they are forgotten.", "Dr. Hiriluk" },
}

-- noon, so adding days never trips over daylight saving
local function noon(year, month, day)
    return os.time({ year = year, month = month, day = day, hour = 12 })
end

local function read()
    local launches, days = 0, {}
    for line in (util.read_state(STATE) or ""):gmatch("[^\n]+") do
        if line:match("^%d+$") then
            launches = tonumber(line)
        elseif line:match("^%d+%-%d+%-%d+$") then
            days[#days + 1] = line
        end
    end
    return launches, days
end

local loaded
local function load()
    if not loaded then
        local launches, days = read()
        loaded = { launches = launches, days = {} }
        for _, day in ipairs(days) do
            loaded.days[day] = true
        end
    end
    -- today counts even before record() has written it
    loaded.days[os.date("%Y-%m-%d")] = true
    return loaded
end

-- counts this launch (called once, after startup)
function M.record()
    if #vim.api.nvim_list_uis() == 0 then
        return
    end
    local launches, days = read()
    local today = os.date("%Y-%m-%d")
    if days[#days] ~= today then
        days[#days + 1] = today
    end
    local first = math.max(1, #days - KEEP_DAYS + 1)
    util.write_state(
        STATE,
        (launches + 1) .. "\n" .. table.concat(days, "\n", first)
    )
end

function M.sailed(date)
    return load().days[date] == true
end

-- days in a row up to today
function M.streak()
    local now, n = os.date("*t"), 0
    while
        M.sailed(os.date("%Y-%m-%d", noon(now.year, now.month, now.day - n)))
    do
        n = n + 1
    end
    return n
end

function M.bounty()
    return 30000000 + (load().launches + 1) * 1000000
end

function M.captain()
    local name = vim.env.USER or vim.env.USERNAME or "Nemo"
    return name:sub(1, 1):upper() .. name:sub(2)
end

-- the next birthday's name and how many days away it is (0 = today)
function M.next_birthday()
    local now = os.date("*t")
    for n = 0, 366 do
        local time = noon(now.year, now.month, now.day + n)
        local name = M.birthdays[os.date("%m-%d", time)]
        if name then
            return name, n
        end
    end
end

function M.quote()
    local quote = QUOTES[os.date("*t").yday % #QUOTES + 1]
    return quote[1], quote[2]
end

-- The month `offset` months from now: its title and weeks (always six, so
-- paging doesn't move the layout) of days, false for blanks.
function M.month(offset, first_weekday)
    local now = os.date("*t")
    local start = os.date("*t", noon(now.year, now.month + offset, 1))
    local count = os.date("*t", noon(start.year, start.month + 1, 0)).day
    local skip = (start.wday - first_weekday) % 7
    local weeks = {}
    for week = 1, 6 do
        weeks[week] = {}
        for i = 1, 7 do
            local day = (week - 1) * 7 + i - skip
            weeks[week][i] = day >= 1
                    and day <= count
                    and {
                        day = day,
                        date = ("%04d-%02d-%02d"):format(
                            start.year,
                            start.month,
                            day
                        ),
                        weekend = (first_weekday + i - 2) % 7 % 6 == 0,
                    }
                or false
        end
    end
    return os.date("%B %Y", noon(start.year, start.month, 1)), weeks
end

return M
