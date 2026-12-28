return {
    "folke/noice.nvim",
    enabled = true,
    opts = {
        cmdline = {
            view = "cmdline",
        },
        lsp = {
            progress = {
                enabled = false,
            },
            -- Noice handles each server's hover reply on its own, so without
            -- this, K in tsx notifies "No information available" for Tailwind
            -- even when the TypeScript server has docs to show.
            hover = {
                silent = true,
            },
        },
        presets = {
            lsp_doc_border = true,
        },
    },
}
