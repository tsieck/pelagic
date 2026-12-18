// Humpback loft, appendages and skeletal animation. Units are roughly metres.
// The long axis runs from nose (-X) to tail (+X). Positive Z is the near side.
import * as T from 'three';
import { vertex, fragment } from './skin.js';
const { min, max, sin, cos, sqrt, abs, PI, pow } = Math;
const TAU = 2 * PI;
const mix = (a, b, s) => a + (b - a) * s;
const sat = (x) => min(1, max(0, x));
function smooth(a, b, x) {
  const s = sat((x - a) / (b - a));
  return s * s * (3 - 2 * s);
}
function rng(seed) {
  return () => {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
    return seed / 4294967296;
  };
}

// Stations: distance, crown, underside, beam/2, jaw line. Nonuniform cubic
// interpolation keeps the fine stations at the tip of the rostrum smooth.
const stations = [
  [-6.56, 0.265, 0.26, 0.008, 0.264],
  [-6.52, 0.31, 0.14, 0.27, 0.277],
  [-6.42, 0.37, -0.02, 0.47, 0.292],
  [-6.26, 0.429, -0.2, 0.62, 0.288],
  [-5.91, 0.536, -0.48, 0.77, 0.229],
  [-5.46, 0.64, -0.73, 0.92, 0.123],
  [-4.99, 0.733, -0.949, 1.02, -0.012],
  [-4.46, 0.836, -1.137, 1.13, -0.158],
  [-4.04, 0.981, -1.251, 1.198, -0.244],
  [-3.7, 1.164, -1.325, 1.244, -0.276],
  [-3.38, 1.296, -1.368, 1.286, -0.291],
  [-3.0, 1.345, -1.405, 1.338, -0.312],
  [-2.25, 1.411, -1.417, 1.39, -0.282],
  [-1.55, 1.41, -1.38, 1.38, -0.202],
  [-0.53, 1.316, -1.255, 1.293, -0.094],
  [0.53, 1.166, -1.034, 1.08, 0.002],
  [1.29, 1.021, -0.861, 0.897, 0.018],
  [1.94, 0.953, -0.717, 0.745, 0.015],
  [2.41, 0.895, -0.636, 0.621, 0.01],
  [2.93, 0.637, -0.543, 0.495, 0.0],
  [3.81, 0.418, -0.427, 0.345, -0.02],
  [4.67, 0.305, -0.306, 0.23, -0.012],
  [5.18, 0.238, -0.239, 0.193, 0.0],
  [5.52, 0.178, -0.184, 0.235, 0.0],
  [5.99, 0.093, -0.094, 0.29, 0.0],
  [6.28, 0.021, -0.021, 0.107, 0.0],
  [6.325, 0.004, -0.004, 0.004, 0.0],
];
function station(x) {
  let i = 0;
  while (i < stations.length - 2 && stations[i + 1][0] < x) i++;
  const a = stations[max(i - 1, 0)],
    b = stations[i],
    c = stations[i + 1],
    d = stations[min(i + 2, stations.length - 1)];
  const w = c[0] - b[0],
    t = sat((x - b[0]) / w);
  return [1, 2, 3, 4].map((k) => {
    let m = (w * (c[k] - a[k])) / (c[0] - a[0]),
      n = (w * (d[k] - b[k])) / (d[0] - b[0]);
    return b[k] + t * (m + t * (3 * (c[k] - b[k]) - 2 * m - n + t * (2 * (b[k] - c[k]) + m + n)));
  });
}
function hull(x, theta) {
  let [top, bot, width, jaw] = station(x);
  const h = sin(theta),
    side = cos(theta);
  const head = smooth(-2.75, -4.3, x);
  const low = h < 0,
    hollow = low ? 0 : head * 0.067 * smooth(0, 0.14, h);
  const chin = low ? head * 0.028 * sin(PI * pow(-h, 0.58)) : 0;
  const seam = head * 0.025 * Math.exp(-pow(h / 0.048, 2));
  const e = 1.0 - head * (low ? 0.19 : 0.3);
  const z = width * Math.sign(side) * pow(abs(side), e) * (1 - hollow + chin - seam);
  const y = jaw + (low ? jaw - bot : top - jaw) * h;
  return [x, y, z];
}
function flipper(s, theta, sign) {
  // A long swept wing with a scalloped leading edge and a flattened foil section.
  const center = -2.78 + 0.79 * s + 2.11 * s * s;
  const chord =
    0.466 * pow(max(0.00001, 1 - pow(s, 2.62)), 0.81) * (0.85 + 0.26 * sin(PI * s)) + 0.035;
  const q = cos(theta),
    h = sin(theta);
  const bumps = (0.5 + 0.5 * cos(2 * PI * (8.8 * s + 1.8 * s * s))) ** 2;
  const lobe = (0.152 - 0.082 * s) * bumps * smooth(0.06, 0.16, s) * smooth(1, 0.9, s);
  const taper = 1 - 0.22 * q;
  const c = chord * q - lobe * pow(max(0, -q), 3);
  const thick = (0.04 + 0.191 * pow(1 - s, 1.35)) * sqrt(max(0.001, 1 - s * s)) * taper * h;
  const tip = 0.42 * s * s;
  let y =
    -0.515 - 3.48 * s + 0.841 * s * s + 0.175 * sin(s * PI * 2) + thick * 0.8 + c * (0.2 + tip);
  let z =
    1.013 + 2.48 * s - 0.3 * s * s + 0.24 * sin(s * PI) + thick * 0.61 - c * (0.08 + 0.38 * s);
  return [center + c, y, sign * z];
}
function tail(s, theta, sign) {
  const u = cos(theta) * 0.5 + 0.5;
  const scoop = 0.31 * pow(1 - s, 3);
  const lead = 5.03 + 1.5 * pow(s, 1.62) + 0.31 * pow(s, 6) + scoop;
  const notch = 0.31 * Math.exp(-s * 24);
  const trail =
    6.72 -
    notch -
    0.26 * sin(PI * 1.17 * s) +
    0.091 * pow(s, 6) +
    0.036 * sin(40 * PI * s) * sin(PI * s) ** 0.44;
  const thickness = (0.212 - 0.077 * s) * sqrt(max(0, 1 - s * s)) * (1.22 - 0.59 * u);
  const x = mix(lead, trail, u);
  const y = 0.382 * pow(s, 3) - 0.115 * sin(PI * s) - 0.098 * u * u + thickness * sin(theta);
  return [x, y, sign * 2.39 * s];
}
function dorsal(s, theta) {
  const lead = 1.22 + 1.54 * pow(s, 0.58);
  const aft = 2.65 - 0.19 * sin(PI * s) + 0.154 * pow(s, 5);
  return [
    mix(lead, aft, 0.5 + 0.5 * cos(theta)),
    0.766 + 0.785 * s + 0.018 * sin(theta),
    0.295 * pow(1 - s, 1.07) * sin(theta),
  ];
}

export function createWhale(scene) {
  const random = rng(90210);
  const p = [],
    params = [],
    idx = [];
  function patch(type, n, m, fn, anchor = (x) => x) {
    const start = p.length / 3;
    for (let i = 0; i <= n; ++i)
      for (let j = 0; j <= m; ++j) {
        let s = i / n,
          v = j / m;
        let xyz = fn(s, v);
        p.push(...xyz);
        params.push(type, s, v, anchor(xyz[0], s, v));
        if (i > 0 && j > 0) {
          const k = start + i * (m + 1) + j;
          idx.push(k - m - 2, k - 1, k, k - m - 2, k, k - m - 1);
        }
      }
  }
  function oval(type, xyz, rad, seg = 9) {
    patch(type, seg, seg + 2, (s, v) => {
      const a = PI * (s - 0.5),
        b = v * TAU;
      return [
        xyz[0] + rad[0] * cos(a) * cos(b),
        xyz[1] + rad[1] * sin(a),
        xyz[2] + rad[2] * cos(a) * sin(b),
      ];
    });
  }
  patch(0, 230, 108, (s, v) => hull(mix(-6.559, 6.325, s ** 1.31), TAU * (v - 0.25)));
  patch(1, 38, 22, (s, v) => dorsal(s, v * TAU));
  for (const sign of [-1, 1]) {
    patch(
      sign > 0 ? 2 : 3,
      148,
      42,
      (s, v) => flipper(s, TAU * v, sign),
      () => -2.78,
    );
    patch(
      4,
      120,
      32,
      (s, v) => tail(s, TAU * v, sign),
      (x) => min(x, 5.39),
    );
    // Separate dark rictus and the raised rim of the lower jaw.
    for (const part of [5, 6])
      patch(part, 93, 10, (s, v) => {
        const x = mix(-6.538, -3.55, s);
        let [, y, z] = hull(x, part === 5 ? 0 : -0.145);
        const w = (part === 5 ? 0.062 : 0.057) * (0.46 + 0.54 * pow(sin(PI * s), 0.56));
        return [
          x,
          y + w * cos(TAU * v),
          sign * (z + w * ((part === 5 ? 0.84 : 0.32) + sin(TAU * v))),
        ];
      });
    // Bony orbital arch, socket, eye, limbus and specular glint.
    const [x, y, z] = hull(-3.43, 0.055);
    oval(7, [x + 0.022, y + 0.024, sign * (z - 0.023)], [0.29, 0.174, 0.125], 14);
    oval(8, [x - 0.019, y + 0.005, sign * (z + 0.07)], [0.174, 0.102, 0.05], 14);
    oval(9, [x - 0.04, y + 0.006, sign * (z + 0.113)], [0.081, 0.064, 0.025], 14);
    oval(8, [x - 0.047, y + 0.007, sign * (z + 0.134)], [0.043, 0.047, 0.023], 10);
    oval(10, [x - 0.07, y + 0.04, sign * (z + 0.152)], [0.026, 0.021, 0.012]);
    // Paired blowholes.
    oval(8, [-3.41, 1.277, sign * 0.114], [0.15, 0.031, 0.046]);
    // Three rows of sensory tubercles and scattered encrustations.
    for (const [count, angle, end] of [
      [10, 0.275, -3.77],
      [7, 0.79, -4.08],
      [9, -0.21, -4.22],
    ]) {
      for (let i = 0; i < count; i++) {
        const xx = mix(-6.46, end, (i + random() * 0.5) / count);
        const [, yy, zz] = hull(xx, angle + 0.084 * (random() - 0.5));
        const r = 0.063 + 0.052 * random();
        oval(11, [xx, yy, sign * zz], [r * 1.21, r * 0.84, r]);
        if (random() < 0.33)
          oval(12, [xx - 0.019, yy + r * 0.36, sign * (zz + r * 0.83)], [0.043, 0.041, 0.035], 6);
      }
    }
    for (let i = 0; i < 38; i++) {
      const xx = -6.38 + 1.05 * random() ** 2;
      const [, yy, zz] = hull(xx, -0.33 - 1.12 * random());
      const r = 0.017 + random() ** 2 * 0.048;
      oval(random() < 0.66 ? 12 : 11, [xx, yy, sign * zz], [r, r, r], 5);
    }
  }
  for (let i = 0; i < 10; ++i) {
    const xx = -6.41 + 0.242 * i;
    const [, yy, zz] = hull(xx, PI * 0.5);
    oval(11, [xx, yy, zz], [0.114, 0.07, 0.096]);
  }
  const geometry = new T.BufferGeometry();
  geometry.setAttribute('position', new T.Float32BufferAttribute(p, 3));
  geometry.setAttribute('meta', new T.Float32BufferAttribute(params, 4));
  geometry.setIndex(idx);
  geometry.computeVertexNormals();
  // Join the normals across parametric seams.
  const norm = geometry.getAttribute('normal'),
    slots = new Map();
  for (let j = 0; j < p.length; j += 3) {
    const key = [p[j], p[j + 1], p[j + 2]].map((x) => Math.round(x * 10000)).join(',');
    if (!slots.has(key)) {
      slots.set(key, j / 3);
      continue;
    }
    const i = slots.get(key),
      v = new T.Vector3().fromBufferAttribute(norm, i);
    v.add(new T.Vector3().fromBufferAttribute(norm, j / 3)).normalize();
    if (v.lengthSq() > 0.01) {
      norm.setXYZ(i, v.x, v.y, v.z);
      norm.setXYZ(j / 3, v.x, v.y, v.z);
    }
  }
  const bones = Array.from({ length: 25 }, () => new T.Matrix4());
  const uniforms = {
    uBones: { value: bones },
    uTime: { value: 0 },
    uInk: { value: 1 },
    uWings: { value: new T.Vector4() },
  };
  const material = new T.ShaderMaterial({
    uniforms,
    vertexShader: vertex,
    fragmentShader: fragment,
    side: T.DoubleSide,
  });
  const whale = new T.Mesh(geometry, material);
  whale.frustumCulled = false;
  scene.add(whale);
  const q = new T.Quaternion(),
    e = new T.Euler(),
    center = new T.Vector3(),
    step = new T.Vector3();
  const scale = new T.Vector3(1, 1, 1),
    offset = new T.Matrix4();
  function swim(t, portrait = 0, ink = 1) {
    uniforms.uInk.value = ink;
    uniforms.uTime.value = t;
    // Propagate a travelling dorsoventral wave down a constant-length spine.
    // Most flexion occurs behind the dorsal fin. A change in cadence creates glides.
    let wave = t * 1.046 + 1.64 * sin(0.31 * t - 0.7) + 0.2;
    let power = 0.74 + 0.26 * cos(0.31 * t - 0.7);
    const pitch = -0.119 - 0.5 * portrait + 0.077 * sin(t * 0.37 + 0.1) + 0.023 * sin(wave + 1.65);
    const yaw =
      0.35 +
      0.21 * sin(t * 0.194 + 0.77) +
      0.071 * sin(t * 0.373) +
      0.39 * pow(0.5 - 0.5 * cos(t * 0.103), 6);
    const roll = -0.074 + 0.248 * sin(t * 0.334 - 0.42) + 0.052 * sin(0.774 * t);
    whale.rotation.set(roll, yaw, pitch, 'YZX');
    whale.position.set(
      -0.12 + 0.3 * sin(t * 0.247) - 0.075 * cos(0.29 * t),
      0.33 + 0.283 * sin(t * 0.395 - 0.4) + 0.065 * sin(wave + 0.85),
      0.59 * sin(0.245 * t) - 1.7 * pow(0.5 - 0.5 * cos(0.214 * t), 4),
    );
    uniforms.uWings.value.set(
      0.14 * sin(wave * 0.72 - 0.95) + 0.11 * sin(t * 0.41),
      0.17 * sin(wave * 0.72 + 0.45) - 0.1 * sin(t * 0.41),
      0.115 * sin(0.63 * t + 0.44),
      0.14 * sin(0.63 * t - 1.35),
    );
    center.set(-6, 0, 0);
    for (let j = 0; j < bones.length; ++j) {
      const x = -6 + j * 0.5,
        k = smooth(-2.5, 6, x);
      const swing =
        (0.087 + 0.516 * k) * k * power * sin(wave - 3.25 * k + 1.62) +
        0.64 * smooth(4.36, 5.5, x) * power * cos(wave - 1.53);
      const bank =
        0.17 * k * sin(0.462 * t - 0.2 * x) + 0.175 * smooth(3.7, 5.6, x) * sin(0.65 * t);
      q.setFromEuler(e.set(bank, 0.129 * k * cos(0.52 * t - 0.27 * x), swing, 'YZX'));
      step.set(0.25, 0, 0).applyQuaternion(q);
      if (j > 0) center.add(step);
      bones[j].compose(center, q, scale).multiply(offset.makeTranslation(-x, 0, 0));
      center.add(step);
    }
  }
  swim(0);
  const [ex, ey, ez] = hull(-3.43, 0.055);
  const eye = new T.Vector3(),
    vis = new T.Vector3(),
    inv = new T.Matrix4();
  function getEye(camera) {
    const half =
      vis.copy(camera.position).applyMatrix4(inv.copy(whale.matrixWorld).invert()).z > 0 ? 1 : -1;
    return eye
      .set(ex - 0.04, ey + 0.006, half * (ez + 0.129))
      .applyMatrix4(whale.matrixWorld)
      .project(camera);
  }
  return { swim, whale, getEye };
}
