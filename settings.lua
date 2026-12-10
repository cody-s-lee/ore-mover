data:extend({
  {
    type = "bool-setting",
    name = "ore-mover-always-enabled",
    setting_type = "runtime-global",
    default_value = false,
    order = "a",
  },
  {
    type = "bool-setting",
    name = "ore-mover-loss-enabled",
    setting_type = "runtime-global",
    default_value = true,
    order = "b",
  },
  {
    type = "int-setting",
    name = "ore-mover-tile-cost",
    setting_type = "runtime-global",
    default_value = 5000,
    minimum_value = 100,
    maximum_value = 65000,
    order = "c",
  },
  {
    type = "int-setting",
    name = "ore-mover-max-tiles",
    setting_type = "runtime-global",
    default_value = 20000,
    minimum_value = 1,
    maximum_value = 200000,
    order = "d",
  },
})
