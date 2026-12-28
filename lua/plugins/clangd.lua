return {
    "neovim/nvim-lspconfig",
    opts = {
        servers = {
            clangd = {
                -- replaces LazyVim's list, so its flags are repeated here
                cmd = {
                    "clangd",
                    "--query-driver=/opt/homebrew/bin/g++-*",
                    "--background-index",
                    "--clang-tidy",
                    "--header-insertion=iwyu",
                    "--completion-style=detailed",
                    "--function-arg-placeholders",
                    "--fallback-style=llvm",
                    "--log=error", -- it logs every request by default
                },
            },
        },
    },
}
