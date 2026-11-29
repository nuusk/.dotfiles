-- Use a global markdownlint config (disables the noisy line-length rule).
-- Project-level .markdownlint* files still override it.
return {
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters = {
        ["markdownlint-cli2"] = {
          args = { "-", "--config", vim.fn.expand("~/.config/markdownlint/.markdownlint.yaml") },
        },
      },
    },
  },
}
