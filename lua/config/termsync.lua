-- Sync the terminal emulator colors with the active colorscheme.
-- Every time a colorscheme loads, its palette (g:terminal_color_*, falling
-- back to highlight groups for themes that don't set them) is written to a
-- theme file for each terminal, and every running terminal is reloaded:
--   alacritty  ~/.config/alacritty/nvim-theme.toml  imported, live config reload
--   kitty      ~/.config/kitty/nvim-theme.conf      included, reloaded with SIGUSR1
--   ghostty    ~/.config/ghostty/themes/nvim-sync   theme, reloaded with AppleScript
--   tmux       ~/.local/state/tmux/palette.sh       status bar, redrawn by its theme.sh
-- The terminal keeps the theme's background, so while nvim is transparent
-- (<leader>t1) the theme's own background shows through it.
-- Must be required before config.transparency, which clears Normal's bg.
local color = require("config.color")
local util = require("config.util")

local M = {}

local home = vim.env.HOME
local paths = {
    alacritty = home .. "/.config/alacritty/nvim-theme.toml",
    kitty = home .. "/.config/kitty/nvim-theme.conf",
    ghostty = home .. "/.config/ghostty/themes/nvim-sync",
    tmux = (vim.env.XDG_STATE_HOME or home .. "/.local/state")
        .. "/tmux/palette.sh",
}

local tmux_theme = home .. "/.config/tmux/theme/theme.sh"

-- `normal` ({ fg, bg }) fills in the color a reversed group leaves out, which
-- is what nvim draws: `reverse` with only a bg puts that bg on Normal's fg
local function hl(name, attr, normal)
    local h = vim.api.nvim_get_hl(0, { name = name, link = false })
    if h.reverse then
        attr = attr == "fg" and "bg" or "fg"
        return color.hex(h[attr]) or (normal and normal[attr])
    end
    return color.hex(h[attr])
end

-- ANSI slot -> highlight groups to borrow its fg from, for themes that don't
-- set g:terminal_color_*
local fallback = {
    [1] = { "DiagnosticError", "ErrorMsg" },
    [2] = { "String", "DiagnosticOk" },
    [3] = { "DiagnosticWarn", "WarningMsg" },
    [4] = { "Function", "Directory" },
    [5] = { "Keyword", "Statement" },
    [6] = { "Special", "DiagnosticHint" },
}

-- The tmux bar fills blocks with an accent next to blocks in the ANSI colors,
-- so this takes the first syntax color that can't be mistaken for one of them
local function accent(bg, fg, colors)
    local function rgb(c)
        local n = tonumber(c:sub(2), 16)
        return math.floor(n / 0x10000), math.floor(n / 0x100) % 0x100, n % 0x100
    end
    local function distinct(c)
        local r, g, b = rgb(c)
        if math.max(r, g, b) - math.min(r, g, b) < 0x20 then
            return false -- a gray
        end
        for i = 1, 5 do
            local r2, g2, b2 = rgb(colors[i])
            local far = math.abs(r - r2) + math.abs(g - g2) + math.abs(b - b2)
            if far < 0x30 then
                return false
            end
        end
        return true
    end
    local readable
    for _, group in ipairs({
        "Keyword",
        "Statement",
        "Function",
        "Type",
        "Special",
        "Title",
        "Constant",
    }) do
        local c = hl(group, "fg")
        local ratio = c
            and color.contrast(tonumber(c:sub(2), 16), tonumber(bg:sub(2), 16))
        if ratio and ratio >= 3 then
            if distinct(c) then
                return c
            end
            readable = readable or c
        end
    end
    return distinct(colors[6]) and colors[6] or readable or fg
end

function M.palette()
    local blend = color.blend
    local dark = vim.o.background == "dark"
    local bg = hl("Normal", "bg")
    if bg then
        -- not every theme sets 'background', it may be the previous theme's
        local n = tonumber(bg:sub(2), 16)
        dark = color.contrast(n, 0xffffff) > color.contrast(n, 0x000000)
    end
    bg = bg or (dark and "#000000" or "#ffffff")
    local fg = hl("Normal", "fg") or (dark and "#ffffff" or "#000000")
    local normal = { fg = fg, bg = bg }
    local derived = {
        [0] = dark and blend(fg, bg, 0.2) or fg,
        [7] = dark and blend(bg, fg, 0.15) or blend(fg, bg, 0.25),
        [8] = hl("Comment", "fg") or blend(fg, bg, 0.45),
        [15] = dark and fg or blend(fg, bg, 0.1),
    }
    for i, groups in pairs(fallback) do
        for _, g in ipairs(groups) do
            derived[i] = derived[i] or hl(g, "fg")
        end
        derived[i] = derived[i] or fg
    end

    local colors = {}
    for i = 0, 15 do
        colors[i] = color.hex(vim.g["terminal_color_" .. i])
            or derived[i]
            or colors[i - 8]
    end
    return {
        name = vim.g.colors_name or "unknown",
        bg = bg,
        fg = fg,
        cursor = hl("Cursor", "bg", normal) or fg,
        sel_bg = hl("Visual", "bg", normal) or blend(fg, bg, 0.25),
        sel_fg = hl("Visual", "fg", normal) or fg,
        accent = accent(bg, fg, colors),
        orange = hl("Constant", "fg") or colors[3],
        colors = colors,
    }
end

local render = {}

function render.alacritty(p)
    local c = p.colors
    local names = {
        "black",
        "red",
        "green",
        "yellow",
        "blue",
        "magenta",
        "cyan",
        "white",
    }
    local function block(title, offset)
        local out = { "[colors." .. title .. "]" }
        for i, n in ipairs(names) do
            out[#out + 1] = string.format('%s = "%s"', n, c[i - 1 + offset])
        end
        return table.concat(out, "\n")
    end
    local function pair(title, a, ak, b, bk)
        return string.format(
            '[colors.%s]\n%s = "%s"\n%s = "%s"',
            title,
            ak,
            a,
            bk,
            b
        )
    end
    return table.concat({
        "# Generated by nvim (lua/config/termsync.lua) from "
            .. p.name
            .. ", do not edit",
        pair("primary", p.bg, "background", p.fg, "foreground"),
        pair("selection", p.sel_fg, "text", p.sel_bg, "background"),
        pair("vi_mode_cursor", p.bg, "text", c[4], "cursor"),
        pair("search.matches", p.bg, "foreground", c[8], "background"),
        pair("search.focused_match", p.bg, "foreground", c[2], "background"),
        pair("footer_bar", p.bg, "foreground", c[8], "background"),
        pair("hints.start", p.bg, "foreground", c[3], "background"),
        pair("hints.end", p.bg, "foreground", c[8], "background"),
        block("normal", 0),
        block("bright", 8),
        block("dim", 0),
    }, "\n\n") .. "\n"
end

function render.kitty(p)
    local c = p.colors
    local out = {
        "# Generated by nvim (lua/config/termsync.lua) from "
            .. p.name
            .. ", do not edit",
        "foreground " .. p.fg,
        "background " .. p.bg,
        "selection_foreground " .. p.sel_fg,
        "selection_background " .. p.sel_bg,
        "cursor " .. p.cursor,
        "cursor_text_color " .. p.bg,
        "url_color " .. c[4],
        "active_border_color " .. c[4],
        "inactive_border_color " .. c[8],
        "bell_border_color " .. c[3],
        "active_tab_foreground " .. p.bg,
        "active_tab_background " .. c[4],
        "inactive_tab_foreground " .. p.fg,
        "inactive_tab_background " .. p.bg,
        "tab_bar_background " .. p.bg,
    }
    for i = 0, 15 do
        out[#out + 1] = string.format("color%d %s", i, c[i])
    end
    return table.concat(out, "\n") .. "\n"
end

function render.ghostty(p)
    local out = {
        "# Generated by nvim (lua/config/termsync.lua) from "
            .. p.name
            .. ", do not edit",
        "background = " .. p.bg,
        "foreground = " .. p.fg,
        "cursor-color = " .. p.cursor,
        "cursor-text = " .. p.bg,
        "selection-background = " .. p.sel_bg,
        "selection-foreground = " .. p.sel_fg,
    }
    for i = 0, 15 do
        out[#out + 1] = string.format("palette = %d=%s", i, p.colors[i])
    end
    return table.concat(out, "\n") .. "\n"
end

-- sourced by ~/.config/tmux/theme/theme.sh, which needs lowercase hex colors
function render.tmux(p)
    local c, blend = p.colors, color.blend
    return table.concat({
        "# Generated by nvim (lua/config/termsync.lua), do not edit",
        "NAME=" .. p.name:gsub("[^%w._-]", "_"),
        "BG=" .. p.bg,
        "SURFACE=" .. blend(p.fg, p.bg, 0.12),
        "OVERLAY=" .. blend(p.fg, p.bg, 0.3),
        "FG=" .. p.fg,
        "MUTED=" .. blend(p.fg, p.bg, 0.6),
        "ACCENT=" .. p.accent,
        "RED=" .. c[1],
        "GREEN=" .. c[2],
        "YELLOW=" .. c[3],
        "BLUE=" .. c[4],
        "MAGENTA=" .. c[5],
        "CYAN=" .. c[6],
        "ORANGE=" .. p.orange,
    }, "\n") .. "\n"
end

local running = 0 -- reload commands that haven't finished

local function spawn(cmd, on_done)
    running = running + 1
    vim.system(cmd, { text = true }, function(r)
        if on_done then
            on_done(r)
        end
        running = running - 1
    end)
end

-- alacritty reloads by itself (it watches imported files), kitty and ghostty
-- are told to, but only when running so the AppleScript never launches ghostty
local function reload(changed)
    -- theme.sh does nothing when no tmux server is running
    if changed.tmux and vim.fn.executable(tmux_theme) == 1 then
        spawn({ tmux_theme, "sync" })
    end
    if not (changed.kitty or changed.ghostty) then
        return
    end
    spawn({ "ps", "-axco", "pid=,comm=" }, function(r)
        local ghostty = false
        for line in (r.stdout or ""):gmatch("[^\n]+") do
            local pid, comm = line:match("^%s*(%d+)%s+(.-)%s*$")
            if comm == "kitty" and changed.kitty then
                vim.uv.kill(tonumber(pid), "sigusr1")
            elseif comm == "ghostty" then
                ghostty = true
            end
        end
        if ghostty and changed.ghostty then
            spawn({
                "osascript",
                "-e",
                'tell application "Ghostty" to perform action "reload_config" on terminal 1',
            })
        end
    end)
end

-- The theme picker (<leader>uC) loads a theme for every item the cursor
-- passes, so the terminals wait until it rests on one.
local DELAY = 100 -- ms
local timer = assert(vim.uv.new_timer())
local pending -- palette that hasn't reached the terminals yet

function M.flush()
    timer:stop()
    local p = pending
    if not p then
        return
    end
    pending = nil
    local changed = {}
    for term, path in pairs(paths) do
        changed[term] = util.write_file(path, render[term](p))
    end
    reload(changed)
end

function M.sync()
    -- read now: transparency clears Normal's bg right after this
    pending = M.palette()
    -- the theme's own bg, for code that runs after transparency cleared it
    M.bg = pending.bg
    timer:start(DELAY, 0, vim.schedule_wrap(M.flush))
end

local group = vim.api.nvim_create_augroup("termsync", { clear = true })

-- drop the previous theme's terminal colors, so a theme that doesn't set them
-- falls back to its highlight groups instead of inheriting stale ones
vim.api.nvim_create_autocmd("ColorSchemePre", {
    group = group,
    callback = function()
        for i = 0, 15 do
            vim.g["terminal_color_" .. i] = nil
        end
    end,
})

vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = M.sync,
})

-- quitting right after a switch: nvim has to outlive the reload commands
vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
        M.flush()
        if running > 0 then
            vim.wait(1000, function()
                return running == 0
            end, 10)
        end
    end,
})

return M
