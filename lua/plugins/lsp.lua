return {
    "neovim/nvim-lspconfig",
    opts = {
        -- LSP folds are computed again for the whole file after every edit;
        -- treesitter folds are used instead
        folds = { enabled = false },
        servers = {
            -- without this it logs a warning on every edit outside a project
            taplo = { cmd_env = { RUST_LOG = "error" } },
        },
    },
}
