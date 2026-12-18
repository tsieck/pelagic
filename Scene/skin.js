export const vertex = `
attribute vec4 meta;
uniform mat4 uBones[25];
uniform vec4 uWings;
varying vec3 vRest, vPos, vNormal, vData;
mat2 turn(float a){float c=cos(a),s=sin(a); return mat2(c,s,-s,c);}
void main(){
 vec3 pos=position, n=normal;
 vData=meta.xyz; vRest=pos;
 if(meta.x>1.5 && meta.x<3.5){
   float hand=meta.x<2.5?1.:-1.;
   vec3 root=vec3(-2.78,-.53,hand*1.10);
   mat2 fan=turn((hand>0.?uWings.z:uWings.w)*hand*(.75+meta.y*.50));
   mat2 lift=turn((hand>0.?uWings.x:uWings.y)*hand*(.6+meta.y*.80));
   pos-=root; pos.xz=fan*pos.xz; pos.zy=lift*pos.zy; pos+=root;
   n.xz=fan*n.xz; n.zy=lift*n.zy;
 }
 float j=clamp((meta.w+6.)*2.,.0,23.999);
 mat4 a=uBones[int(j)], b=uBones[int(j)+1];
 mat4 bone=a+(b-a)*fract(j);
 vec4 world=modelMatrix*bone*vec4(pos,1.);
 vPos=world.xyz;
 vNormal=mat3(modelMatrix)*mat3(bone)*n;
 gl_Position=projectionMatrix*viewMatrix*world;
}`;

export const noise = `
float hash(vec2 p){
 vec3 o=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
 o+=dot(o,o.yzx+33.33);
 return fract((o.x+o.y)*o.z);
}
float noise2(vec2 p){
 vec2 f=fract(p),i=floor(p);
 f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
            mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float fbm(vec2 p){
 mat2 r=mat2(1.71,1.15,-1.15,1.71);
 float a=noise2(p)*.53;
 p=r*p+8.6; a+=noise2(p)*.27;
 p=r*p-4.3; a+=noise2(p)*.134;
 p=r*p+3.3; a+=noise2(p)*.066;
 return a;
}
`;

export const fragment =
  noise +
  `
varying vec3 vRest,vNormal,vPos,vData;
uniform float uTime, uInk;
float band(float x, float freq){
 return .5+.5*cos(x*freq);
}
void main(){
 vec3 p=vRest;
 float type=floor(vData.x+.5),s=vData.y,t=vData.z;
 vec3 V=normalize(cameraPosition-vPos);
 vec3 N=normalize(vNormal);
 if(dot(N,V)<0.) N*=-1.;
 float nv=clamp(dot(N,V),0.,1.);
 float rim=pow(1.-nv,2.);
 vec3 L=normalize(vec3(-.47,1.,.31));
 float nl=dot(N,L);
 float sun=max(0.,nl);
 float sky=N.y*.5+.5;
 float spec=pow(max(dot(N,normalize(L+V)),0.),22.);
 // Pigment patterns live in bind space, so they follow the skin.
 vec2 st=vec2(p.x+.24*p.z,p.y-.73*abs(p.z));
 float stain=fbm(st*vec2(2.0,3.1));
 float specks=noise2(st*22.5-.5);
 float patchy=fbm(st*vec2(4.1,6.4));
 float fleck=smoothstep(.74,.93,specks)*smoothstep(.36,.73,stain);
 float scratch=pow(noise2(vec2(p.x*2.,(p.y+.13*p.x+.2*abs(p.z))*60.)),8.);
 // Slowly moving refracted sunlight in world space.
 vec2 q=(vPos.xz+vPos.y*vec2(.49,-.38))*1.7;
 q+=.77*vec2(sin(q.y*1.2+uTime*.72),cos(q.x*.94-uTime*.45));
 float c=fbm(q+vec2(-.94,.18)*uTime);
 float caustic=1.-smoothstep(.0,.088,abs(c-.47));
 caustic=caustic*caustic*.78+c*c*.34;
 float marble=stain-.5+(patchy-.5)*.6;
 float pale=0., groove=0.,glint=0.,shade=1.;
 float mask=.60;
 if(type==0.){
   // Angle measured from the keel. Pleats converge under the jaw
   // and sweep aft as the throat merges with the abdomen.
   float a=abs(t-.5)*6.2831853;
   float ventral=3.14159265-a;
   float throat=1.-smoothstep(-1.09,.46,p.x+.55*marble);
   float collar=.61+throat*.76+.22*marble+.042*specks;
   float chest=1.-smoothstep(collar-.05,collar+.07,ventral);
   float stripe=ventral*(.89+.12*smoothstep(-5.9,-3.1,p.x))-.09*sin(p.x*.97+.14);
   stripe+=.024*p.x;
   float pulse=band(stripe,mix(42.,18.,uInk));
   float lines=smoothstep(.38,.81,pulse);
   groove=lines*chest*throat;
   glint=.26*smoothstep(.69,.98,1.-pulse)*chest*throat;
   pale=chest*(.67+.18*throat+.29*marble);
   pale+=.24*smoothstep(.71,.82,patchy)*smoothstep(.75,1.28,ventral);
   // Shade at the insertion of the pectoral muscles.
   float shoulder=length((p.xy-vec2(-2.50,-.63))*vec2(.87,1.34));
   shade-=.67*(1.-smoothstep(.3,.94,shoulder))*smoothstep(.4,1.,abs(p.z));
   shade-=.45*exp(-pow(abs(ventral-1.565)*15.,2.))*(1.-smoothstep(-4.,-3.39,p.x));
   glint+=.095*smoothstep(5.0,5.5,p.x);
 } else if(type==2. || type==3.){
   float edge=cos(6.283*t);
   float cap=smoothstep(.54,.86,s+marble*.49);
   float blaze=smoothstep(.38,.68,-edge+.5*marble);
   float inside=1.-smoothstep(-.5,.12,sin(6.283*t));
   pale=max(blaze,max(.64*inside,cap))*(.73+.38*marble);
   pale=max(pale,.75*smoothstep(.64,.76,stain+cap*.097));
   shade*=.66+.34*smoothstep(.06,.32,s);
   shade*=.91+.09*stain;
   if(type==3.) shade*=.78;
 } else if(type==4.){
   float border=smoothstep(.60,.90,cos(t*6.283)+marble*.5);
   float white=smoothstep(.07,.45,s+marble*.53)*(1.-smoothstep(.73,.92,s+marble*.34));
   pale=white*(1.-border)*(1.-smoothstep(-.5,.0,sin(6.283*t)))*.91+.2*border;
 } else if(type==5. || type==8.){ shade=.032;mask=type==5.?.703:.82; }
 else if(type==6.){ pale=.62;glint+=.23; }
 else if(type==7.){ shade=.75;glint+=.11; }
 else if(type==11.){ pale=.22+.42*patchy; }
 else if(type==12.){ pale=.85;glint+=.15; }
 // Slate blue dorsal skin, silver ventral pleats and turquoise rim light.
 vec3 dark=mix(vec3(.033,.091,.182),vec3(.114,.426,.597),sky*sky);
 dark+=vec3(.23,.49,.47)*sun*(.34+caustic*1.36);
 dark+=vec3(.41,.46,.40)*marble*.61;
 vec3 pearl=vec3(.503,.777,.831)+vec3(.39,.29,.19)*sky+.26*marble;
 vec3 ink=mix(dark,pearl,clamp(pale,0.,1.));
 ink+=glint*vec3(.74,.97,1.);
 ink*=1.-mix(.56,.87,uInk)*groove;
 ink+=vec3(.36,.64,.72)*rim*(.53+.47*sky);
 ink+=vec3(.81,.96,.96)*(spec*.27+fleck*.64+scratch*.26);
 ink*=shade;
 if(type==9. || type==10.){ ink=type==10.?vec3(1.):vec3(1.,.684,.26);mask=.82; }
 gl_FragColor=vec4(max(ink,vec3(.008,.021,.047)),mask);
}`;
