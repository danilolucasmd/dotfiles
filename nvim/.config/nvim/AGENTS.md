# nvim config

This config is documented in `nvim/README.md`, at the root of the stow package (two levels above this file, `~/dotfiles/nvim/README.md`). It is kept there rather than here because stow's default ignore list keeps a README out of `$HOME`.

## Keep the README current

Any change to the setup, the keybindings, or the features goes into the README in the same change:

- **Setup**: a plugin added or removed, a new file or folder in the layout, a language server or formatter, an option that changes how things look or behave.
- **Keybindings**: every key added, removed, or rebound, in the keybindings block under its section, in the same `key -> description` format. A new prefix also gets a `group` name in the which-key spec in `lua/plugins/ui.lua`, and a renamed or removed one is updated there too.
- **Features**: anything with behaviour of its own (a custom mode, an explorer action, an integration with herdr or Claude) gets or updates its section under Features, saying what it does and how it is built.

The config is built up deliberately: add only what was asked for, and do not bring back keymaps or features from earlier versions unless asked.
