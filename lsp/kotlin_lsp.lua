-- Kotlin LSP for Neovim: use JetBrains kotlin_lsp (Mason package `kotlin-lsp`, binary
-- `intellij-server`). Do not enable fwcd `kotlin_language_server` on modern Gradle/Kotlin
-- (e.g. Kotlin 2.2+ / Gradle 9): its embedded Kotlin 2.1 cannot read stdlib 2.3 metadata.
--
-- Pre-release JetBrains builds expire; if the client dies immediately, check the log for
-- "This build of kotlin-server has expired" and run `:MasonInstall kotlin-lsp`, then
-- `:KlsRestart`.
local anchor = require('facets.anchor')

return {
  filetypes = { 'kotlin', 'kotlin.gradle' },
  cmd = { anchor.mason_bin('intellij-server'), '--stdio' },
  cmd_env = vim.fn.environ(),
}