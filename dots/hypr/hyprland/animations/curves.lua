hl.curve("expressiveFastSpatial", {
  type = "bezier",
  points = { { 0.42, 1.4 }, { 0.21, 0.90 } }
})
hl.curve("expressiveDefaultSpatial", {
  type = "bezier",
  points = { { 0.38, 1.15 }, { 0.22, 1.00 } }
})

-- Snappy decel/accel pair
hl.curve("emphasizedDecel", {
  type = "bezier",
  points = { { 0.05, 0.7 }, { 0.1, 1 } }
})
hl.curve("emphasizedAccel", {
  type = "bezier",
  points = { { 0.3, 0 }, { 0.8, 0.15 } }
})

-- Linear-ish
hl.curve("quick", {
  type = "bezier",
  points = { { 0.33, 0 }, { 0.67, 1 } }
})
hl.curve("standardDecel", {
  type = "bezier",
  points = { { 0, 0 }, { 0, 1 } }
})
hl.curve("silky", {
  type = "bezier",
  points = { { 0.65, 0 }, { 0.35, 1 } }
})

-- Menu in/out pair
hl.curve("menuDecel", {
  type = "bezier",
  points = { { 0.16, 1 }, { 0.3, 1 } }
})
hl.curve("menuAccel", {
  type = "bezier",
  points = { { 0.5, 0.02 }, { 0.7, 0.06 } }
})
