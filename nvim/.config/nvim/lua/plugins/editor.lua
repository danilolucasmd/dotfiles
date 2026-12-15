require("mini.pairs").setup()

-- LazyVim's gs* prefix, kept so the muscle memory carries over. Only add,
-- delete and replace are wanted; the rest are set to "" so mini.surround does
-- not claim its stock s* keys for them.
require("mini.surround").setup({
  mappings = {
    add = "gsa",
    delete = "gsd",
    replace = "gsr",
    find = "",
    find_left = "",
    highlight = "",
    update_n_lines = "",
  },
})
