import * as T from 'three';
import { noise } from './skin.js';

export const quadVertex = `
varying vec2 vUv;
void main(){vUv=uv;gl_Position=vec4(position.xy,0.,1.);}`;
const water =
  noise +
  `
varying vec2 vUv;
uniform float uTime, uAspect;
uniform vec2 uLook;
void main(){
 float t=uTime, v=1.-vUv.y;
 float x=(vUv.x-.5)*uAspect;
 vec2 p=vec2(x,v)+uLook;
 float r=length((p-vec2(-.32,-.17))*vec2(.89,1.13));
 float falloff=exp(-r*2.17);
 // Fans of light projected from a patch in the moving surface.
 float ray=(p.x+.48)/(p.y+.58);
 float drift=.053*t;
 float beams=fbm(vec2(9.1*ray-drift,.12*t));
 float streaks=fbm(vec2(42.*ray+.14*t,.09*t));
 float shafts=pow(max(.0,beams*.9+streaks*.39-.24),2.2);
 float light=(.13+shafts*4.83)*falloff;
 light+=pow(max(.0,.59*streaks+beams-.52),3.1)*falloff*2.2;
 vec3 sea=mix(vec3(.008,.039,.108),vec3(.012,.139,.25),pow(1.-v,1.76));
 sea+=vec3(.072,.696,.744)*light;
 // Ripple bands and breaking highlights on a foreshortened plane.
 float h=v+.078+.012*uLook.y;
 vec2 w=vec2((x+.22*uLook.x)*.61/h,.78/h);
 float chop=fbm(w*.91+vec2(t*.18,-t*.53));
 float surf=fbm(w*vec2(1.12,2.3)+vec2(-t*.58,t*.11)+chop*1.92);
 float mask=1.-smoothstep(.022,.23,v+chop*.083-.045);
 float ripples=pow(smoothstep(.34,.86,surf*.65+chop*.35),1.7);
 float shine=exp(-abs(x+.32)*2.42);
 sea+=mask*(vec3(.12,.43,.43)*(.15+.49*shine)*chop+vec3(.87,1.,.94)*ripples*(.61+shine*2.41));
 sea*=1.-.39*smoothstep(.47,1.39,length(vec2(x,v)));
 sea+=vec3(.04,.17,.11)*shine*exp(-v*6.);
 gl_FragColor=vec4(sea,1.);
}`;
export function createOcean(scene, sky) {
  const uniforms = {
    uCell: { value: new T.Vector2() },
    uTime: { value: 0 },
    uAspect: { value: 1 },
    uLook: { value: new T.Vector2() },
  };
  const wall = new T.Mesh(
    new T.PlaneGeometry(2, 2),
    new T.ShaderMaterial({
      uniforms,
      vertexShader: quadVertex,
      fragmentShader: water,
      depthTest: false,
      depthWrite: false,
    }),
  );
  wall.frustumCulled = false;
  wall.renderOrder = -10;
  sky.add(wall);
  // Marine snow at different depths passes the camera at the apparent swim speed.
  const count = 1340,
    pos = [],
    attr = [];
  let seed = 87;
  const rand = () => (seed = (Math.imul(1664525, seed) + 1013904223) >>> 0) / 4294967296;
  for (let i = 0; i < count; i++) {
    pos.push(rand() * 40 - 20, rand() * 24 - 12, rand() * 25 - 15);
    attr.push(rand(), rand(), rand());
  }
  const snow = new T.BufferGeometry();
  snow.setAttribute('position', new T.Float32BufferAttribute(pos, 3));
  snow.setAttribute('aDrift', new T.Float32BufferAttribute(attr, 3));
  const snowMaterial = new T.ShaderMaterial({
    uniforms,
    vertexShader: `
  uniform float uTime;
  uniform vec2 uCell;
  attribute vec3 aDrift;
  varying float op;
  void main(){
   vec3 p=position;
   float k=aDrift.x;
   float t=uTime;
   p.x=mod(p.x+20.+t*(.74+.41*k)+.31*sin(t*.71+position.y),40.)-20.;
   p.y=mod(p.y+12.+.26*sin(t*.57+k*31.)+t*(aDrift.y-.43)*.31,24.)-12.;
   vec4 cam=modelViewMatrix*vec4(p,1.);
   gl_Position=projectionMatrix*cam;
   float depth=clamp(20./-cam.z,.45,1.5);
   gl_Position.xy=(floor((gl_Position.xy/gl_Position.w*.5+.5)*uCell)+.5)/uCell*2.*gl_Position.w-gl_Position.w;
   gl_PointSize=2.;
   op=(.19+.66*aDrift.z)*(.8+.2*cos(t*1.4+k*37.))*depth;
  }`,
    fragmentShader: `
  varying float op;
  void main(){
   float a=op*.86;
   if(a<.18)discard;
   gl_FragColor=vec4(vec3(.54,.9,1.)*a,.26);
  }`,
  });
  const dust = new T.Points(snow, snowMaterial);
  dust.frustumCulled = false;
  dust.renderOrder = 3;
  scene.add(dust);
  // Sparse eddies of rising bubbles beyond the animal, in the water column.
  const bits = [],
    sprays = [];
  for (let f = 0; f < 9; f++) {
    const center = rand() * 29 - 14.5,
      start = rand() * 19 - 9.5,
      depth = -2.2 - rand() * 6.8;
    for (let i = 0; i < 13; i++) {
      bits.push(center + (rand() - 0.5) * 0.64, start - rand() * 1.93, depth + rand() * 0.46);
      sprays.push(rand(), rand(), rand());
    }
  }
  const foam = new T.BufferGeometry();
  foam.setAttribute('position', new T.Float32BufferAttribute(bits, 3));
  foam.setAttribute('spray', new T.Float32BufferAttribute(sprays, 3));
  const bubbles = new T.Points(
    foam,
    new T.ShaderMaterial({
      uniforms,
      vertexShader: `
  attribute vec3 spray;
  uniform vec2 uCell;
  uniform float uTime;
  varying vec2 mark;
  void main(){
   vec3 p=position;
   float angle=uTime*2.07+spray.z*36.;
   p.y=mod(p.y+9.5+uTime*.832,19.)-9.5+sin(.73*angle)*.26;
   p.x=mod(p.x+15.+uTime*.742,30.)-15.+.15*sin(p.y*2.1)+.105*cos(angle);
   vec4 eye=modelViewMatrix*vec4(p,1.);
   gl_Position=projectionMatrix*eye;
   gl_Position.xy=((floor((gl_Position.xy/gl_Position.w*.5+.5)*uCell)+.5)/uCell*2.-1.)*gl_Position.w;
   gl_PointSize=2.;
   float fade=(1.-smoothstep(6.,9.,abs(p.y)))*clamp(21./-eye.z,.3,1.);
   mark=vec2(spray.x,(.17+.25*spray.y+.09*sin(angle))*fade);
  }`,
      fragmentShader: `
  varying vec2 mark;
  void main(){
    if(mark.y<.06) discard;
    gl_FragColor=vec4(vec3(.49,.88,1.)*mark.y,mark.x>.88?.36:mark.x>.39?.32:.26);
  }`,
    }),
  );
  bubbles.frustumCulled = false;
  scene.add(bubbles);
  return (t, aspect, yaw, pitch, grid) => {
    uniforms.uCell.value.copy(grid);
    uniforms.uAspect.value = aspect;
    uniforms.uTime.value = t;
    uniforms.uLook.value.set(yaw * 0.54, pitch * 0.29);
  };
}
