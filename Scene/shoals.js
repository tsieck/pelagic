// A single small fusiform fish, facing +X. Keep the caudal fork exaggerated
// so it survives the conversion to a handful of character cells.
function fishGeometry(T) {
  const points = [],
    brightness = [];
  function triangle(a, b, c) {
    for (const [x, y, z, light] of [a, b, c]) {
      points.push(x, y, z);
      brightness.push(light);
    }
  }
  let previous;
  // Station, upper contour, lower contour, half width
  for (const [x, upper, lower, width] of [
    [-0.29, 0.031, -0.03, 0.009],
    [-0.22, 0.044, -0.042, 0.02],
    [-0.08, 0.103, -0.103, 0.05],
    [0.11, 0.148, -0.139, 0.082],
    [0.25, 0.132, -0.126, 0.074],
    [0.39, 0.077, -0.074, 0.044],
    [0.49, 0.018, -0.014, 0.009],
    [0.5, 0.012, 0.012, 0.0],
  ]) {
    const ring = [];
    for (let i = 0; i <= 12; i++) {
      const angle = (Math.PI * i) / 6;
      const h = Math.cos(angle);
      const y = 0.5 * (upper + lower + (upper - lower) * h);
      const light = 0.73 + 0.17 * h + 0.27 * Math.exp(-h * h * 10);
      ring.push([x, y, width * Math.sin(angle), light]);
      if (i && previous) {
        triangle(previous[i - 1], previous[i], ring[i]);
        triangle(previous[i - 1], ring[i], ring[i - 1]);
      }
    }
    previous = ring;
  }
  for (const side of [1, -1]) {
    const a = [-0.24, side * 0.03, 0, 0.84];
    const b = [-0.5, side * 0.18, 0, 0.93];
    const c = [-0.45, side * 0.077, 0, 0.8];
    const d = [-0.36, 0, 0, 0.76];
    triangle(a, b, c);
    triangle(a, c, d);
    triangle(a, d, [-0.24, 0, 0, 0.74]);
  }
  triangle([0.16, 0.13, 0, 0.7], [-0.08, 0.21, 0, 0.91], [-0.05, 0.08, 0, 0.84]);
  triangle([0.04, -0.1, 0, 0.6], [-0.14, -0.14, 0, 0.76], [-0.1, -0.073, 0, 0.66]);

  const geometry = new T.BufferGeometry();
  geometry.setAttribute('position', new T.Float32BufferAttribute(points, 3));
  geometry.setAttribute('brightness', new T.Float32BufferAttribute(brightness, 1));
  return geometry;
}

export function createShoals(THREE, scene) {
  const T = THREE;
  // [distance along the arc, elevation, radial separation, length]
  const schools = [
    {
      center: [-6.45, -4.2, -6.9],
      speed: 0.19,
      radius: 3.25,
      tone: 0.29,
      formation: [
        [2.68, 0.32, 0.13, 0.79],
        [1.66, 0.8, -0.51, 0.64],
        [1.43, -0.2, 0.54, 0.95],
        [0.49, 0.27, -0.19, 0.77],
        [0.34, -0.88, -0.61, 0.67],
        [-0.62, -0.36, 0.25, 0.92],
        [-1.09, 0.67, 0.44, 0.82],
        [-1.73, -0.93, -0.5, 0.74],
        [-2.04, 0.02, 0.12, 0.81],
        [-3.19, 0.98, -0.08, 0.61],
      ],
    },
    {
      center: [7, 4.56, -8.35],
      speed: -0.145,
      radius: 3.65,
      tone: 0.157,
      formation: [
        [-2.76, -0.1, 0.28, 0.69],
        [-1.82, 0.53, -0.55, 0.67],
        [-1.24, -0.4, 0.1, 0.76],
        [-0.08, 0.04, 0.11, 0.72],
        [0.43, 0.91, -0.62, 0.56],
        [0.87, -0.78, -0.47, 0.63],
        [1.53, 0.19, 0.27, 0.74],
        [2.36, -0.32, -0.31, 0.57],
      ],
    },
  ];
  const fish = schools.flatMap((school) =>
    school.formation.map(([offset, height, radial, length], index) => ({
      school,
      offset,
      height,
      radial,
      length,
      phase: index * 2.4 + school.speed * 11,
    })),
  );
  const geometry = fishGeometry(T);
  const data = fish.flatMap(({ phase, length, school }) => [
    phase,
    8 + 3.7 / length,
    school.tone * (0.91 + 0.085 * Math.sin(phase * 2)),
  ]);
  geometry.setAttribute('swim', new T.InstancedBufferAttribute(new Float32Array(data), 3));
  const material = new T.ShaderMaterial({
    side: T.DoubleSide,
    uniforms: { time: { value: 0 } },
    vertexShader: `
      attribute vec3 swim;
      attribute float brightness;
      uniform float time;
      varying vec3 colorLinear;
      varying float body;
      varying float dir;
      void main() {
        vec3 p = position;
        float glide = 0.45 + 0.55 * smoothstep(-0.8, 0.5, sin(time * 1.8 + swim.x));
        float beat = glide * sin(swim.x + time * swim.y + p.x * 3.5);
        float flex = pow(0.5 - p.x, 2.4);
        p.z += 0.145 * flex * beat;
        p.x += 0.04 * flex * beat * beat;
        body=p.x;
        dir=(viewMatrix*modelMatrix*instanceMatrix*vec4(1.,0.,0.,0.)).x;
        vec4 world = modelMatrix * instanceMatrix * vec4(p, 1.0);
        float distanceFade = 0.52 + 0.48 * smoothstep(-12.0, -2.5, world.z);
        colorLinear = vec3(0.26, 0.85, 1.0) * brightness * swim.z * distanceFade;
        gl_Position = projectionMatrix * viewMatrix * world;
      }`,
    fragmentShader: `
      varying vec3 colorLinear;
      varying float body,dir;
      void main() {
        float id=.92;
        if(body>.36 || body<-.31)id=(body>0.)==(dir>0.)?.98:1.;
        else if(body>.20)id=.96;
        else if(body<-.11)id=.94;
        gl_FragColor=vec4(colorLinear,id);
      }`,
  });
  const mesh = new T.InstancedMesh(geometry, material, fish.length);
  mesh.name = 'Shoals';
  mesh.frustumCulled = false;
  mesh.instanceMatrix.setUsage(T.DynamicDrawUsage);
  scene.add(mesh);
  // Below ten cells in length, render a miniature typographic fish on
  // the same 3D path. The fin, eye and tail remain distinct as it turns.
  const glyphs = new T.PlaneGeometry(1, 1);
  glyphs.setAttribute('swim', geometry.getAttribute('swim'));
  const grid = { value: new T.Vector2() };
  const mini = new T.InstancedMesh(
    glyphs,
    new T.ShaderMaterial({
      uniforms: { grid, time: material.uniforms.time },
      vertexShader: `
      uniform vec2 grid;
      uniform float time;
      attribute vec3 swim;
      varying vec3 glyph;
      varying float facing;
      void main(){
        mat4 mv=modelViewMatrix*instanceMatrix;
        vec4 clip=projectionMatrix*mv[3];
        vec2 center=(clip.xy/clip.w*.5+.5)*grid;
        float projected=mv[0].x/clip.w*projectionMatrix[0][0]*grid.x*.5;
        float count=clamp(floor(abs(projected)*.91+.5),3.,10.);
        facing=sign(projected);
        vec2 start=floor(center-vec2(count*.5,0.)+vec2(.5,0.));
        vec2 corner=start+uv*vec2(count,1.);
        gl_Position=vec4((corner/grid*2.-1.)*clip.w,clip.zw);
        float fade=clamp(22./clip.w,.46,1.1);
        float shimmer=.91+.09*sin(swim.x+time*3.);
        glyph=vec3((.5+position.x*facing)*count,count,swim.z*fade*shimmer);
      }`,
      fragmentShader: `
      varying vec3 glyph;
      varying float facing;
      void main(){
        float i=floor(glyph.x);
        bool right=facing>0.;
        float id=right?.94:.92;
        if(i==0.||i==glyph.y-1.) id=right?.98:1.;
        else if(i==1.)id=right?1.:.98;
        else if(i==glyph.y-2.)id=.96;
        gl_FragColor=vec4(vec3(.28,.86,1.)*glyph.z,id);
      }`,
    }),
    fish.length,
  );
  mini.instanceMatrix = mesh.instanceMatrix;
  mini.frustumCulled = false;
  scene.add(mini);
  const pose = new T.Object3D();
  const { sin, cos, atan2 } = Math;
  function update(t, cells, useType) {
    if (cells) grid.value.copy(cells);
    mini.visible = !!useType && grid.value.x < 370;
    mesh.visible = !mini.visible;
    material.uniforms.time.value = t;
    for (let i = 0; i < fish.length; i++) {
      const { school, offset, height, radial, length, phase } = fish[i];
      const {
        center: [x, y, z],
        radius,
        speed,
      } = school;
      const a = t * speed + offset / radius + 0.036 * sin(t * 0.53 + phase);
      const r = radius + radial + 0.085 * sin(t * 0.75 + phase);
      const rise = -0.095 * y * cos(a) + 0.22 * sin(2 * a + 0.8) + 0.08 * sin(t * 0.81 + phase);
      const dy =
        speed * (0.095 * y * sin(a) + 0.44 * cos(2 * a + 0.8)) + 0.065 * cos(t * 0.81 + phase);
      pose.position.set(x + r * sin(a), y + height + rise, z + r * cos(a));
      const heading = a + (speed < 0 ? Math.PI : 0) + 0.04 * sin(t * 1.9 + phase);
      const pitch = atan2(dy, Math.abs(speed * r));
      pose.rotation.set(-speed + 0.14 * sin(t * 2 + phase), heading, pitch, 'YZX');
      pose.scale.setScalar(length);
      pose.updateMatrix();
      mesh.setMatrixAt(i, pose.matrix);
    }
    mesh.instanceMatrix.needsUpdate = true;
  }
  update(0);
  return update;
}
