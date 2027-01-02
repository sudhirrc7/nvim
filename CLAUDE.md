# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A personal Neovim (0.12+) config built on top of LazyVim. LazyVim supplies the
base (LSP, completion, formatting, pickers, default keymaps/autocmds); this repo
layers custom keymaps, a theme/terminal-sync system, switchable UI styles and a
competitive programming runner (`lua/cp/`). `README.md` is the user-facing doc
and lists every custom keymap, so keep it in sync when keymaps or features change.

## Commands

There is no build or test suite. Useful checks:

- Format Lua: `stylua lua/` (config in `stylua.toml`: 4-space indent, 80 cols;
  stylua is installed via Mason at `~/.local/share/nvim/mason/bin/stylua`)
- Check the config loads without errors: `nvim --headless +qa`
- Sync plugins to `lazy-lock.json`: `nvim --headless "+Lazy! sync" +qa`
- Enabled LazyVim extras (language support, etc.) are listed in `lazyvim.json`,
  edited through `:LazyExtras` rather than by hand.

## Architecture

### Load order

`init.lua` → `config/lazy.lua` sets up lazy.nvim with LazyVim + `import =
"plugins"` (every file in `lua/plugins/` is a lazy.nvim spec; `defaults.lazy =
true`). LazyVim then auto-loads `config/options.lua` (early) and
`config/keymaps.lua` / `config/autocmds.lua` (on `VeryLazy`). These files
override/extend LazyVim's defaults rather than replacing them.

- `config/options.lua` ends by requiring `config.termsync` and then
  `config.transparency`. **Order matters**: both register `ColorScheme`
  autocmds before the startup colorscheme loads, and termsync must read the
  theme's `Normal` bg before transparency clears it.
- `config/keymaps.lua` ends with `require("cp").setup()`, which registers all
  `<leader>i*` CP runner keymaps.

### Large files (`config/largefile.lua`)

Snacks' bigfile turns treesitter and LSP off above 1.5 MB. This covers what is
below that, required from `config/autocmds.lua`:

- Over 5000 lines: Neovim's own indent script replaces treesitter's
  `indentexpr`, and Markdown isn't formatted on save (`<leader>cf` still works).
- Any line over 50 KB makes the file a `bigfile`.

`queries/markdown/injections.scm` replaces the stock query to leave out
`injection.combined`, which re-scans the whole file on every key. Don't add
`TextChangedI`/`CursorMovedI` work that reads the whole buffer.

### Persistent state (`config/util.lua`)

Choices that survive restarts are plain files in `stdpath("state")`, via
`util.read_state` / `util.write_state`. `util.styles(state_name, list)` wraps a
list of `{ name = ... }` style tables with a remembered current index and
`next()`/`set()`; it backs the lualine styles (`plugins/lualine.lua`), Snacks
explorer layouts (`plugins/snacks.lua`), Snacks picker layouts
(`plugins/snacks-picker-styles.lua`) and blink.cmp menu styles
(`plugins/blink.lua`, which bakes the saved style into opts and patches the live
windows when cycling), the CP runner's looks (`cp/ui/init.lua`) and cursor
shapes (`config/cursor.lua`, applied from `config/options.lua` at startup). New
switchable styles should follow this pattern.

### Colorscheme pipeline

- The `ColorScheme` autocmd in `config/autocmds.lua` saves `last_colorscheme`;
  LazyVim's `colorscheme` option in `config/lazy.lua` restores it (fallback
  `catppuccin-mocha`).
- `plugins/themes.lua` holds every theme except catppuccin
  (`plugins/catppuccin.lua`), all lazy-loaded. Themes should keep their own
  `transparent` options off — transparency is handled globally.
  Eight themes are local dev plugins loaded via `dir = "~/personal/..."`
  (`farblue.nvim`, `neonprism.nvim`, `poimandres.nvim`, `casey.nvim`,
  `solenized.nvim`, `oldrose.nvim`, `cursordark.nvim`, `smilebasic.nvim`).
  `smilebasic` also sets 'statuscolumn' (zero-padded SmileBASIC line numbers;
  it falls back to the previous statuscolumn under other themes) and adds
  `eol:↵` to 'listchars' while active.
- `config/transparency.lua` clears `bg` on a fixed list of highlight groups on
  every `ColorScheme` event (skipping low-contrast "badge" groups); toggling
  just reloads the current colorscheme.
- `config/termsync.lua` derives a 16-color ANSI palette from
  `g:terminal_color_*` (falling back to highlight groups) and writes theme
  files for kitty, Alacritty and Ghostty under `~/.config/`, then live-reloads
  running terminals. The palette is read on `ColorScheme`, but files and
  reloads wait 100 ms, because the theme picker loads a theme per cursor move.
  It also writes `~/.local/state/tmux/palette.sh` (`render.tmux`, with a few
  shades and an accent a terminal has no slot for) and runs
  `~/.config/tmux/theme/theme.sh sync`, which redraws the tmux status bar.
  `config/color.lua` has the shared hex/blend/contrast helpers.
- Plugins that compute colors from the theme (e.g. lualine styles) must
  recompute on `ColorScheme`, since themes switch at runtime.

### Dashboard (`lua/onepiece/`)

`plugins/snacks.lua` gives Snacks' dashboard a `sections` function, which Snacks
calls on every render and resize. It must not be named `lua/dashboard/`: Snacks
reports a loaded `dashboard` module as a conflict.

- `init.lua` — picks one, two or three panes from the window size, then `fit()`
  applies shrink/grow steps until the blocks fit. It compares layouts with
  `heights`, so **an entry there must match the number of lines its block in
  `blocks` returns**. Rows go to Snacks as one plain string and are colored by
  `highlight()` with extmarks, because Snacks' per-chunk formatting is slow.
- `art.lua` — palettes and the list of artworks (`util.styles`), drawn with
  `config/pixels.lua` (half-block pixels, shared with the CP styles).
  `sprites/*.lua` hold the pixel grids, one character per pixel.
- `log.lua` — launch log (`onepiece_log` in the state dir, written by
  `config/autocmds.lua` after startup), birthdays, quotes and calendar math.

The first render runs before the first paint: don't load plugins in it. File
icons wait for `VeryLazy` for that reason.

### CP runner (`lua/cp/`)

- `config.lua` — time/output limits, Competitive Companion port, and the
  `LANGS` table (`build(file, out)` / `run(file, out)` / `native`). Add a
  language here.
- `files.lua` — discovery of test pairs next to the solution (`input.txt` ↔
  `output.txt`, `inputN.txt` ↔ `outputN.txt`).
- `run.lua` — compiles once per run, runs every test (only run time is timed),
  generates outputs or checks against expected.
- `report.lua` — the result window and its building blocks (`builder()`, diffs,
  statuses/signals from `config.lua`).
- `views.lua` — state and buffer-local keymaps of the test panel and floating
  editor. The windows themselves come from the current style.
- `ui/` — the styles (`<leader>iu`). `ui/init.lua` lists them and documents the
  functions each has to provide. `classic.lua`, `arcade.lua`, `grand_line.lua`,
  `mission.lua` and `daily.lua` are loaded on first use. Shared parts: `kit.lua`
  (cards, toasts, animations, columns, `dock()`/`screen()` layouts, and `skin()`
  for styles with fixed colors of their own), `canvas.lua` (braille drawing) and
  `print.lua` (headline font, halftone duck).
  Don't run timers while tests run: redraws would end up in the measured time.
  `run.lua` redraws before it starts the next test instead.
- `companion.lua` — local TCP listener for the Competitive Companion browser
  extension; imported samples replace existing tests.
- `init.lua` — keymap registration only.

Some keymaps shell out to `fish` functions (e.g. `cppfolders`, the tmux
sessionizer), so they assume fish is installed.
