//// Animator -- an application for program-generated drawings.

import builtins
import data
import drawing
import editor
import errors
import examples
import gleam/dynamic/decode
import gleam/float
import gleam/int
import gleam/json
import gleam/list
import gleam/result
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/element/svg
import lustre/event
import parser
import pitch
import render.{type RenderPath, RenderPath}
import shape.{type Path, type Point, Point}

/// localStorage key for the whole drawing library.
const library_key = "library"

/// localStorage key for the name of the drawing currently open.
const current_key = "current"

const new_drawing_source = "fn draw(shape_slider: Int) -> List(Path) {\n  []\n}\n"

/// Your app's public address, once you've deployed it in Problem 13, such as
/// "https://your-username.github.io/animator/".
pub const public_url = "https://jdiaz0429.github.io/animator/"

/// Set to True if you would like your app's URL included in the course gallery.
pub const include_app_in_gallery = False

/// A link to your video from Problem 14, which anyone with the link can watch.
pub const video_url = ""

/// Set to True if you would like your video included in the course gallery.
pub const include_video_in_gallery = False

// ── Model ──────────────────────────────────────────────────────────────────────

pub type Model {
  Model(
    // The code in the editor.
    source: String,
    // Name of the drawing currently open in the editor.
    current: String,
    // All drawings: each #(name, source).
    drawings: List(#(String, String)),
    // Whether the code editor is shown.
    code_open: Bool,
    // Value passed to draw as shape_slider, in [0, 100].
    shape_slider: Int,
    // Animation speed multiple (1.0 = normal); negatives play backward.
    speed: Float,
    // When True, only the unlocked prefix of the drawing is sent to the canvas.
    game_mode: Bool,
    // Tenths of the drawing's total duration that are unlocked, in [0, 10].
    seconds_unlocked: Int,
    pitch_state: PitchState,
    ball_progress: Float,
    // Whether the batter already swung at the current pitch.
    swung_this_pitch: Bool,
    // Pitch flight time in ms; speeds up after hits, floored near 700.
    pitch_duration_ms: Int,
    // Consecutive PERFECT swings (resets on GOOD/MISS or after a streak bonus).
    perfect_streak: Int,
    hits: Int,
    misses: Int,
    best_streak: Int,
    // Brief CSS flash after a PERFECT swing.
    perfect_flash: Bool,
    message: String,
    output: String,
  )
}

pub type PitchState {
  Waiting
  Pitching
  Result
}

pub type TimingQuality {
  Perfect
  Good
  Miss
}

pub type Msg {
  SetCode(String)
  SetShapeSlider(Int)
  SetSpeed(Float)
  SelectDrawing(String)
  SetGameMode(Bool)
  BumpSeconds(Int)
  PitchTick(Float)
  PitchDone
  StartPitch
  Swing
  ResetUnlock
  Noop

  // Layout controls
  ToggleCode
}

const base_pitch_ms = 1500

const min_pitch_ms = 700

// ── Init ───────────────────────────────────────────────────────────────────────

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let #(drawings, name, source) = load_startup()
  #(
    Model(
      source: source,
      current: name,
      drawings: drawings,
      code_open: True,
      shape_slider: 0,
      speed: 1.0,
      game_mode: False,
      seconds_unlocked: 0,
      pitch_state: Waiting,
      ball_progress: 0.0,
      swung_this_pitch: False,
      pitch_duration_ms: base_pitch_ms,
      perfect_streak: 0,
      hits: 0,
      misses: 0,
      best_streak: 0,
      perfect_flash: False,
      message: "",
      output: "",
    ),
    // Effects that happen automatically at the start go here.
    effect.batch([
      editor.mount(source, SetCode),
      effect.from(fn(dispatch) { dispatch(SetCode(source)) }),
    ]),
  )
}

/// Load the saved library and current drawing, or fall back to the examples.
fn load_startup() -> #(List(#(String, String)), String, String) {
  case data.storage_get(library_key) {
    Error(_) -> from_examples()
    Ok(raw) ->
      case parse_library(raw) {
        Error(_) | Ok([]) -> from_examples()
        Ok(drawings) -> {
          let name = case data.storage_get(current_key) {
            Ok(saved) ->
              case list.key_find(drawings, saved) {
                Ok(_) -> saved
                Error(_) -> default_name(drawings)
              }
            Error(_) -> default_name(drawings)
          }
          let assert Ok(source) = list.key_find(drawings, name)
          #(drawings, name, source)
        }
      }
  }
}

fn from_examples() -> #(List(#(String, String)), String, String) {
  let drawings = examples.all
  let name = default_name(drawings)
  let assert Ok(source) = list.key_find(drawings, name)
  #(drawings, name, source)
}

fn default_name(drawings: List(#(String, String))) -> String {
  let assert Ok(#(name, _)) = list.first(drawings)
  name
}

fn drawing_decoder() -> decode.Decoder(#(String, String)) {
  use name <- decode.field("name", decode.string)
  use source <- decode.field("source", decode.string)
  decode.success(#(name, source))
}

fn parse_library(
  raw: String,
) -> Result(List(#(String, String)), Nil) {
  case json.parse(raw, using: decode.list(drawing_decoder())) {
    Ok(drawings) -> Ok(drawings)
    Error(_) -> Error(Nil)
  }
}

/// Persist the library and which drawing is open. Sources are plain JSON strings
/// so tests can find the text the user typed.
fn save_state(drawings: List(#(String, String)), current: String) -> Nil {
  drawings
  |> json.array(fn(entry) {
    let #(name, source) = entry
    json.object([
      #("name", json.string(name)),
      #("source", json.string(source)),
    ])
  })
  |> json.to_string
  |> fn(value) { data.storage_set(library_key, value) }
  data.storage_set(current_key, current)
}

// Parse and evaluate a draw function at the given shape-slider value, returning
// the rendered paths on success, or a human-readable message on failure.
fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      // Convert Error(EvalError) to Error(String) with a useful error message.
      |> result.map_error(errors.error_message)
  }
}

// ── Update ─────────────────────────────────────────────────────────────────────

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    // After each keystroke: update the current drawing, save, and redraw.
    // Saving always runs, even when the code does not parse.
    SetCode(text) -> {
      let drawings = list.key_set(model.drawings, model.current, text)
      save_state(drawings, model.current)
      #(
        redraw(Model(..model, source: text, drawings: drawings)),
        effect.none(),
      )
    }

    // Shape slider moved: re-run draw with the new value.
    SetShapeSlider(n) -> #(
      redraw(Model(..model, shape_slider: n)),
      effect.none(),
    )

    // Speed slider moved: update the animation clock rate.
    SetSpeed(rate) -> {
      render.set_speed(rate)
      #(Model(..model, speed: rate), effect.none())
    }

    SetGameMode(True) -> {
      let model =
        redraw(
          Model(
            ..model,
            game_mode: True,
            pitch_duration_ms: base_pitch_ms,
            perfect_flash: False,
          ),
        )
      begin_pitch(model)
    }

    SetGameMode(False) -> {
      pitch.cancel()
      #(
        redraw(
          Model(
            ..model,
            game_mode: False,
            pitch_state: Waiting,
            ball_progress: 0.0,
            swung_this_pitch: False,
            perfect_flash: False,
            message: "",
          ),
        ),
        effect.none(),
      )
    }

    BumpSeconds(delta) -> {
      let n = int.clamp(model.seconds_unlocked + delta, min: 0, max: 10)
      #(redraw(Model(..model, seconds_unlocked: n)), effect.none())
    }

    PitchTick(progress) -> #(
      Model(..model, ball_progress: progress, pitch_state: Pitching),
      effect.none(),
    )

    PitchDone -> {
      let message = case model.swung_this_pitch {
        True -> model.message
        False -> "Pitch complete"
      }
      #(
        Model(
          ..model,
          ball_progress: 1.0,
          pitch_state: Result,
          message: message,
          perfect_flash: False,
        ),
        pitch.after(700, StartPitch),
      )
    }

    StartPitch ->
      case model.game_mode {
        False -> #(model, effect.none())
        True -> begin_pitch(model)
      }

    // One swing per pitch, only while the ball is in flight.
    Swing ->
      case model.pitch_state, model.swung_this_pitch {
        Pitching, False -> #(apply_swing(model), effect.none())
        _, _ -> #(model, effect.none())
      }

    ResetUnlock -> {
      pitch.cancel()
      let model =
        redraw(
          Model(
            ..model,
            seconds_unlocked: 0,
            pitch_duration_ms: base_pitch_ms,
            perfect_flash: False,
            message: "Pitching…",
          ),
        )
      begin_pitch(model)
    }

    Noop -> #(model, effect.none())

    // Empty value: prompt for a new drawing name. Other values open that drawing.
    SelectDrawing("") ->
      case data.prompt_drawing_name() {
        "" -> #(model, effect.none())
        name -> {
          let source = new_drawing_source
          let drawings = list.key_set(model.drawings, name, source)
          save_state(drawings, name)
          #(
            redraw(
              Model(..model, current: name, source: source, drawings: drawings),
            ),
            editor.mount(source, SetCode),
          )
        }
      }

    SelectDrawing(name) ->
      case list.key_find(model.drawings, name) {
        Ok(source) -> {
          save_state(model.drawings, name)
          #(
            redraw(Model(..model, current: name, source: source)),
            editor.mount(source, SetCode),
          )
        }
        Error(_) -> #(model, effect.none())
      }
  }
}

fn begin_pitch(model: Model) -> #(Model, Effect(Msg)) {
  #(
    Model(
      ..model,
      pitch_state: Pitching,
      ball_progress: 0.0,
      swung_this_pitch: False,
      perfect_flash: False,
      message: "Pitching…",
    ),
    pitch.start(model.pitch_duration_ms, PitchTick, PitchDone),
  )
}

/// Hit zone is [0.85, 0.95]; the center band is PERFECT, the edges GOOD.
fn timing_quality(progress: Float) -> TimingQuality {
  case progress >=. 0.85 && progress <=. 0.95 {
    False -> Miss
    True ->
      case progress >=. 0.885 && progress <=. 0.915 {
        True -> Perfect
        False -> Good
      }
  }
}

fn speed_up_pitch(duration_ms: Int) -> Int {
  int.max(min_pitch_ms, duration_ms - 100)
}

fn unlock_message(seconds: Int, fallback: String) -> String {
  case seconds >= 10 {
    True -> "FULL ANIMATION UNLOCKED"
    False -> fallback
  }
}

fn apply_swing(model: Model) -> Model {
  case timing_quality(model.ball_progress) {
    Miss ->
      Model(
        ..model,
        swung_this_pitch: True,
        perfect_streak: 0,
        misses: model.misses + 1,
        perfect_flash: False,
        message: "MISS!",
      )

    Good -> {
      let unlocked = int.min(model.seconds_unlocked + 1, 10)
      redraw(
        Model(
          ..model,
          seconds_unlocked: unlocked,
          swung_this_pitch: True,
          perfect_streak: 0,
          hits: model.hits + 1,
          pitch_duration_ms: speed_up_pitch(model.pitch_duration_ms),
          perfect_flash: False,
          message: unlock_message(unlocked, "GOOD!"),
        ),
      )
    }

    Perfect -> {
      let streak = model.perfect_streak + 1
      let bonus = streak >= 2
      let gained = case bonus {
        True -> 2
        False -> 1
      }
      let unlocked = int.min(model.seconds_unlocked + gained, 10)
      let next_streak = case bonus {
        True -> 0
        False -> streak
      }
      let best = int.max(model.best_streak, streak)
      let fallback = case bonus {
        True -> "PERFECT! BONUS SECOND"
        False -> "PERFECT!"
      }
      redraw(
        Model(
          ..model,
          seconds_unlocked: unlocked,
          swung_this_pitch: True,
          perfect_streak: next_streak,
          hits: model.hits + 1,
          best_streak: best,
          pitch_duration_ms: speed_up_pitch(model.pitch_duration_ms),
          perfect_flash: True,
          message: unlock_message(unlocked, fallback),
        ),
      )
    }
  }
}

// Run the current source at the current shape_slider and push paths to the canvas.
// On failure, keep the code visible, show the error, and clear the canvas.
fn redraw(model: Model) -> Model {
  case run_source(model.shape_slider, model.source) {
    Ok(paths) -> {
      paths
      |> list.map(fn(path) { render.render_path(path, "white") })
      |> gate_drawing(model)
      |> render.set_drawing
      Model(..model, output: "")
    }
    Error(msg) -> {
      render.set_drawing([])
      Model(..model, output: msg)
    }
  }
}

/// When game_mode is off, pass paths through. When on, keep only the unlocked
/// time prefix (by truncating geometry — not just clamping end).
fn gate_drawing(paths: List(RenderPath), model: Model) -> List(RenderPath) {
  case model.game_mode {
    False -> paths
    True -> {
      let total = max_path_end(paths)
      let cutoff = total *. int.to_float(model.seconds_unlocked) /. 10.0
      apply_cutoff(paths, cutoff)
    }
  }
}

fn max_path_end(paths: List(RenderPath)) -> Float {
  list.fold(paths, 0.0, fn(acc, path) {
    case path.end >. acc {
      True -> path.end
      False -> acc
    }
  })
}

fn apply_cutoff(
  paths: List(RenderPath),
  cutoff: Float,
) -> List(RenderPath) {
  list.filter_map(paths, fn(path) {
    case path.end <=. cutoff {
      True -> Ok(path)
      False ->
        case path.start >=. cutoff {
          True -> Error(Nil)
          False -> Ok(truncate_render_path(path, cutoff))
        }
    }
  })
}

fn truncate_render_path(path: RenderPath, cutoff: Float) -> RenderPath {
  let duration = path.end -. path.start
  let u = { cutoff -. path.start } /. duration
  RenderPath(
    truncate_polyline(path.points, u),
    path.thickness,
    path.color,
    path.start,
    cutoff,
  )
}

/// Keep the first fraction `u` of the polyline measured by Euclidean length,
/// interpolating the final point on the segment where the cut lands.
fn truncate_polyline(points: List(Point), u: Float) -> List(Point) {
  case points {
    [] -> []
    [first, ..] -> {
      let total = polyline_length(points)
      case total <=. 0.0 || u <=. 0.0 {
        True -> [first]
        False ->
          case u >=. 1.0 {
            True -> points
            False ->
              take_length(points, u *. total, [first])
              |> list.reverse
          }
      }
    }
  }
}

fn polyline_length(points: List(Point)) -> Float {
  case points {
    [a, b, ..rest] -> segment_length(a, b) +. polyline_length([b, ..rest])
    _ -> 0.0
  }
}

fn segment_length(a: Point, b: Point) -> Float {
  let dx = b.x -. a.x
  let dy = b.y -. a.y
  case float.square_root(dx *. dx +. dy *. dy) {
    Ok(len) -> len
    Error(_) -> 0.0
  }
}

fn take_length(
  points: List(Point),
  remaining: Float,
  acc: List(Point),
) -> List(Point) {
  case points {
    [a, b, ..rest] -> {
      let len = segment_length(a, b)
      case remaining <=. len {
        True -> {
          let t = case len <=. 0.0 {
            True -> 0.0
            False -> remaining /. len
          }
          let mid =
            Point(a.x +. { b.x -. a.x } *. t, a.y +. { b.y -. a.y } *. t)
          [mid, ..acc]
        }
        False -> take_length([b, ..rest], remaining -. len, [b, ..acc])
      }
    }
    _ -> acc
  }
}

// ── View ──────────────────────────────────────────────────────────────────
//
// Two side-by-side panes: the code editor on the left and its rendered output on
// the right. The code column can be hidden to expand the right pane.

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  // The code column still exists even when hidden (CSS collapses it) so the
  // mounted CodeMirror editor keeps its state across show/hide.
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [
      editor.view_panel(ToggleCode),
    ]),
    view_anim(model),
    view_batter_up(model),
  ])
}

/// Full-screen intro flash while game_mode is on. Leaving the DOM when
/// game_mode is off means toggling it back on remounts and replays the CSS.
fn view_batter_up(model: Model) -> Element(Msg) {
  case model.game_mode {
    False -> element.none()
    True ->
      html.div([attr.class("batter-up-overlay")], [
        html.span([attr.class("batter-up-text")], [html.text("BATTER UP")]),
      ])
  }
}

fn view_anim(model: Model) -> Element(Msg) {
  let error_view = case model.output {
    "" -> element.none()
    msg -> html.pre([attr.class("output")], [html.text(msg)])
  }
  html.div([attr.class("canvas-area")], [
    view_reveal_code(model),
    html.canvas([attr.id("animation-canvas"), attr.class("canvas")]),
    view_sliders(model),
    view_game_panel(model),
    error_view,
  ])
}

fn view_game_panel(model: Model) -> Element(Msg) {
  case model.game_mode {
    False -> element.none()
    True -> {
      let ball_y = 36.0 +. model.ball_progress *. 140.0
      let unlocked =
        int.to_string(model.seconds_unlocked) <> "/10 seconds unlocked"
      let panel_class = case model.perfect_flash {
        True -> "game-panel game-panel-perfect"
        False -> "game-panel"
      }
      let full_unlock = case model.seconds_unlocked >= 10 {
        True ->
          html.div([attr.class("game-full-unlock")], [
            html.div([], [html.text("FULL ANIMATION UNLOCKED")]),
            html.button(
              [
                attr.class("game-reset-btn"),
                event.on_click(ResetUnlock)
                  |> event.stop_propagation,
              ],
              [html.text("Reset")],
            ),
          ])
        False -> element.none()
      }
      // tabindex + keydown on the panel: Space only swings when this is focused,
      // so typing in the code editor never triggers a swing.
      html.div(
        [
          attr.class(panel_class),
          attr.attribute("tabindex", "0"),
          event.on_click(Swing),
          event.advanced("keydown", {
            use key <- decode.field("key", decode.string)
            case key {
              " " ->
                decode.success(event.handler(
                  Swing,
                  prevent_default: True,
                  stop_propagation: True,
                ))
              _ ->
                decode.success(event.handler(
                  Noop,
                  prevent_default: False,
                  stop_propagation: False,
                ))
            }
          }),
        ],
        [
          html.div([attr.class("game-unlocked")], [html.text(unlocked)]),
          html.div([attr.class("game-message")], [html.text(model.message)]),
          full_unlock,
          html.div([attr.class("game-scoreboard")], [
            html.span([], [
              html.text("Hits " <> int.to_string(model.hits)),
            ]),
            html.span([], [
              html.text("Misses " <> int.to_string(model.misses)),
            ]),
            html.span([], [
              html.text("Best " <> int.to_string(model.best_streak)),
            ]),
          ]),
          svg.svg(
            [
              attr.attribute("viewBox", "0 0 200 200"),
              attr.class("pitch-svg"),
            ],
            [
              // Mound
              svg.ellipse([
                attr.attribute("cx", "100"),
                attr.attribute("cy", "36"),
                attr.attribute("rx", "28"),
                attr.attribute("ry", "10"),
                attr.attribute("fill", "#5a4a32"),
              ]),
              // Pitch path
              svg.line([
                attr.attribute("x1", "100"),
                attr.attribute("y1", "36"),
                attr.attribute("x2", "100"),
                attr.attribute("y2", "176"),
                attr.attribute("stroke", "#3a3a5e"),
                attr.attribute("stroke-width", "2"),
                attr.attribute("stroke-dasharray", "4 4"),
              ]),
              // Plate
              svg.polygon([
                attr.attribute(
                  "points",
                  "88,176 112,176 112,186 100,194 88,186",
                ),
                attr.attribute("fill", "#d4c5a0"),
              ]),
              // Ball
              svg.circle([
                attr.attribute("cx", "100"),
                attr.attribute("cy", float.to_string(ball_y)),
                attr.attribute("r", "7"),
                attr.attribute("fill", "#f5f5f5"),
                attr.attribute("stroke", "#c44"),
                attr.attribute("stroke-width", "1.5"),
              ]),
            ],
          ),
        ],
      )
    }
  }
}

fn view_sliders(model: Model) -> Element(Msg) {
  html.div([], [
    view_drawing_select(model),
    html.input([
      attr.type_("range"),
      attr.min("0"),
      attr.max("100"),
      attr.step("1"),
      attr.value(int.to_string(model.shape_slider)),
      attr.attribute("data-test-id", "shape-slider"),
      event.on_input(fn(s) {
        case int.parse(s) {
          Ok(n) -> SetShapeSlider(n)
          Error(_) -> SetShapeSlider(model.shape_slider)
        }
      }),
    ]),
    html.input([
      attr.type_("range"),
      attr.min("-3"),
      attr.max("3"),
      attr.step("0.1"),
      attr.value(float.to_string(model.speed)),
      attr.attribute("data-test-id", "speed-slider"),
      event.on_input(fn(s) {
        case parse_speed(s) {
          Ok(rate) -> SetSpeed(rate)
          Error(_) -> SetSpeed(model.speed)
        }
      }),
    ]),
    // Temporary game-mode controls.
    html.label([], [
      html.input([
        attr.type_("checkbox"),
        attr.checked(model.game_mode),
        event.on_check(SetGameMode),
      ]),
      html.text(" game mode"),
    ]),
    html.button([event.on_click(BumpSeconds(-1))], [html.text("-")]),
    html.text(" " <> int.to_string(model.seconds_unlocked) <> "s "),
    html.button([event.on_click(BumpSeconds(1))], [html.text("+")]),
  ])
}

/// Range inputs emit whole numbers as "3" / "-3", but gleam/float.parse only
/// accepts decimals like "3.0". Try float first, then int → float.
fn parse_speed(s: String) -> Result(Float, Nil) {
  case float.parse(s) {
    Ok(rate) -> Ok(rate)
    Error(_) ->
      case int.parse(s) {
        Ok(n) -> Ok(int.to_float(n))
        Error(_) -> Error(Nil)
      }
  }
}

fn view_drawing_select(model: Model) -> Element(Msg) {
  let drawing_options =
    list.map(model.drawings, fn(entry) {
      let #(name, _source) = entry
      let attrs = case name == model.current {
        True -> [attr.value(name), attr.selected(True)]
        False -> [attr.value(name)]
      }
      html.option(attrs, name)
    })
  html.select(
    [
      attr.attribute("data-test-id", "drawing-select"),
      event.on_change(SelectDrawing),
    ],
    list.append(drawing_options, [
      html.option([attr.value("")], "New drawing…"),
    ]),
  )
}

// The button that brings the code column back, overlaid on the top-left of the
// right pane. Nothing is rendered while the column is already showing (its own
// header holds the button that hides it).
fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> element.none()
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

// ── Main ───────────────────────────────────────────────────────────────────────

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
