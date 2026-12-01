//// The drawings that a browser with no saved library starts with: each one's
//// name and source.

pub const all = [
  #(
    "fan",
    "fn draw(shape_slider: Int) -> List(Path) {
  fan(30, Point(-200, -200))
}

fn fan(n: Int, start: Point) -> List(Path) {
  case n > 0 {
    True -> [Path(Line(start, Point(n * 10, 200)), 0, 30, 3), ..fan(n - 1, start)]
    False -> []
  }
}
",
  ),
  #(
    "square_spiral",
    "fn draw(shape_slider: Int) -> List(Path) {
  let turns = 20 + shape_slider / 4
  spiral(Point(0, 0), Point(1, 0), 0, turns)
}

fn spiral(p: Point, d: Point, i: Int, n: Int) -> List(Path) {
  case i == n {
    True -> []
    False -> {
      let len = { i / 2 + 1 } * 24
      let q = Point(p.x + d.x * len, p.y + d.y * len)
      [
        Path(Line(p, q), i * 3, i * 3 + 3, 3),
        ..spiral(q, Point(0 - d.y, d.x), i + 1, n)
      ]
    }
  }
}
",
  ),
  #(
    "string_art",
    "fn draw(shape_slider: Int) -> List(Path) {
  let n = 8 + shape_slider / 10
  list.flatten([
    quadrant(1, 1, n, 0),
    quadrant(-1, 1, n, n + 1),
    quadrant(-1, -1, n, { n + 1 } * 2),
    quadrant(1, -1, n, { n + 1 } * 3),
  ])
}

fn quadrant(sx: Int, sy: Int, n: Int, base: Int) -> List(Path) {
  strings(0, sx, sy, n, base)
}

fn strings(i: Int, sx: Int, sy: Int, n: Int, base: Int) -> List(Path) {
  case i > n {
    True -> []
    False -> {
      let a = Point(sx * 420 * i / n, 0)
      let b = Point(0, sy * 420 * { n - i } / n)
      let t = { base + i } * 2
      [Path(Line(a, b), t, t + 8, 2), ..strings(i + 1, sx, sy, n, base)]
    }
  }
}
",
  ),
  #(
    "tree",
    "fn draw(shape_slider: Int) -> List(Path) {
  let depth = 4 + shape_slider / 20
  branch(Point(0, 420), Point(0, -220), 0, depth)
}

fn branch(p: Point, d: Point, level: Int, depth: Int) -> List(Path) {
  case level == depth {
    True -> []
    False -> {
      let q = Point(p.x + d.x, p.y + d.y)
      let left = Point({ d.x - d.y } / 2, { d.y + d.x } / 2)
      let right = Point({ d.x + d.y } / 2, { d.y - d.x } / 2)
      [
        Path(Line(p, q), level * 4, level * 4 + 4, depth - level),
        ..list.append(
          branch(q, left, level + 1, depth),
          branch(q, right, level + 1, depth),
        )
      ]
    }
  }
}
",
  ),
  #(
    "star",
    "fn draw(shape_slider: Int) -> List(Path) {
  let r = 140 + shape_slider
  // 5-point star: connect every second outer tip.
  let tips = [
    Point(0, 0 - r),
    Point(r * 95 / 100, 0 - r * 31 / 100),
    Point(r * 59 / 100, r * 81 / 100),
    Point(0 - r * 59 / 100, r * 81 / 100),
    Point(0 - r * 95 / 100, 0 - r * 31 / 100),
  ]
  star_edges(tips, 0)
}

fn star_edges(tips: List(Point), i: Int) -> List(Path) {
  case i >= 5 {
    True -> []
    False -> {
      let a = tip_at(tips, i)
      let b = tip_at(tips, { i + 2 } % 5)
      [
        seg(a.x, a.y, b.x, b.y, i * 4, i * 4 + 6, 4),
        ..star_edges(tips, i + 1)
      ]
    }
  }
}

fn tip_at(tips: List(Point), i: Int) -> Point {
  case tips {
    [p, ..rest] ->
      case i == 0 {
        True -> p
        False -> tip_at(rest, i - 1)
      }
    [] -> Point(0, 0)
  }
}
",
  ),
  #(
    "christmas_tree",
    "fn draw(shape_slider: Int) -> List(Path) {
  let layers = 3 + shape_slider / 35
  list.flatten([
    trunk(),
    tree_layers(0, layers),
    star_top(),
  ])
}

fn trunk() -> List(Path) {
  [
    seg(-30, 280, 30, 280, 0, 4, 5),
    seg(30, 280, 30, 360, 4, 8, 5),
    seg(30, 360, -30, 360, 8, 12, 5),
    seg(-30, 360, -30, 280, 12, 16, 5),
  ]
}

fn tree_layers(i: Int, n: Int) -> List(Path) {
  case i >= n {
    True -> []
    False -> {
      let w = 90 + i * 55
      let top = -40 + i * 90
      let bot = top + 110
      list.append(
        [
          seg(0, top, w, bot, 16 + i * 10, 20 + i * 10, 4),
          seg(w, bot, 0 - w, bot, 20 + i * 10, 24 + i * 10, 4),
          seg(0 - w, bot, 0, top, 24 + i * 10, 28 + i * 10, 4),
        ],
        tree_layers(i + 1, n),
      )
    }
  }
}

fn star_top() -> List(Path) {
  [
    seg(0, -120, 18, -70, 50, 54, 3),
    seg(18, -70, -18, -70, 54, 58, 3),
    seg(-18, -70, 0, -120, 58, 62, 3),
  ]
}
",
  ),
  #(
    "snowflake",
    "fn draw(shape_slider: Int) -> List(Path) {
  let arms = 6
  let len = 160 + shape_slider
  list.flatten(list.map(list.range(0, arms - 1), fn(i) {
    snow_arm(i, arms, len)
  }))
}

fn snow_arm(i: Int, arms: Int, len: Int) -> List(Path) {
  let tip = arm_tip(i, arms, len)
  let mid = Point(tip.x / 2, tip.y / 2)
  let t0 = i * 12
  list.append(
    [
      seg(0, 0, tip.x, tip.y, t0, t0 + 6, 3),
    ],
    list.append(
      side_branch(mid, tip, t0 + 6, 1),
      side_branch(mid, tip, t0 + 9, 0 - 1),
    ),
  )
}

fn side_branch(mid: Point, tip: Point, t: Int, side: Int) -> List(Path) {
  let dx = tip.x - mid.x
  let dy = tip.y - mid.y
  // Perpendicular-ish offset using integer swap/negate.
  let bx = mid.x + side * dy / 2
  let by = mid.y - side * dx / 2
  [seg(mid.x, mid.y, bx, by, t, t + 4, 2)]
}

fn arm_tip(i: Int, arms: Int, len: Int) -> Point {
  // 6-fold directions with integer approximations of cos/sin.
  case i % arms {
    0 -> Point(len, 0)
    1 -> Point(len / 2, len * 87 / 100)
    2 -> Point(0 - len / 2, len * 87 / 100)
    3 -> Point(0 - len, 0)
    4 -> Point(0 - len / 2, 0 - len * 87 / 100)
    _ -> Point(len / 2, 0 - len * 87 / 100)
  }
}
",
  ),
]
