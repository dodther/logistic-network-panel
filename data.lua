data:extend({
  {
    type = "custom-input",
    name = "lnp-toggle-panel",
    key_sequence = "CONTROL + L",
    action = "lua",
  },
  {
    type = "shortcut",
    name = "lnp-toggle-panel",
    order = "e[lnp]",
    action = "lua",
    associated_control_input = "lnp-toggle-panel",
    icon = "__base__/graphics/icons/storage-chest.png",
    small_icon = "__base__/graphics/icons/storage-chest.png",
    icon_size = 64,
  },
})
