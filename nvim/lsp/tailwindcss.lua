-- Only in projects that have Tailwind, rather than attaching to every HTML,
-- CSS and TSX file on the machine.
return {
  cmd = { "tailwindcss-language-server.cmd", "--stdio" },
  filetypes = { "html", "css", "javascriptreact", "typescriptreact" },
  root_markers = {
    "tailwind.config.js",
    "tailwind.config.cjs",
    "tailwind.config.mjs",
    "tailwind.config.ts",
    "postcss.config.js",
    "postcss.config.cjs",
    "postcss.config.mjs",
  },
  workspace_required = true,
}
