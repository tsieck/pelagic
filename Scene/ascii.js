import * as T from 'three';
import { quadVertex } from './ocean.js';
import { noise } from './skin.js';

// Each character has its own square tile, with padding for mipmaps.
const letters = '  .,:;~+!=?/|itf+xvzX*YULJownpqdbkhaO08&WM#%@';
const atlasSet = letters + '-_<>/\\|oO*\'".:~^()';
function fontTexture() {
  const canvas = document.createElement('canvas');
  const step = 64;
  canvas.width = step * 16;
  canvas.height = step * 4;
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#000';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.fillStyle = 'white';
  ctx.font = 'bold 51px Menlo, Consolas, "Liberation Mono", monospace';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'alphabetic';
  for (let i = 0; i < atlasSet.length; i++)
    ctx.fillText(atlasSet[i], ((i % 16) + 0.5) * step, (Math.floor(i / 16) + 0.5) * step + 17);
  const texture = new T.CanvasTexture(canvas);
  texture.colorSpace = T.NoColorSpace;
  return texture;
}
const converter =
  noise +
  `
varying vec2 vUv;
uniform sampler2D uScene, uFont, uSea;
uniform vec2 uGrid, uEye;
uniform float uOpacity;
float lum(vec3 s){return dot(s,vec3(.21,.64,.15));}
float printChar(vec2 cell, float index){
 vec2 p=vec2(mod(index,16.),3.-floor(index/16.));
 vec2 w=vec2(.536,.849);
 vec2 st=(p+.5+(cell-.5)*w)/vec2(16.,4.);
 vec2 g=w*uGrid/vec2(16.,4.);
 return textureGrad(uFont,st,dFdx(vUv)*g,dFdy(vUv)*g).r;
}
void main(){
 if(uOpacity<.5){
    vec4 raw=texture2D(uScene,vUv);
    gl_FragColor=vec4(raw.a<.17?texture2D(uSea,vUv).rgb:raw.rgb,1.);
    return;
 }
 vec2 xy=vUv*uGrid;
 vec2 id=floor(xy);
 vec2 center=(id+.5)/uGrid;
 vec2 delta=.25/uGrid;
 vec4 a=texture2D(uScene,center-delta);
 vec4 b=texture2D(uScene,center+vec2(delta.x,-delta.y));
 vec4 c=texture2D(uScene,center+vec2(-delta.x,delta.y));
 vec4 d=texture2D(uScene,center+delta);
 vec4 mean=(a+b+c+d)*.25;
 vec3 hi=max(max(a.rgb,b.rgb),max(c.rgb,d.rgb));
 float mask=max(max(a.a,b.a),max(c.a,d.a));
 float lo=min(min(a.a,b.a),min(c.a,d.a));
 float jitter=hash(id), r2=hash(id+48.56);
 vec3 rgb=mean.rgb;
 float big=lum(hi);
 float edge=mask-lo;
 float index;
 float val=lum(rgb);
 float symbol0=${letters.length}.;
 float strength;
 vec3 ink;
 vec3 base=vec3(.003,.021,.060);
 if(mask<.39||mask>.90){
    float fv=1.-vUv.y;
    float l=exp(-length(vec2((vUv.x-.32)*1.53,fv+.04))*2.29);
    base+=l*vec3(.003,.07,.116);
    base+=texture2D(uSea,vUv).rgb*vec3(.191,.275,.305);
 }
 if(mask<.17){
    rgb=texture2D(uSea,center).rgb;
    val=lum(rgb);

    float tide=val;
    float n=clamp(tide*15.8-1.25+(jitter-.5)*2.55,0.,20.);
    index=floor(n+1.1);
    if(n>2.6 && jitter>.58) index=symbol0+mix(0.,1.,step(.8,jitter));
    if(n>3.9 && r2>.65) index=symbol0+14.;
    if(tide>.48){
       index=mix(symbol0,6.,step(.46,jitter));
       if(r2>.78) index=floor(7.+(tide-.48)*52.+(r2-.5)*6.);
       if(jitter>.65 && r2<.74) index=8.;
    }
    ink=rgb*1.34;
    strength=.83;
 }else if(mask<.39){
    index=symbol0+11.;
    
    if(big>.39)index=symbol0+12.;
    if(big>.54)index=6.;
    if(big>.7)index=symbol0+10.;
    if(mask>.29)index=symbol0+(mask>.34?8.:7.);
    ink=hi*1.37; strength=1.14;
    
 }else if(mask>.90){
    rgb=mix(rgb,hi,.41);
    index=floor(7.+lum(rgb)*49.+jitter*3.);
    if(mask>.993) index=symbol0+2.;
    else if(mask>.972) index=symbol0+3.;
    else if(mask>.95) index=symbol0+7.;
    else if(mask>.932) index=symbol0+16.;
    else index=symbol0+17.;
    ink=rgb*2.64;strength=1.13;
    base+=rgb*.079;
 }else{
    bool mouth=mask>.68 && mask<.748;
    bool socket=mask>.76;
    val=lum(rgb);
    index=floor(clamp(val*43.+(jitter-.5)*5.5+1.75,1.,symbol0-1.));
    if(edge>.43){
       float dx=(b.a+d.a)-(a.a+c.a),dy=(c.a+d.a)-(a.a+b.a);
       index=symbol0+(abs(dx)>abs(dy)*1.7?6.:abs(dy)>abs(dx)*1.7?(dy>.0?1.:0.):(dx*dy>.0?5.:4.));
       rgb=mix(rgb,hi,.77)+vec3(.043,.125,.144);
    }
    if(mouth){index=0.;rgb=vec3(.015,.048,.098);}
    if(socket) {
       if(all(equal(floor(uEye*uGrid),id))){index=symbol0+8.;rgb=vec3(1.,.75,.32);}
       else { index=0.;rgb=vec3(.012,.032,.053); }
    }
    ink=rgb*1.21+vec3(.008,.037,.056);
    strength=1.22;
    base+=rgb*vec3(.193,.239,.239);
 }
 float alpha=smoothstep(.052,.88,printChar(fract(xy),index)*strength);
 vec3 color=base+ink*alpha;
 gl_FragColor=vec4(color,1.);
}`;

export function createAscii(target, sea) {
  const scene = new T.Scene(),
    camera = new T.Camera();
  const uniforms = {
    uFont: { value: fontTexture() },
    uGrid: { value: new T.Vector2() },
    uEye: { value: new T.Vector2() },
    uScene: { value: target.texture },
    uSea: { value: sea.texture },
    uOpacity: { value: 1 },
  };
  const mat = new T.ShaderMaterial({
    uniforms,
    vertexShader: quadVertex,
    fragmentShader: converter,
    depthTest: false,
    depthWrite: false,
  });
  const sheet = new T.Mesh(new T.PlaneGeometry(2, 2), mat);
  sheet.frustumCulled = false;
  scene.add(sheet);
  const resize = (w, h, detail) => {
    const cells = Math.min(430, Math.max(130, w / 5.5));
    const cols = Math.round(Math.min(580, cells * detail));
    const rows = Math.min(610, Math.max(12, Math.round((cols * h) / w / 1.49)));
    uniforms.uGrid.value.set(cols, rows);
    target.setSize(2 * cols, 2 * rows);
    sea.setSize(2 * cols, 2 * rows);
  };
  return { scene, camera, resize, uniforms };
}
