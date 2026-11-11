return {
  cmd = {
    "clangd",
    "--background-index",
    "--completion-style=detailed",
    "--limit-results=0",
    "--header-insertion=never",
    "--fallback-style=llvm",
    "--query-driver=/home/rub/.arduino15/packages/arduino/tools/avr-gcc/*/bin/avr-*",
  },
  filetypes = { "c", "cpp", "objc", "objcpp", "cuda", "arduino" },
  root_markers = {
    "compile_commands.json",
    "compile_flags.txt",
    ".clangd",
    ".clang-tidy",
    ".clang-format",
    "Makefile",
    ".git",
  },
  init_options = {
    clangdFileStatus = true,
  },
}
