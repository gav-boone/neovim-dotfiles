-- Vertical ruler showing how wide your code is.
--
-- Drawn as a thin glyph (U+258F, a one-eighth-wide bar) at the left edge of
-- column `width + 1`, i.e. exactly at the end of column `width`. It is colored
-- like the line numbers (LineNr foreground), dimmed by `dim`. The glyph is only drawn on lines
-- that are not wider than the ruler, so it never hides code.
--
-- Edit `width` to change the default, or set `enabled = false` to start with
-- it hidden. Runtime control: :Ruler [N|on|off|toggle]  (no argument prints
-- the state)

local M = {
    width = 80,
    enabled = true,
    glyph = "▏",
    -- How much of the line-number color to keep, 0..1. 1 = same as line
    -- numbers, lower = fainter (blended toward the background).
    dim = 0.7,
}

local ns = vim.api.nvim_create_namespace("ruler")

-- Same foreground as line numbers, no background of its own. Re-applied on
-- every :colorscheme because that clears user highlight groups.
local function blend(fg, bg, keep)
    local function ch(c, shift) return math.floor(c / 2 ^ shift) % 256 end
    local out = 0
    for _, shift in ipairs({ 16, 8, 0 }) do
        local v = math.floor(ch(fg, shift) * keep + ch(bg, shift) * (1 - keep) + 0.5)
        out = out + v * 2 ^ shift
    end
    return out
end

local function set_highlight()
    local lnr = vim.api.nvim_get_hl(0, { name = "LineNr", link = false })
    local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
    local fg = lnr.fg
    if fg then
        -- Transparent themes have no Normal bg; assume the terminal matches
        -- 'background'.
        local bg = normal.bg or (vim.o.background == "light" and 0xFFFFFF or 0x000000)
        fg = blend(fg, bg, M.dim)
    end
    vim.api.nvim_set_hl(0, "RulerLine", { fg = fg, ctermfg = lnr.ctermfg })
end

local function redraw()
    vim.cmd("redraw!")
end

local function status()
    vim.notify(M.enabled and ("Ruler after column " .. M.width) or "Ruler off")
end

function M.setup()
    set_highlight()
    vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("RulerHighlight", { clear = true }),
        callback = set_highlight,
    })

    -- Ephemeral extmarks, recomputed for the visible lines on every redraw, so
    -- the ruler follows scrolling, edits and horizontal scroll without any
    -- bookkeeping.
    vim.api.nvim_set_decoration_provider(ns, {
        on_win = function(_, win, buf, top, bot)
            if not M.enabled or vim.bo[buf].buftype ~= "" then
                return false
            end
            local lines = vim.api.nvim_buf_get_lines(buf, top, bot + 1, false)
            local leftcol = vim.api.nvim_win_call(win, function()
                return vim.fn.winsaveview().leftcol
            end)
            local col = M.width - leftcol
            if col < 0 or col >= vim.api.nvim_win_get_width(win) then
                return false
            end
            for i, line in ipairs(lines) do
                if vim.fn.strdisplaywidth(line) <= M.width then
                    vim.api.nvim_buf_set_extmark(buf, ns, top + i - 1, 0, {
                        virt_text = { { M.glyph, "RulerLine" } },
                        virt_text_win_col = col,
                        hl_mode = "combine",
                        ephemeral = true,
                    })
                end
            end
        end,
    })

    vim.api.nvim_create_user_command("Ruler", function(opts)
        local arg = opts.args
        if arg == "" then
            return status()
        elseif arg == "off" then
            M.enabled = false
        elseif arg == "on" then
            M.enabled = true
        elseif arg == "toggle" then
            M.enabled = not M.enabled
        else
            local n = tonumber(arg)
            if not n or n < 1 or n ~= math.floor(n) then
                vim.notify("Ruler: expected a positive integer, on, off or toggle", vim.log.levels.ERROR)
                return
            end
            M.width = n
            M.enabled = true
        end
        redraw()
        status()
    end, {
        nargs = "?",
        complete = function() return { "on", "off", "toggle" } end,
        desc = "Set the vertical ruler column (N, on, off, toggle)",
    })
end

return M
