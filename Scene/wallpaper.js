import * as T from 'three';
import { createWhale } from './whale.js';
import { createShoals } from './shoals.js';
import { createOcean } from './ocean.js';
import { createAscii } from './ascii.js';

const post = (body) => window.webkit?.messageHandlers?.pelagic?.postMessage(body);
const canvas = document.querySelector('canvas');

function start() {
  const renderer = new T.WebGLRenderer({
    canvas,
    antialias: false,
    alpha: false,
    powerPreference: 'low-power',
  });
  const target = new T.WebGLRenderTarget(2, 2, {
    minFilter: T.NearestFilter,
    magFilter: T.NearestFilter,
  });
  const sea = new T.WebGLRenderTarget(2, 2, { depthBuffer: false });
  const scene = new T.Scene(),
    sky = new T.Scene(),
    camera = new T.PerspectiveCamera(25, 1, 0.1, 120);
  const ocean = createOcean(scene, sky),
    shoals = createShoals(T, scene);
  const { swim, getEye, whale } = createWhale(scene);
  const focus = new T.Vector3();
  const thumbnail = document.createElement('canvas');
  const context = thumbnail.getContext('2d', { alpha: false });
  thumbnail.width = 660;
  const ascii = createAscii(target, sea);
  renderer.setClearColor(0x000000, 0);
  renderer.debug.onShaderError = (gl, program, vs, fs) =>
    post({
      error: [gl.getProgramInfoLog(program), gl.getShaderInfoLog(vs), gl.getShaderInfoLog(fs)]
        .join(' ')
        .slice(0, 500),
    });

  let frames = 0,
    request = 0,
    next = 0,
    elapsed = 0,
    anchor = performance.now();
  const defaultView = { zoom: 1, yaw: 0, pitch: 0, orbit: false, orbitSeconds: 0 };
  let state = { ...defaultView, fps: 30, detail: 1, playing: true, visible: true };
  function resize() {
    const w = Math.max(1, innerWidth),
      h = Math.max(1, innerHeight);
    // Bound the fragment cost on large canvases while preserving sharp text on Retina.
    const budget = state.fps <= 15 ? 3300000 : 7200000;
    renderer.setPixelRatio(Math.min(devicePixelRatio, Math.sqrt(budget / (w * h)), 2));
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    thumbnail.height = Math.max(1, Math.round(thumbnail.width / camera.aspect));
    ascii.resize(w, h, state.detail);
  }
  function time() {
    return elapsed + (state.playing ? (performance.now() - anchor) / 1000 : 0);
  }
  // The native clock supplies both anchors, so a slider update or display
  // reconnect doesn't restart an orbit. Pausing freezes both clocks.
  function effectiveYaw(t) {
    if (!state.orbit) return state.yaw;
    const degrees = state.yaw + 2 * (state.orbitSeconds + (t - elapsed));
    return T.MathUtils.euclideanModulo(degrees + 180, 360) - 180;
  }
  function draw(t) {
    const portrait = 1 - T.MathUtils.smoothstep(camera.aspect, 0.45, 1.04);
    const width = (17.24 + 0.34 * Math.sin(t * 0.224 + 0.65)) * (1 - 0.061 * portrait);
    swim(t, portrait, 1);
    const yaw = T.MathUtils.degToRad(effectiveYaw(t));
    const pitch = T.MathUtils.degToRad(state.pitch);
    const x = Math.sin(yaw), z = Math.cos(yaw), rise = Math.sin(pitch), run = Math.cos(pitch);
    // Keep the original broadside composition at zero rotation. Track the
    // whale's center as the camera turns and allow for flukes at high angles.
    focus.copy(whale.position).multiplyScalar(1 - ((1 + z) * 0.5 * run) ** 8);
    camera.position.set(21 * x * run, 21 * rise, 21 * z * run).add(focus);
    camera.lookAt(focus);
    const clearance =
      9.69 + (1 - z) + 1.1 * x * x +
      Math.abs(rise) * (3.5 + 5.4 * Math.hypot(Math.sin(yaw - 0.4), 0.1));
    const span = width * (1 + 0.08 * (1 - z) + 0.05 * Math.abs(rise));
    const height = Math.max(span / camera.aspect, clearance);
    camera.fov = T.MathUtils.radToDeg(2 * Math.atan(height / 42 / state.zoom));
    camera.updateProjectionMatrix();
    ocean(t, camera.aspect, x, pitch, ascii.uniforms.uGrid.value);
    shoals(t, ascii.uniforms.uGrid.value, 1);
    renderer.setRenderTarget(sea);
    renderer.render(sky, camera);
    renderer.setRenderTarget(target);
    renderer.render(scene, camera);
    const eye = getEye(camera);
    ascii.uniforms.uEye.value.set(0.5 + 0.5 * eye.x, 0.5 + 0.5 * eye.y);
    renderer.setRenderTarget(null);
    renderer.render(ascii.scene, ascii.camera);
    frames++;
  }
  function animate(ms) {
    if (ms + 1 >= next) {
      draw(time());
      const step = 1000 / state.fps;
      next = next === 0 || ms > next + step ? ms + step : next + step;
    }
    request = requestAnimationFrame(animate);
  }
  function update(repaint) {
    if (request) cancelAnimationFrame(request);
    request = next = 0;
    if (repaint) draw(time());
    if (!document.hidden && state.playing && state.visible)
      request = requestAnimationFrame(animate);
  }
  window.pelagic = {
    configure(opts) {
      elapsed = opts.seconds;
      anchor = performance.now();
      const resizeNeeded = state.detail !== opts.detail || state.fps !== opts.fps;
      state = { ...defaultView, ...opts };
      if (resizeNeeded) resize();
      update(state.visible);
    },
    status() {
      return {
        frames,
        hidden: document.hidden,
        active: state.visible,
        playing: state.playing,
        zoom: state.zoom,
        yaw: state.yaw,
        effectiveYaw: effectiveYaw(time()),
        pitch: state.pitch,
        orbit: state.orbit,
        width: canvas.width,
        height: canvas.height,
        cols: ascii.uniforms.uGrid.value.x,
      };
    },
    preview() {
      // Copy the current drawing buffer synchronously, before WebGL clears it.
      draw(time());
      context.imageSmoothingQuality = 'high';
      context.drawImage(canvas, 0, 0, thumbnail.width, thumbnail.height);
      return thumbnail.toDataURL('image/jpeg', 0.91);
    },
    snapshot() {
      draw(time());
      return canvas.toDataURL('image/png');
    },
  };
  window.addEventListener('resize', () => {
    resize();
    update(true);
  });
  document.addEventListener('visibilitychange', () => update(!document.hidden));
  canvas.addEventListener('webglcontextlost', (e) => {
    e.preventDefault();
    post({ error: 'Graphics context unavailable.' });
  });
  canvas.addEventListener('webglcontextrestored', () => location.reload());
  resize();
  update(true);
  post({ ready: true });
}
try {
  start();
} catch (err) {
  post({ error: String(err).slice(0, 500) });
}
