// Pitch timing loop for game mode. Mirrors editor_ffi: JS owns the clock and
// calls back into Gleam; Lustre owns the model and SVG.

let rafId = null;
let timeoutId = null;
let generation = 0;

const MIN_PITCH_MS = 700;

export function cancelPitch() {
  generation += 1;
  if (rafId !== null) {
    cancelAnimationFrame(rafId);
    rafId = null;
  }
  if (timeoutId !== null) {
    clearTimeout(timeoutId);
    timeoutId = null;
  }
}

export function startPitch(durationMs, onProgress, onDone) {
  if (rafId !== null) {
    cancelAnimationFrame(rafId);
    rafId = null;
  }
  if (timeoutId !== null) {
    clearTimeout(timeoutId);
    timeoutId = null;
  }
  const gen = ++generation;
  const duration = Math.max(MIN_PITCH_MS, durationMs);
  const t0 = performance.now();

  const frame = (now) => {
    if (gen !== generation) return;
    const t = Math.min(1, (now - t0) / duration);
    onProgress(t);
    if (t < 1) {
      rafId = requestAnimationFrame(frame);
    } else {
      rafId = null;
      onDone();
    }
  };

  rafId = requestAnimationFrame(frame);
}

export function delay(ms, callback) {
  if (timeoutId !== null) {
    clearTimeout(timeoutId);
    timeoutId = null;
  }
  const gen = generation;
  timeoutId = setTimeout(() => {
    timeoutId = null;
    if (gen !== generation) return;
    callback();
  }, ms);
}
