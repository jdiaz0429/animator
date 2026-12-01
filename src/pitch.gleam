//// Game-mode pitch clock: JS runs requestAnimationFrame / setTimeout and
//// reports progress back into Lustre the same way editor_ffi does.

import lustre/effect.{type Effect}

@external(javascript, "./pitch_ffi.mjs", "startPitch")
fn do_start(
  duration_ms: Int,
  on_progress: fn(Float) -> Nil,
  on_done: fn() -> Nil,
) -> Nil

@external(javascript, "./pitch_ffi.mjs", "cancelPitch")
pub fn cancel() -> Nil

@external(javascript, "./pitch_ffi.mjs", "delay")
fn do_delay(ms: Int, callback: fn() -> Nil) -> Nil

/// Run one pitch lasting duration_ms (clamped in JS to >= 700), calling
/// on_progress each frame with t in [0, 1], then on_done once.
pub fn start(
  duration_ms: Int,
  on_progress: fn(Float) -> msg,
  on_done: msg,
) -> Effect(msg) {
  effect.from(fn(dispatch) {
    do_start(
      duration_ms,
      fn(t) { dispatch(on_progress(t)) },
      fn() { dispatch(on_done) },
    )
  })
}

/// Fire msg after ms milliseconds, unless cancel() runs first.
pub fn after(ms: Int, msg: msg) -> Effect(msg) {
  effect.from(fn(dispatch) { do_delay(ms, fn() { dispatch(msg) }) })
}
