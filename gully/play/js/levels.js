/* Gully Foam War: level design. Three hand-laid maps built from the Blender kit plus textured boxes.
   game.js owns collision, destructibles and rules; this file decides what goes where.
   Each match mirrors the map left/right at random (M = 1 or -1) and shuffles the loose crates, cars and scatter. */
(function(){
'use strict';
const KIT=window.GULLY_KIT||{}, D2R=Math.PI/180;
const UVS={bark:1.4,planks:1.5,logend:.5,paint:2,rust:2,steel:1,corrug:1.2,concrete:2.5,plaster:3,brick:1.25,stone:1.8,rock:2.6,tile:2,carpet:2,fabric:.5,card:.8,plain:1,shingle:2,foliage:1,glass:1,glow:1,screen:1,asphalt:4};
const ROUGH={paint:.6,steel:.42,glass:.12,tile:.45,plain:.7,rust:.9};
window.GullyLevels=function(W){
const {wadd,addBox,addDestruct,boxes,near}=W, SM={}, GEO={}, TX={}; let guards=[], r=Math.random, M=1, acc=null, log=[], ready=false, uTime={value:0}, hf=null;
const pick=a=>a[r()*a.length|0], rr=(a,b)=>a+r()*(b-a);

// ---------------- materials ----------------
function tex(n){ if(TX[n]) return TX[n]; const src=window.GULLY_TEX&&GULLY_TEX[n]; if(!src) return null;
  const t=new THREE.Texture(), im=new Image(); im.onload=()=>{t.image=im;t.needsUpdate=true}; im.src=src; t.wrapS=t.wrapT=THREE.RepeatWrapping; t.flipY=false; t.anisotropy=Math.min(8,W.renderer.capabilities.getMaxAnisotropy()); if(n==='foliage'){t.wrapS=t.wrapT=THREE.ClampToEdgeWrapping} return TX[n]=t }
const rich=()=>!window.GFX||GFX.quality()!=='low';
function mat(n){
  if(SM[n]) return SM[n]; let m;
  if(n==='glow'||n==='screen'){ m=new THREE.MeshBasicMaterial({vertexColors:true}); if(window.GFX) GFX.glow(m,n==='glow'?2.2:1.5) }
  else if(n==='foliage'){
    m=new THREE.MeshStandardMaterial({vertexColors:true,map:tex(n),alphaTest:.42,side:THREE.DoubleSide,roughness:.95,metalness:0,color:'#ffffff'});
    m.onBeforeCompile=s=>{ s.uniforms.uT=uTime; // sway a little, and shade both faces of a leaf the same way
      s.vertexShader='uniform float uT;\n'+s.vertexShader.replace('#include <beginnormal_vertex>','vec3 objectNormal=normalize(normal+vec3(0.,.75,0.));').replace('#include <begin_vertex>','#include <begin_vertex>\nfloat sw=sin(uT*1.3+position.x*.6+position.z*.5)+.5*sin(uT*2.7+position.x*1.7);\ntransformed.x+=sw*.018*clamp(position.y,0.,3.);transformed.z+=sw*.011*clamp(position.y,0.,3.);');
      s.fragmentShader=s.fragmentShader.replace('#include <normal_fragment_begin>','float faceDirection=1.0;\nvec3 normal=normalize(vNormal);\nvec3 geometryNormal=normal;') };
  }
  else { m=new THREE.MeshStandardMaterial({vertexColors:true,map:tex(n),roughness:ROUGH[n]||.92,metalness:n==='steel'?.55:0,side:n==='fabric'?THREE.DoubleSide:THREE.FrontSide}); m.normalScale.set(.9,-.9) }
  m.userData.keep=true; m.name=n; SM[n]=m; quality1(n); return m;
}
function quality1(n){ const m=SM[n]; if(m.isMeshBasicMaterial||n==='foliage'||n==='glass') return; const w=rich()?tex(n+'_n'):null; if(m.normalMap!==w){m.normalMap=w;m.needsUpdate=true} }
function quality(){ Object.keys(SM).forEach(quality1); const e=rich()&&window.MODELS&&MODELS.env&&MODELS.env(); for(const n of['glass','steel','tile']) if(SM[n]&&e){SM[n].envMap=e;SM[n].envMapIntensity=n==='tile'?.25:.8;SM[n].needsUpdate=true} if(W.WM.water.isMeshStandardMaterial&&e){W.WM.water.envMap=e;W.WM.water.envMapIntensity=.55;W.WM.water.needsUpdate=true} }
const leafDepth=()=>{ if(!SM._ld){const d=new THREE.MeshDepthMaterial({depthPacking:THREE.RGBADepthPacking,map:tex('foliage'),alphaTest:.45,side:THREE.DoubleSide}); d.userData.keep=true; SM._ld=d} return SM._ld };
// splatted ground: three textures blended by a per-vertex weight, with a large-scale pass that hides tiling
function groundMat(a,b,c,big){
  const k='g'+a+b+c; if(SM[k]) return SM[k];
  const m=new THREE.MeshStandardMaterial({vertexColors:true,map:tex(a),roughness:1,metalness:0}); m.userData.keep=true; m.normalScale.set(.7,-.7); m.normalMap=rich()?tex(a+'_n'):null;
  m.customProgramCacheKey=()=>k; // same source text, different shader: keep three.js from sharing them
  m.onBeforeCompile=s=>{ s.uniforms.tB={value:tex(b)}; s.uniforms.tC={value:tex(c)};
    s.vertexShader='attribute vec3 splat; varying vec3 vSp;\n'+s.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvSp=splat;');
    s.fragmentShader='uniform sampler2D tB,tC; varying vec3 vSp;\n'+s.fragmentShader.replace('#include <map_fragment>',`vec3 sA=texture2D(map,vUv).rgb,sB=texture2D(tB,vUv).rgb,sC=texture2D(tC,vUv).rgb;
      float n1=texture2D(map,vUv*.093).g/.55; vec3 w=vSp*(.55+.9*vec3(sA.g,sB.r,sC.r)); w=w*w; w/=(w.x+w.y+w.z+1e-4); vec3 gc=sA*w.x+sB*w.y+sC*w.z; diffuseColor.rgb*=gc*mix(1.0,n1,${big===0?'0.0':'0.35'});`) };
  return SM[k]=m;
}

// ---------------- static geometry, merged per material and map cell ----------------
const CELL=26, cid=(x,z)=>((x+78)/CELL|0)+','+((z+78)/CELL|0);
const BF=[[1,0,0],[-1,0,0],[0,1,0],[0,-1,0],[0,0,1],[0,0,-1]], hexc=(()=>{const c={};return h=>c[h]||(c[h]=new THREE.Color(h))})();
function chunk(m,x,z){ const k=m+'@'+cid(x,z); return acc[k]||(acc[k]={m,items:[],nv:0,ni:0}) }
/* textured box. o: {t:tint, c:collide(true), ry:degrees, n:no shadow, g:grime at the base(true)} */
function bx(m,x0,x1,y0,y1,z0,z1,o){
  o=o||{}; const t=hexc(o.t||'#ffffff'); if(M<0){const a=x0;x0=-x1;x1=-a}
  const c=chunk(m+(o.n?'|n':''),(x0+x1)/2,(z0+z1)/2); c.items.push({b:[x0,x1,y0,y1,z0,z1],t,s:UVS[m]||1,ry:(o.ry||0)*M*D2R,rz:(o.rz||0)*M*D2R,rx:(o.rx||0)*D2R,v:o.v,g:o.g!==false&&y0<.3}); c.nv+=24; c.ni+=36;
  if(o.c!==false){ addBox(x0,x1,y0<.35?y0-1:y0,y1,z0,z1); boxes[boxes.length-1].m=m }
}
/* kit prop. o: {y, s:scale, sy, t:tint, solid(true), rx, rz, soft(true), sink} */
function put(n,x,z,deg,o){
  o=o||{}; const K=KIT[n]; if(!K) return; deg=((deg||0)*M%360+360)%360; x*=M; const s=o.s||1, sy=o.sy||s, a=deg*D2R, ca=Math.cos(a), sa=Math.sin(a); let y=o.y; if(y==null){ const g=W.GH(x,z); let lo=g; if(hf&&!K.tree&&K.c.length) for(const c of K.c) if(c[2]<.3) for(const u of [c[0],c[1]]) for(const v of [c[4],c[5]]) lo=Math.min(lo,W.GH(x+(u*ca+v*sa)*s,z+(v*ca-u*sa)*s)); y=Math.max(lo,g-.45)-(o.sink||0) }
  log.push({n,x,y,z,a,s,sy,t:o.t,rx:o.rx||0,rz:(o.rz||0)*M,ns:o.ns}); const n0=boxes.length;
  if(o.solid!==false) for(const [x0,x1,y0,y1,z0,z1] of K.c){
    const w=(x1-x0)*s, d=(z1-z0)*s, mx=(x0+x1)/2*s, mz=(z0+z1)/2*s, square=deg%90===0, nx=square?1:Math.max(1,Math.ceil(w/.75)), nz=square?1:Math.max(1,Math.ceil(d/.75));
    for(let i=0;i<nx;i++)for(let j=0;j<nz;j++){ const lx=mx-w/2+w*(i+.5)/nx, lz=mz-d/2+d*(j+.5)/nz, cx=x+lx*ca+lz*sa, cz=z-lx*sa+lz*ca, hw=w/nx/2, hd=d/nz/2, k=square?1:.9, ex=(Math.abs(hw*ca)+Math.abs(hd*sa))*k, ez=(Math.abs(hw*sa)+Math.abs(hd*ca))*k; addBox(cx-ex,cx+ex,y+(y0<0?-1:y0*sy),y+y1*sy,cz-ez,cz+ez) } }
  for(let i=n0;i<boxes.length;i++) boxes[i].m=n;
  if(K.soft&&o.soft!==false) W.bushes.push({x,z,y:y+K.soft*s*.62,r:K.soft*s});
}
const dst=(k,x,z,w,h,d,rot,y)=>{x*=M;return addDestruct(k,x,y!=null?y:W.GH(x,z)-.04,z,w,h,d,!!rot)};
const crate=(x,z,s,y)=>dst('crate',x,z,s||1,s||1,s||1,false,y), carton=(x,z,s,y)=>dst('cardboard',x,z,.9*(s||1),.7*(s||1),.8*(s||1),false,y), barrel=(x,z)=>dst('barrel',x,z,.68,1,.68);
function crates(x,z){ // a stack you can lean on: two side by side and one on top, or a mixed pair
  if(r()<.5){crate(x-.52,z);crate(x+.52,z+.1);crate(x+rr(-.3,.3),z+.05,.9,W.GH(x*M,z)+.95)} else {crate(x-.5,z,1.15);barrel(x+.55,z+.2);if(r()<.6)carton(x-.5,z,1,W.GH(x*M,z)+1.1)} }

function flush(){
  const g=new THREE.Group(); g.name='static'; const mt=new THREE.Matrix4(), e=new THREE.Euler(0,0,0,'YXZ'), q=new THREE.Quaternion(), p=new THREE.Vector3(), sc=new THREE.Vector3(), nm=new THREE.Matrix3(), v=new THREE.Vector3(), white=hexc('#ffffff');
  const ch={}; for(const k in acc) ch[k]={m:acc[k].m,items:acc[k].items.slice(),nv:acc[k].nv,ni:acc[k].ni};
  for(const L of log){ const parts=ready?GEO[L.n]:null;
    if(!parts){ // kit not loaded: plain blocks so cover is still visible
      for(const c of (KIT[L.n].c.length?KIT[L.n].c:[])){const k='plain@'+cid(L.x,L.z), C=ch[k]||(ch[k]={m:'plain',items:[],nv:0,ni:0}); C.items.push({b:[c[0]*L.s,c[1]*L.s,Math.max(0,c[2])*L.sy,c[3]*L.sy,c[4]*L.s,c[5]*L.s],t:hexc('#8d8a78'),s:1,at:L,g:true});C.nv+=24;C.ni+=36} continue }
    for(const P of parts){ const k=P.m+(L.ns?'|n':'')+'@'+cid(L.x,L.z), C=ch[k]||(ch[k]={m:P.m+(L.ns?'|n':''),items:[],nv:0,ni:0}); C.items.push({P,L}); C.nv+=P.n; C.ni+=P.idx.length } }
  for(const k in ch){ const C=ch[k], pos=new Float32Array(C.nv*3), nor=new Float32Array(C.nv*3), uv=new Float32Array(C.nv*2), col=new Float32Array(C.nv*3), idx=C.nv>65535?new Uint32Array(C.ni):new Uint16Array(C.ni); let o=0,i=0;
    for(const it of C.items){
      if(it.P){ const L=it.L,P=it.P,t=L.t?hexc(L.t):white; mt.compose(p.set(L.x,L.y,L.z),q.setFromEuler(e.set(L.rx,L.a,L.rz)),sc.set(L.s,L.sy,L.s)); nm.getNormalMatrix(mt);
        for(let j=0;j<P.n;j++){ v.fromArray(P.pos,j*3).applyMatrix4(mt).toArray(pos,(o+j)*3); v.fromArray(P.nor,j*3).applyMatrix3(nm).normalize().toArray(nor,(o+j)*3); uv[(o+j)*2]=P.uv[j*2]; uv[(o+j)*2+1]=P.uv[j*2+1]; col[(o+j)*3]=P.col[j*3]*t.r; col[(o+j)*3+1]=P.col[j*3+1]*t.g; col[(o+j)*3+2]=P.col[j*3+2]*t.b }
        for(let j=0;j<P.idx.length;j++) idx[i++]=P.idx[j]+o; o+=P.n;
      } else { const [x0,x1,y0,y1,z0,z1]=it.b, cx=(x0+x1)/2, cy=(y0+y1)/2, cz=(z0+z1)/2, h=[(x1-x0)/2,(y1-y0)/2,(z1-z0)/2], rot=it.ry||it.rx||it.rz; if(rot) q.setFromEuler(e.set(it.rx,it.ry,it.rz));
        for(const n of BF){ const a=n[0]?0:n[1]?1:2, u=a===0?2:0, w=a===1?2:1, S=n[a], b=o;
          for(const [su,sw] of [[-1,-1],[1,-1],[1,1],[-1,1]]){ const l=[0,0,0]; l[a]=S*h[a]; l[u]=su*h[u]; l[w]=sw*h[w]; v.set(l[0],l[1],l[2]); if(rot) v.applyQuaternion(q); if(it.at){v.x+=cx;v.y+=cy;v.z+=cz;v.applyAxisAngle(W.UP,it.at.a);v.x+=it.at.x;v.y+=it.at.y;v.z+=it.at.z} else {v.x+=cx;v.y+=cy;v.z+=cz}
            v.toArray(pos,o*3); v.set(n[0],n[1],n[2]); if(rot) v.applyQuaternion(q); v.toArray(nor,o*3);
            const fu=rot?l[u]:(u===0?pos[o*3]:pos[o*3+2]), fw=w===1?-(rot?l[1]:pos[o*3+1]):(rot?l[2]:pos[o*3+2]); if(it.v){uv[o*2]=fw/it.s;uv[o*2+1]=fu/it.s} else {uv[o*2]=fu/it.s;uv[o*2+1]=fw/it.s}
            const dk=(it.g&&sw<0&&a!==1&&!rot?.74:1)*(n[1]<0?.72:1); col[o*3]=it.t.r*dk; col[o*3+1]=it.t.g*dk; col[o*3+2]=it.t.b*dk; o++ }
          if(a===0?S>0:a===1?S>0:S<0){idx[i++]=b;idx[i++]=b+2;idx[i++]=b+1;idx[i++]=b;idx[i++]=b+3;idx[i++]=b+2} else {idx[i++]=b;idx[i++]=b+1;idx[i++]=b+2;idx[i++]=b;idx[i++]=b+2;idx[i++]=b+3} } } }
    const G=new THREE.BufferGeometry(); G.setAttribute('position',new THREE.BufferAttribute(pos,3)); G.setAttribute('normal',new THREE.BufferAttribute(nor,3)); G.setAttribute('uv',new THREE.BufferAttribute(uv,2)); G.setAttribute('color',new THREE.BufferAttribute(col,3)); G.setIndex(new THREE.BufferAttribute(idx,1));
    const ns=C.m.endsWith('|n'), n=C.m.replace('|n',''), me=new THREE.Mesh(G,mat(n)); me.castShadow=!ns&&n!=='glow'&&n!=='screen'&&n!=='glass'; me.receiveShadow=true; if(n==='foliage') me.customDepthMaterial=leafDepth(); g.add(me) }
  return g;
}
let stat=null; function finish(){ stat=flush(); wadd(stat) }
function begin(rng,mirror){ guards=[]; r=rng; M=mirror; acc={}; log=[]; feet=[]; hf=null }
// swap plain blocks for the real kit once it has loaded, without touching collision
function kitLoaded(scene){
  scene.traverse(o=>{ if(!o.isMesh) return; let n=o.name; if(!KIT[n]&&o.parent) n=KIT[o.parent.name]?o.parent.name:n.replace(/_\d+$/,''); const g=o.geometry, a=g.attributes, c=a.color, N=a.position.count, col=new Float32Array(N*3), k=c?(c.normalized||!(c.array instanceof Float32Array)?1/(c.array instanceof Uint16Array?65535:255):1):0;
    for(let i=0;i<N;i++) for(let j=0;j<3;j++) col[i*3+j]=c?c.array[i*c.itemSize+j]*k:1;
    (GEO[n]=GEO[n]||[]).push({m:o.material.name.replace(/\.\d+$/,''),n:N,pos:a.position.array,nor:a.normal.array,uv:a.uv.array,col,idx:g.index.array}) });
  ready=true; for(const n in GEO) for(const P of GEO[n]) mat(P.m); mat('plain'); quality();
  if(stat&&stat.parent){ const p=stat.parent; p.remove(stat); stat.children.forEach(m=>m.geometry.dispose()); stat=flush(); p.add(stat) } W.destructs.forEach(dress);
}
const KG={}; function kitMesh(n){ if(!ready||!GEO[n]) return null; const g=new THREE.Group(); for(const P of (KG[n]||(KG[n]=GEO[n].map(P=>{const G=new THREE.BufferGeometry();for(const [k,a,s] of [['position',P.pos,3],['normal',P.nor,3],['uv',P.uv,2],['color',P.col,3]])G.setAttribute(k,new THREE.BufferAttribute(a,s));G.setIndex(new THREE.BufferAttribute(P.idx,1));G.userData.keep=true;return {G,m:P.m}})))){const me=new THREE.Mesh(P.G,mat(P.m));me.castShadow=P.m!=='glass';me.receiveShadow=true;g.add(me)} return g }
const SEE=()=>SM._see||(()=>{const m=new THREE.MeshStandardMaterial({color:'#bfe0ea',transparent:true,opacity:.26,roughness:.08,metalness:0});m.userData.keep=true;return SM._see=m})();
function dress(D){ const k=kitMesh('d_'+D.kind); if(!k||D.dressed) return; D.dressed=true; while(D.g.children.length){const c=D.g.children[0];D.g.remove(c);if(c.geometry&&!c.geometry.userData.keep)c.geometry.dispose()} k.scale.set(D.w,D.h,Math.max(D.d,.05)); if(D.kind==='glass') k.children.forEach(m=>{if(m.material.name==='glass'){m.material=SEE();m.receiveShadow=false}}); D.g.add(k) }

// ---------------- builders ----------------
/* a railing only players feel (used by the desktop version): nobody hops over it by accident, darts still pass */
const guard=(x0,x1,z0,z1,y0,y1)=>{ if(M<0){const a=x0;x0=-x1;x1=-a} guards.push([x0,x1,y0,y1,z0,z1]) };
/* sloping handrail beside a stair. it runs along z: from (z0,y0) to (z1,y1) */
const handrail=(x,z0,y0,z1,y1)=>{ const L=Math.hypot(z1-z0,y1-y0), a=-Math.atan2(y1-y0,z1-z0)/D2R, zc=(z0+z1)/2, yc=(y0+y1)/2, k=Math.abs(z1-z0)<.01; if(k) return; const q=z1>z0?a:a+180;
  for(const h of [.5,.92]) bx('planks',x-.035,x+.035,yc+h-.035,yc+h+.035,zc-L/2,zc+L/2,{t:'#cdc2b0',c:false,g:false,rx:q}); const n=Math.max(1,Math.round(L/1.3)); for(let i=0;i<=n;i++){const t=i/n,z=z0+(z1-z0)*t,y=y0+(y1-y0)*t; bx('planks',x-.045,x+.045,y-.1,y+.95,z-.045,z+.045,{t:'#93867a',c:false,g:false,v:1})} };
const W1='#cdc2b0', W2='#93867a', W3='#e6dece';
function stairs(m,x,z,dir,w,h,o){ // climbs toward dir (0:-z 1:+x 2:+z 3:-x) from (x,z), centre of the first step's edge
  o=o||{}; const y0=o.y||0, n=Math.ceil(h/.28), rise=h/n, run=.42;
  for(let i=0;i<n;i++){ const a=i*run,b=(i+1)*run+.02, top=y0+(i+1)*rise, lo=o.open?Math.max(y0,top-.55):y0; const [X0,X1,Z0,Z1]=dir===0?[x-w/2,x+w/2,z-b,z-a]:dir===2?[x-w/2,x+w/2,z+a,z+b]:dir===1?[x+a,x+b,z-w/2,z+w/2]:[x-b,x-a,z-w/2,z+w/2]; bx(m,X0,X1,lo-(i<1?.3:0),top,Z0,Z1,{t:o.t||(i%2?'#ffffff':'#eeeae2')});
    if(top-y0>.5) for(const e of [-1,1]) dir%2===0?guard(x+e*(w/2+.05)-.05,x+e*(w/2+.05)+.05,Z0,Z1,lo,top+2.2):guard(X0,X1,z+e*(w/2+.05)-.05,z+e*(w/2+.05)+.05,lo,top+2.2) }
  if(o.open&&dir%2===0) for(const e of [-1,1]) handrail(x+e*(w/2+.02),z+(dir?1:-1)*run*1.5,y0+rise*2,z+(dir?1:-1)*(n*run-.1),y0+h);
  return n*run }
/* stairs that start at the top edge (x,zt) of a deck and go down until they really meet the ground. dir 0 climbs to -z, 2 to +z */
let feet=[];
function climb(m,x,zt,dir,w,top,o){
  o=o||{}; const run=.42, rise=.265, q=dir===2?-1:1, X=x*M, n0=40; let i=0, z=zt;
  const posts=[];
  for(;i<n0;i++){ const a=zt+q*i*run, b=a+q*(run+.02), t=top-i*rise, zc=(a+b)/2, g=Math.min(W.GH(X-w/2,zc),W.GH(X+w/2,zc),W.GH(X,zc)); if(t<=g+.06) break; z=b;
    const low=t-g<.62; bx(m,x-w/2,x+w/2,low?g-.35:t-.3,t,Math.min(a,b),Math.max(a,b),{t:o.t||(i%2?'#ffffff':'#eeeae2')}); if(!low&&i%4===1) posts.push([zc,t-.3,g]); if(t-g>.5) for(const e of [-1,1]) guard(x+e*(w/2+.05)-.05,x+e*(w/2+.05)+.05,Math.min(a,b),Math.max(a,b),t-.3,t+2.2) }
  if(i>3) for(const e of [-1,1]) handrail(x+e*(w/2+.02),zt+q*(i-1.5)*run,top-(i-1.5)*rise,zt+q*.1,top);
  for(const [pz,t,g] of posts) for(const sx of [-1,1]) bx(m,x+sx*(w/2-.09)-.08,x+sx*(w/2-.09)+.08,g-.35,t,pz-.08,pz+.08,{t:W2,v:1});
  feet.push([x,z,w,q]); return z }
/* wall along an axis with openings. ops: [centre, width, y0, y1, fill] fill: 'glass' | 'frame' | undefined */
function wall(ax,at,a,b,y0,y1,th,m,t,ops,o){
  ops=(ops||[]).slice().sort((p,q)=>p[0]-q[0]); const S=(u0,u1,v0,v1)=>{if(u1-u0<.03||v1-v0<.03)return; ax==='x'?bx(m,u0,u1,v0,v1,at-th/2,at+th/2,Object.assign({t},o)):bx(m,at-th/2,at+th/2,v0,v1,u0,u1,Object.assign({t},o))}; let u=a;
  for(const [c,w,p,q,fill] of ops){ const l=c-w/2,h=c+w/2; S(u,l,y0,y1); if(p>y0) S(l,h,y0,p); if(y0>1&&p>y0+.3) ax==='x'?guard(l,h,at-th/2,at+th/2,y0,y1):guard(at-th/2,at+th/2,l,h,y0,y1); if(q<y1) S(l,h,q,y1); u=h;
    const f=(m2,u0,u1,v0,v1,d,t2,cc)=>ax==='x'?bx(m2,u0,u1,v0,v1,at-d,at+d,{t:t2,c:cc,g:false}):bx(m2,at-d,at+d,v0,v1,u0,u1,{t:t2,c:cc,g:false});
    if(fill!=='none'){ const tr=o&&o.trim||'#e8e0cc', d=th/2+.04; f('planks',l-.08,l+.04,p,q+.1,d,tr,false); f('planks',h-.04,h+.08,p,q+.1,d,tr,false); f('planks',l-.08,h+.08,q-.02,q+.12,d+.02,tr,false); if(p>y0+.1) f('concrete',l-.14,h+.14,p-.1,p+.02,d+.1,'#f0ece0',false) }
    if(fill==='glass') dst('glass',ax==='x'?c:at,ax==='x'?at:c,w-.1,q-p-.04,.05,ax!=='x',p+.02);
    if(fill==='bars'){ f('planks',c-.04,c+.04,p,q,.03,o&&o.trim||'#e8e0cc',false); f('planks',l,h,(p+q)/2-.04,(p+q)/2+.04,.03,o&&o.trim||'#e8e0cc',false) } }
  S(u,b,y0,y1) }
// decorative upper storeys: rows of recessed windows with sills and lintels
function facade(x0,x1,z0,z1,y0,y1,m,t,sides,trim){
  bx(m,x0,x1,y0,y1,z0,z1,{t,g:false}); trim=trim||'#d8d0bc'; const fl=Math.max(1,Math.floor((y1-y0-.5)/2.9));
  for(const s of sides||'NSEW'){ const X=s==='N'||s==='S', a=X?x0:z0, b=X?x1:z1, n=Math.max(1,Math.floor((b-a)/2.5)), st=(b-a)/n, at=s==='N'?z0:s==='S'?z1:s==='W'?x0:x1, o=s==='N'||s==='W'?-1:1;
    const f=(m2,u0,u1,v0,v1,d0,d1,t2)=>{const p=at+o*d0,q=at+o*d1,l=Math.min(p,q),h=Math.max(p,q);X?bx(m2,u0,u1,v0,v1,l,h,{t:t2,c:false,g:false}):bx(m2,l,h,v0,v1,u0,u1,{t:t2,c:false,g:false})};
    for(let k=0;k<fl;k++) for(let i=0;i<n;i++){ const c=a+st*(i+.5), y=y0+.75+k*2.9; if(y+1.6>y1) continue; const lit=r()<.1, brd=r()<.2;
      f('planks',c-.62,c+.62,y-.08,y+1.62,-.02,.05,trim); if(brd){for(let j=0;j<4;j++)f('planks',c-.6,c+.6,y+.08+j*.38,y+.36+j*.38,.05,.09,W2)} else {f(lit?'glow':'glass',c-.5,c+.5,y,y+1.52,.0,.06,lit?'#6a4c26':pick(['#1c2429','#263036','#1a2024'])); f('planks',c-.03,c+.03,y,y+1.52,.05,.075,trim); f('planks',c-.5,c+.5,y+.74,y+.8,.05,.075,trim)} f('concrete',c-.72,c+.72,y-.18,y-.06,0,.16,'#e8e2d4') }
    f('concrete',a-.12,b+.12,y1-.35,y1,0,.28,'#ddd6c6'); f('concrete',a-.05,b+.05,y0-.02,y0+.2,0,.14,'#ddd6c6') } }
function flat(m,x0,x1,z0,z1,y,t,n){ bx(m,x0,x1,y-.06,y,z0,z1,{t,c:false,g:false,n:n!==false}) }
const free=(x,z,p)=>{x*=M;return !near(x,z).some(b=>x>b.x0-p&&x<b.x1+p&&z>b.z0-p&&z<b.z1+p&&b.y1>W.GH(x,z)+.2)};
function sign(x,y,z,s){ const t=W.sign(), g=new THREE.Mesh(new THREE.BoxGeometry(4.4*s,1.1*s,.1),[W.WM.log,W.WM.log,W.WM.log,W.WM.log,W.WM.log,new THREE.MeshLambertMaterial({map:t})]); g.position.set(x,y,z); g.castShadow=true; wadd(g) } // -Z face carries the lettering
/* the promise of every map: nobody crosses more than a few metres without something to hide behind */
function fillCover(list,step,reach,skip){
  for(let x=-33;x<=33;x+=step) for(let z=-41;z<=25;z+=step){ const px=x+rr(-1.2,1.2), pz=z+rr(-1.2,1.2), wx=px*M; if(skip&&skip(px,pz)) continue;
    const g=W.GH(wx,pz); if(near(wx,pz).some(b=>b.y1-g>.7&&b.y1-g<9&&b.y0<g+.6&&Math.max(b.x0-wx,wx-b.x1,0)**2+Math.max(b.z0-pz,pz-b.z1,0)**2<reach*reach)) continue; if(!free(px,pz,1.3)) continue; pick(list)(px,pz) } }

// ================= THE CREEK =================
/* South: the bus fort. A creek bed snakes from the south-west to the north-east and works as a natural trench.
   West bank: ruined mill. Centre: treehouse with a rope bridge over the water. East: sawmill shed.
   North: camp on the right, crag and watchtower on the left, then the scouts' palisade. */
function creekParams(TP){ Object.assign(TP,{a1:9*M,f1:.055,p1:-3.44,a2:1.5*M,f2:.17,p2:1,c:-4*M,depth:1.75}) }
function creek(TP,creekX){
  const cx=z=>creekX(z)*M;
  const hills=[[-25,-26,2.4,10],[29,0,1.7,8],[16,21,1.0,5],[-30,2,1.3,7],[4,-22,.7,5]], pads=[[0,36,8,5.5,.1],[-22,14,7.5,7.5,.2],[25,15,7.5,6.5,.25],[9,6,5,5,.15],[-11,4,3,3,.1],[24,-13,7,5.5,.3],[2,-38,13,5,.15]];
  const N=131; hf=new Float32Array(N*N); const nz=(x,z)=>.32*Math.sin(x*.13+1)*Math.cos(z*.11)+.18*Math.sin(x*.31+z*.23)+.07*Math.sin(x*.9)*Math.cos(z*.8);
  for(let j=0;j<N;j++)for(let i=0;i<N;i++){ const wx=i-65,x=wx*M,z=j-65,dx=x-cx(z); let h=nz(x,z); for(const [a,b,H,R] of hills){const d=Math.hypot(x-a,z-b)/R;if(d<1)h+=H*(1-d*d)*(1-d*d)*(1+.4*d)}
    let k=0,ph=0; for(const [a,b,hx,hz,H] of pads){const d=Math.max(Math.abs(x-a)-hx,Math.abs(z-b)-hz,0),w=1-Math.min(1,d/3);if(w>k){k=w;ph=H}} k=k*k*(3-2*k); h=h*(1-k)+ph*k;
    h-=1.75*Math.exp(-((dx*dx)/11)); const ex=Math.max(0,Math.abs(x)-34),ez=Math.max(0,Math.abs(z)-42),up=8.5*(1-Math.exp(-(ex*ex+ez*ez)/70)); hf[j*N+i]=h+up*(1+.18*Math.sin(x*.31+z*.17)) }
  W.setHF(hf);
  const path=[[[0,34],[1,24],[6,16],[11.5,14]],[[1,24],[-6,20],[-15,14]],[[11,14],[17,10],[16,0],[9,-9],[2,-12],[-6,-12]],[[-6,-12],[-15,-16],[-13,-26],[0,-32]],[[16,0],[20,-8],[14,-22],[8,-32]],[[6,16],[18,16]]];
  const pd=(x,z)=>{let m=9;for(const P of path)for(let i=0;i<P.length-1;i++){const [ax,az]=P[i],[bx_,bz]=P[i+1],vx=bx_-ax,vz=bz-az,t=Math.max(0,Math.min(1,((x-ax)*vx+(z-az)*vz)/(vx*vx+vz*vz)));m=Math.min(m,Math.hypot(x-ax-vx*t,z-az-vz*t))}return m};
  ground(130,130,(x,z)=>hf[(z+65)*N+x+65],(x,z)=>{const X=x*M,d=Math.abs(X-cx(z)),h=hf[Math.min(N-1,z+65)*N+x+65],p=pd(X,z)+Math.sin(x*1.3)*.4; const bed=h>.6?0:Math.max(0,1-d/3.4),dirt=Math.max(0,1-Math.abs(p)/1.9)+Math.max(0,1-Math.abs(d-4)/1.6)*.8*1+(h>1.2&&h<7&&(Math.abs(X)>34||Math.abs(z)>42)?.35+.5*Math.max(0,Math.sin(x*.5+z*.9)):0); const n=.9+.1*Math.sin(x*.4)*Math.cos(z*.5); return [1-Math.min(1,dirt+bed),Math.min(1,dirt)*(1-bed),bed*1.4, n,n,n]},groundMat('grass','dirt','gravel'),3);
  const wt=wadd(new THREE.Mesh(new THREE.PlaneGeometry(130,130),W.WM.water)); wt.rotation.x=-Math.PI/2; wt.position.y=W.WATER; const wu=wt.geometry.attributes.uv; if(!W.WM.water.map) for(let i=0;i<wu.count;i++) wu.setXY(i,wu.getX(i)*18,wu.getY(i)*18);
  // --- fort
  put('schoolbus',0,37.2,0,{sink:.12}); sign(0,4.35,37,1); for(const [x,z,d] of [[-6,27.2,8],[-3.1,26.7,4],[3.1,26.7,-4],[6,27.2,-8]]) put('sandbags',x,z,d);
  put('log_stack',-9.5,31,90); put('picnic',8.6,33.5,20); put('campfire',9.6,29.6,0); put('stump',7.9,29,0); put('stump',10.8,28.4,40); for(const z of [24.4,27.5,33.5]) put('palisade',13.2,z,90); put('palisade_low',13.2,30.5,90); crates(-6.8,33.6); barrel(6.2,31.4); put('canoe',-12.5,36,35); put('lamp',-5.6,34.6,0,{s:.62});
  // --- treehouse: deck at 2.9 m around a big oak, stairs on the south side, rope bridge to the west platform
  const dy=3.05; put('oak_b',9,6,0,{s:1.35,sy:1.95,y:.1});
  const deck=(x0,x1,z0,z1,y,al)=>{addBox(...(M>0?[x0,x1]:[-x1,-x0]),y-.18,y,z0,z1); const L=al?z1-z0:x1-x0,n=Math.round(L/.3),w=L/n; for(let i=0;i<n;i++){const a=(al?z0:x0)+i*w;al?bx('planks',x0,x1,y-.07,y,a+.012,a+w-.012,{t:pick([W1,W3,W1]),c:false,g:false}):bx('planks',a+.012,a+w-.012,y-.07,y,z0,z1,{t:pick([W1,W3,W1]),c:false,g:false,v:1})}};
  const beam=(x0,x1,z0,z1,y)=>bx('planks',x0,x1,y-.26,y-.08,z0,z1,{t:W2,c:false,g:false}), post=(x,z,y)=>bx('planks',x-.13,x+.13,W.GH(x*M,z)-.3,y-.08,z-.13,z+.13,{t:W2,v:1});
  const rail=(x0,x1,z0,z1,y)=>{const X=x1-x0>z1-z0,L=X?x1-x0:z1-z0,n=Math.round(L/.28);addBox(...(M>0?[x0,x1]:[-x1,-x0]),y,y+1.0,z0,z1);guard(x0,x1,z0,z1,y,y+2.3);for(let i=0;i<n;i++){const a=(X?x0:z0)+i*L/n,b=a+L/n-.02,h=y+.86+r()*.18;X?bx('planks',a,b,y,h,z0,z1,{t:pick([W1,W2,W3]),c:false,g:false,v:1}):bx('planks',x0,x1,y,h,a,b,{t:pick([W1,W2,W3]),c:false,g:false,v:1})}};
  for(const q of [[5.2,8.45,2.6,9.4],[9.55,12.8,2.6,9.4],[8.4,9.6,2.6,5.4],[8.4,9.6,6.6,9.4]]) deck(...q,dy,true); for(const z of [2.8,6,9.2]) beam(5.2,12.8,z-.08,z+.08,dy); for(const x of [5.4,12.6]) for(const z of [2.9,6,9.1]) post(x,z,dy);
  rail(5.2,12.8,2.55,2.67,dy); rail(12.72,12.84,2.6,9.4,dy); rail(5.2,9.9,9.34,9.46,dy); rail(5.16,5.28,2.6,3.5,dy); rail(5.16,5.28,5.4,9.4,dy); climb('planks',11.4,9.39,0,1.7,dy,{t:W1}); crate(11.9,3.5,.9,dy); carton(6,8.6,1,dy);
  bx('shingle',5.6,9.2,dy+2.35,dy+2.43,2.7,5.6,{t:'#a07a5a',c:false,rx:-8,g:false}); for(const [x,z] of [[5.8,2.9],[9,2.9],[5.8,5.4],[9,5.4]]) bx('planks',x-.06,x+.06,dy,dy+2.4,z-.06,z+.06,{t:W2,v:1,g:false});
  deck(-8.4,5.2,3.55,5.35,dy,false); for(const z of [3.5,5.4]){ for(let i=0;i<=9;i++){ const x=-8.3+i*1.49; bx('bark',x-.05,x+.05,dy,dy+1.05,z-.05,z+.05,{c:false,g:false}) } for(const h of [.45,.98]) bx('fabric',-8.4,5.2,dy+h,dy+h+.05,z-.025,z+.025,{t:'#b89a68',c:false,g:false}); addBox(...(M>0?[-8.4,5.2]:[-5.2,8.4]),dy+.9,dy+1.05,z-.05,z+.05);guard(-8.4,5.2,z-.05,z+.05,dy,dy+2.3) } post(-1.0+5.2,4.45,dy); post(-7.6,4.45,dy);
  deck(-13,-8.4,1.8,7.2,dy,true); for(const z of [2,4.5,7]) beam(-13,-8.4,z-.08,z+.08,dy); for(const x of [-12.8,-8.6]) for(const z of [2,7]) post(x,z,dy); rail(-13,-8.4,7.1,7.22,dy); rail(-13.06,-12.94,1.8,7.2,dy); rail(-8.46,-8.34,5.45,7.2,dy); rail(-8.46,-8.34,1.8,3.45,dy); rail(-10.6,-8.4,1.74,1.86,dy); climb('planks',-11.8,1.84,2,1.6,dy,{t:W1}); put('sandbags_low',-10.6,6.2,0,{y:dy}); crates(-10.6,4); crates(10.6,7.6); barrel(7,4.2);
  const legs=(x,z,y)=>{for(const a of [-1.25,1.25])for(const b of [-1.25,1.25]){const g=W.GH((x+a)*M,z+b); if(g<y+.05) bx('planks',x+a-.15,x+a+.15,g-.4,y+.12,z+b-.15,z+b+.15,{t:W2,v:1})}};
  const towerGuard=(x,z,y)=>{for(const [a,b,c,d,e,f] of KIT.watchtower.c) if(c>2.85&&c<2.95) guard(x+a,x+b,z+e,z+f,y+2.9,y+5.1)};
  // --- mill lookout: a deck on top of the ruin, stairs from the north, a gap to jump down on the creek side
  { const y=3.0; deck(-27.5,-22.8,14.8,19.5,y,true); for(const z of [15,17.1,19.3]) beam(-27.5,-22.8,z-.08,z+.08,y); for(const x of [-27.3,-23]) for(const z of [15,19.3]) post(x,z,y);
    rail(-25.2,-22.8,14.74,14.86,y); rail(-27.56,-27.44,14.8,19.5,y); rail(-27.5,-22.8,19.44,19.56,y); rail(-22.86,-22.74,14.8,17.3,y); climb('planks',-26.1,14.81,2,1.6,y,{t:W1}); crate(-23.6,15.7,.9,y); put('sandbags_low',-24.4,18.9,0,{y}) }
  // --- ruined mill, west
  for(const [n,x,z,d] of [['ruin_tall',-26.4,20,0],['ruin_mid',-23.4,20,180],['ruin_low',-18.3,20,0],['ruin_tall',-28,17.4,90],['ruin_mid',-28,11.4,90],['ruin_low',-28,8.6,90],['ruin_mid',-25.8,8,0],['ruin_tall',-20.2,8,180],['ruin_low',-17,9.4,90],['ruin_tall',-16.8,17.6,-90],['ruin_mid',-22.4,14.2,90],['ruin_low',-19.8,13.2,0]]) put(n,x,z,d);
  put('waterwheel',cx(15)-3.6,15,90,{y:-.5}); put('rubble',-21,16.4,30); put('ivy',-26.4,20.3,0,{solid:false}); put('ivy',-20.2,8.35,0,{solid:false}); crates(-25.4,17.6); barrel(-18.4,18.4); barrel(-19,9.6); put('dead_tree',-30.6,22,0);
  // --- sawmill, east: roofed, open south side, half walls on the north and east
  for(const x of [18.6,25,31.4]) for(const z of [9.4,20.6]) bx('planks',x-.16,x+.16,-.3,4.1,z-.16,z+.16,{t:W2,v:1}); for(const [z,q] of [[12,12],[18,-12]]) bx('shingle',17.6,32.4,z<15?4.35:4.35,z<15?4.45:4.45,z-3.4,z+3.4,{t:'#9a7458',c:false,rx:-q,g:false}); bx('planks',17.8,32.2,4.98,5.16,14.9,15.1,{t:W2,c:false,g:false});
  wall('x',9.4,18.7,31.3,.1,3.4,.1,'planks',W1,[[21.6,1.9,.1,2.6,'none'],[25.6,2.4,1.15,2.3,'none'],[29.3,1.6,1.15,2.3,'none']]); wall('z',31.4,9.4,20.6,.1,3.4,.1,'planks',W1,[[12.4,2,1.15,2.3,'none'],[17.6,2.0,.1,2.6,'none']]); wall('x',20.6,18.7,24.6,.1,1.15,.1,'planks',W3,[]);
  put('sawtable',25.4,14.6,90); put('lumber',21,16.6,90); put('lumber',21.4,12.9,0); put('log_stack',34.6,15,90); put('log_stack',21.6,24.2,8); crates(19.8,11.6);
  { const y=2.8; deck(26,31.2,11.4,17.8,y,true); for(const z of [11.6,14.6,17.6]) beam(26,31.2,z-.08,z+.08,y); for(const x of [26.2,31]) for(const z of [11.6,17.6]) post(x,z,y); // sawmill loft
    rail(25.94,26.06,11.4,13.9,y); rail(25.94,26.06,15.5,17.8,y); rail(26,31.2,11.34,11.46,y); rail(31.14,31.26,11.4,17.8,y); rail(26,29.0,17.74,17.86,y); climb('planks',29.95,17.79,0,1.6,y,{t:W1}); crate(27,12.3,.9,y); crate(30.4,13,1,y); carton(28,12.2,1,y) }
  barrel(29.9,16.4); put('sandbags',15.6,12.2,70);
  // --- crossings and cover along the creek
  const bz=-12, bc=cx(bz), by=.22; deck(bc-5.4,bc+5.4,bz-1.3,bz+1.3,by,false); for(const z of [bz-1.35,bz+1.35]){for(let x=-5.2;x<=5.3;x+=2.6)bx('planks',bc+x-.07,bc+x+.07,-1.9,by+.95,z-.07,z+.07,{t:W2,v:1,c:false});bx('planks',bc-5.4,bc+5.4,by+.82,by+.92,z-.05,z+.05,{t:W1,c:false,g:false});bx('planks',bc-5.4,bc+5.4,by+.4,by+.5,z-.03,z+.03,{t:W1,c:false,g:false})}
  put('log_fallen',cx(-29)-2.15,-29,0,{y:-.98}); put('log_fallen',cx(-29)+2.15,-28.8,184,{y:-1.0}); for(const [d,z,n] of [[-1.2,21,'rock_a'],[1.1,22,'rock_a'],[0,-3.5,'rock_b'],[-1.6,-20,'rock_b'],[1.8,-21.4,'rock_a'],[1.2,11,'rock_a'],[-1.4,31,'rock_b']]) put(n,cx(z)+d,z,d*50,{sink:.2});
  put('pipe',-15.4,-6.5,90); put('pipe',-15.4,-10.2,78); put('rock_c',-19.5,-6,20); put('pipe',15.6,-4.4,14); put('sandbags',18.6,-3,60); put('rubble',12.8,-7.4,0);
  // --- middle ground
  for(const [n,x,z,d] of [['log_fallen',1.5,20.4,12],['rock_c',9.5,20.6,-20],['ruin_low',-6.6,16,20],['palisade_low',3,13,-10],['palisade_low',17.4,2.6,90],['rock_c',21,3.4,40],['log_fallen',24.6,-1.6,70],['rock_d',31.4,2.6,80],['rock_b',26,5,0],['stump',14.6,0,0],['log_fallen',9.4,-3.4,-20],['rock_c',-19,.6,60],['log_fallen',-23.6,3.4,-30],['rock_b',-28.6,-3,30],['rock_c',-32.4,8,80],['sandbags_low',-6.6,-6.8,-15],['palisade_low',9.2,-15.4,10],['rock_b',14.6,-12,0],['rock_c',-9.6,-17.6,15],['log_fallen',-3.4,-21,40],['stump',-15.2,-21,0],['rock_b',3.2,-25,50]]) put(n,x,z,d);
  // --- camp, north-east
  put('camper',24.4,-9.4,-14); put('tent',17.6,-15.4,30); put('tent',30.6,-15.8,100); put('campfire',24.2,-15.2,0); put('log_fallen',23.6,-18,6,{s:.75}); put('picnic',28.6,-11.4,80); put('canoe',19.4,-19.6,-30); crates(20.4,-12.6); barrel(27.6,-18.6); put('stump',26.6,-14.4,0); put('sandbags',30.8,-6.4,20);
  // --- crag and watchtower, north-west
  for(const [n,x,z,d] of [['rock_d',-30.4,-22,20],['rock_c',-26.4,-17.6,-10],['rock_d',-19,-24.6,100],['rock_slab',-22.6,-19.6,30],['rock_b',-30,-30.6,0],['rock_c',-33.4,-14,70]]) put(n,x,z,d); const th=W.GH(-25*M,-30); put('watchtower',-25,-30,0,{y:th-.12}); towerGuard(-25,-30,th-.12); climb('planks',-25,-31.43,2,1.5,th+2.76,{t:W1}); legs(-25,-30,th-.12); put('sandbags_low',-25,-29.1,0,{y:th+2.86});
  // --- the scouts' palisade
  for(const [x,z,d] of [[-11.4,-30.6,-14],[-8.4,-31.2,-8],[-2.6,-31.6,0],[.4,-31.6,0],[6.4,-31.4,4],[9.4,-31,8],[15.4,-29.6,16],[18.3,-28.6,22]]) put('palisade',x,z,d); for(const x of [-5.5,3.4]) put('palisade_low',x,-33.8,0); put('palisade_low',12.4,-32.6,10);
  put('tent',-10,-37.6,0); put('tent',11.6,-38,90); put('campfire',1,-37.6,0); put('log_fallen',1.4,-40.4,0,{s:.8}); put('sandbags',-4.8,-38.4,40); put('sandbags',6.4,-37.4,-40); crates(-7.6,-35.4); crates(8.8,-34.8); crates(-1,-42); put('log_stack',17.4,-35.6,90); put('watchtower',21.6,-36,0); towerGuard(21.6,-36,W.GH(21.6*M,-36)); climb('planks',21.6,-37.43,2,1.5,W.GH(21.6*M,-36)+2.84,{t:W1}); legs(21.6,-36,W.GH(21.6*M,-36)); barrel(4.2,-41); put('rubble',-15.6,-35.8,0); put('lumber',28.4,-27.6,60); put('rock_c',26.8,-22.8,10);
  for(let k=0,n=0;k<260&&n<12;k++){const x=rr(-30,30),z=rr(-34,24),rot=r()<.5;if(Math.abs(x-cx(z))>4.2&&pd(x,z)>1.4&&free(x,z,1.35)){dst(r()<.7?'plywood':'fence',x,z,2.4,1.3,.12,rot);n++}}
  const nc=(x,z)=>Math.abs(x-cx(z))<4||pd(x,z)<1.3; fillCover([(x,z)=>put('rock_b',x,z,r()*360),(x,z)=>put('log_fallen',x,z,r()*180,{s:.8}),(x,z)=>put('ruin_low',x,z,pick([0,30,90,140])),(x,z)=>put('rock_c',x,z,r()*360),(x,z)=>crates(x,z)],4.6,4.2,nc);
  // --- planting
  const tr=[]; const tree=(x,z,s)=>{if(tr.some(t=>(t[0]-x)**2+(t[1]-z)**2<11)) return; tr.push([x,z]); put(pick(['oak_a','oak_c','pine_a','pine_b','pine_a','oak_a','pine_c']),x,z,r()*360,{s:s*rr(.88,1.18),sink:.1})};
  for(let k=0;k<420&&tr.length<44;k++){const x=rr(-33,33),z=rr(-41,25);if(Math.abs(x-cx(z))>5&&pd(x,z)>2&&free(x,z,1.5)&&!(Math.hypot(x-9,z-6)<7||Math.abs(x+4)<9&&Math.abs(z-4.5)<4||x>16&&x<33&&z>7&&z<22||Math.hypot(x+22,z-14)<6||Math.abs(x)<10&&z<-33)) tree(x,z,1)}
  for(let k=0;k<400;k++){const s=r()<.62, x=s?(r()<.5?-1:1)*rr(35.5,48):rr(-46,46), z=s?rr(-52,52):(r()<.5?-1:1)*rr(44,54); if(Math.abs(x)<8&&z>0&&z<43) continue; if(tr.length<150) tree(x,z,1.15)}
  for(let k=0,n=0;k<500&&n<58;k++){const x=rr(-34,34),z=rr(-42,26);if(Math.abs(x-cx(z))<3.8||pd(x,z)<1.1||!free(x,z,.5))continue;put(pick(['bush_a','bush_b','bush_c']),x,z,r()*360,{s:rr(.8,1.15)});n++}
  for(let k=0;k<26;k++){const cx0=rr(-31,31),cz=rr(-40,22);for(let j=0;j<3;j++){const x=cx0+rr(-1.8,1.8),z=cz+rr(-1.8,1.8);if(Math.abs(x-cx(z))>3.8&&pd(x,z)>1.2&&free(x,z,.3))put('tallgrass',x,z,r()*360,{s:rr(.85,1.1)})}}
  for(let k=0;k<130;k++){const z=rr(-46,44),x=cx(z)+(r()<.5?-1:1)*rr(2.7,4.2);if(free(x,z,.2))put('reeds',x,z,r()*360,{s:rr(.7,1.1),ns:1})}
  for(let k=0;k<110;k++){const x=rr(-36,36),z=rr(-44,40);if(pd(x,z)>1&&Math.abs(x-cx(z))>3.4&&free(x,z,.1))put('fern',x,z,r()*360,{s:rr(.7,1.3),soft:false,ns:1})}
  if(rich()) for(let k=0;k<2600;k++){const x=rr(-38,38),z=rr(-46,46);if(pd(x,z)<1.1||Math.abs(x-cx(z))<3.1||!free(x,z,.05))continue;put(r()<.7?'tuft_a':'tuft_b',x,z,r()*360,{s:rr(.6,1.25),ns:1})}
  weeds(1,(x,z)=>pd(x,z)<.7||Math.abs(x-cx(z))<2.6);
  for(let k=0;k<70;k++){const z=rr(-46,44),x=cx(z)+rr(-3,3);put('rock_a',x,z,r()*360,{s:rr(.14,.4),solid:false,ns:1})}
  finish();
}
/* weeds along everything that meets the ground, and thick ones beside the first step of every stair: they hide the seams */
function weeds(amount,skip){
  const taken=new Set(), key=(x,z)=>Math.round(x/.42)+','+Math.round(z/.42), list=W.boxes.slice(); let n=0;
  const tuft=(x,z,big)=>{ if(Math.abs(x)>38||Math.abs(z)>46||n>1500) return; const k=key(x,z); if(taken.has(k)) return; const g=W.GH(x,z); if(near(x,z).some(b=>x>b.x0&&x<b.x1&&z>b.z0&&z<b.z1&&b.y0<g+.5&&b.y1>g+.02)) return; taken.add(k); n++;
    const q=r(); put(big&&q<.45?'fern':q<.72?'tuft_a':'tuft_b',x*M,z,r()*360,{s:big?rr(.8,1.25):rr(.5,1),sink:.03,soft:false,ns:1}) };
  for(const [x,z,w,q] of feet) for(const e of [-1,1]) for(let i=0;i<7;i++) tuft((x+e*(w/2+rr(.08,.34)))*M,z-q*rr(-.25,1.7),true);
  for(const b of list){ const cx=(b.x0+b.x1)/2, cz=(b.z0+b.z1)/2, g=W.GH(cx,cz); if(b.y0>g+.25||b.y1<g+.2) continue;
    for(const [x0,z0,x1,z1,ox,oz] of [[b.x0,b.z0,b.x1,b.z0,0,-1],[b.x0,b.z1,b.x1,b.z1,0,1],[b.x0,b.z0,b.x0,b.z1,-1,0],[b.x1,b.z0,b.x1,b.z1,1,0]]){ const L=Math.hypot(x1-x0,z1-z0), m=Math.max(1,Math.round(L/.5)); for(let i=0;i<m;i++){ if(r()>.62*amount) continue; const t=(i+r())/m, d=rr(.03,.16), x=x0+(x1-x0)*t+ox*d, z=z0+(z1-z0)*t+oz*d; if(skip&&skip(x*M,z)) continue; tuft(x,z) } } }
}
function ground(w,d,hAt,paint,m,s){ // one vertex per metre
  const g=new THREE.PlaneGeometry(w,d,w,d); g.rotateX(-Math.PI/2); const p=g.attributes.position, uv=g.attributes.uv, sp=new Float32Array(p.count*3), col=new Float32Array(p.count*3);
  for(let i=0;i<p.count;i++){ const x=Math.round(p.getX(i)),z=Math.round(p.getZ(i)); p.setY(i,hAt(x,z)); uv.setXY(i,x/s,z/s); const c=paint(x,z); sp[i*3]=c[0];sp[i*3+1]=c[1];sp[i*3+2]=c[2];col[i*3]=c[3];col[i*3+1]=c[4];col[i*3+2]=c[5] }
  g.setAttribute('splat',new THREE.BufferAttribute(sp,3)); g.setAttribute('color',new THREE.BufferAttribute(col,3)); g.computeVertexNormals(); const me=wadd(new THREE.Mesh(g,m)); me.receiveShadow=true; return me;
}

// ================= ABANDONED CITY =================
/* Mill Street runs north from the bus fort. A jack-knifed city bus splits it. West: garage, then a two-storey
   apartment block you can fight from. East: diner, then a market arcade. Service alleys run down both outer edges,
   so every building has a back door. The cross street is an old checkpoint; the north end opens on a plaza. */
function city(){
  const N=131, st=(x,z)=>Math.abs(x)<6||z>-4&&z<6, wk=(x,z)=>Math.abs(x)<9||z>-7&&z<9;
  ground(130,130,()=>0,(x,z)=>{const X=x*M,s=st(X,z)&&z>-26||z>-46&&z<-43, l=X*X<81&&z>26, n=.92+.08*Math.sin(x*.7+z*.4); const weeds=Math.sin(x*1.7+z*.9)*Math.cos(z*1.3-x*.4)>.8?.9:0; if(s||l) return [1,weeds*.8,0,n*.8,n*.8,n*.82]; if(z<-26) return [0,weeds,1,n*.8,n*.78,n*.74]; if(wk(X,z)) return [0,weeds,1,n*.84,n*.84,n*.83]; return [.15,.6+weeds,.5,n*.9,n*.9,n*.86]},groundMat('asphalt','dirt','concrete'),4);
  for(const s of [-1,1]){ for(const [a,b] of [[-26,-4],[6,30]]) bx('concrete',s>0?6:-6.25,s>0?6.25:-6,0,.13,a,b,{c:false}); for(const [a,b] of [[6,38],[-38,-6]]) for(const z of [-4.2,6]) bx('concrete',a,b,0,.13,z,z+.22,{c:false}) }
  for(let z=-24;z<=28;z+=4) if(z<-5||z>7) flat('plain',-.1,.1,z-1,z+1,.012,'#d8b84a'); for(let x=-34;x<=34;x+=4) if(Math.abs(x)>7) flat('plain',x-1,x+1,.9,1.1,.012,'#d8b84a'); for(const z of [-3,5]) for(let x=-5;x<=5;x+=1.2) flat('plain',x-.3,x+.3,z-.9,z+.9,.012,'#e0ddd4');
  const BR='#e0c8b8', trim='#e4dcc8';
  // --- bus fort
  put('schoolbus',0,37.2,0,{sink:.08}); sign(0,4.35,37,1); put('jersey',-5.4,27.4,8); put('jersey',-2.6,26.9,2); put('sandbags',2.9,27,-3); put('jersey',5.8,27.6,-10); put('car_c',-9,32,14); put('dumpster',9.6,33,90); put('pallet',7,30.6,20); put('tires',-6.4,30.4,0); crates(6,33.8); put('lamp',-7.4,28,90); put('kiosk',8,28.4,0); put('truck',-13.4,40,90); put('car_b',13,41,75);
  // --- garage
  const roomy=(x0,x1,z0,z1,y1,m,t,E,W_,N_,S_,o)=>{wall('z',x1-.15,z0,z1,0,y1,.3,m,t,E,o);wall('z',x0+.15,z0,z1,0,y1,.3,m,t,W_,o);wall('x',z0+.15,x0+.3,x1-.3,0,y1,.3,m,t,N_,o);wall('x',z1-.15,x0+.3,x1-.3,0,y1,.3,m,t,S_,o)};
  const cap=(x0,x1,z0,z1,y0,y1,m,t,sides)=>facade(x0,x1,z0,z1,y0,y1,m,t,sides,trim);
  roomy(-27,-9,12,26,3.7,'brick','#ffffff',[[15.6,3.8,0,3.1],[21.6,3.8,0,3.1]],[[19,2.2,0,2.5]],[[-21,2.2,0,2.5],[-14,2.6,1.05,2.4,'bars']],[[-23,2.4,1.05,2.4,'bars'],[-14,2.2,0,2.5]],{trim:'#8a9aa0'}); cap(-27,-9,12,26,6.8,9.6,'brick','#ffffff','NSEW'); flat('concrete',-26.7,-9.3,12.3,25.7,.02,'#b8b4aa');
  put('carlift',-14.4,21.6,0); put('car_b',-14.4,21.6,0,{y:1.55,solid:false}); addBox(...(M>0?[-15.4,-13.4]:[13.4,15.4]),1.5,2.9,19.5,23.7); put('car_d',-19.8,15.4,90); put('toolbench',-26.1,15,90); put('tires',-11,19,0); put('tires',-24.4,21,0); put('tires',-23.2,20.6,30); barrel(-11.2,13.4); barrel(-12,13.2); crates(-22,18.6); put('toolbench',-17.6,18.9,0); crates(-11.4,24.6); sign2(-8.85,4.1,18.6,5.4,'#b8402e');
  /* a second storey on an open ground floor: walls with firing windows, a floor with a stairwell, rails around the hole */
  const upper=(x0,x1,z0,z1,H,m,t,E,W_,N_,S_,hole,o)=>{ const win=a=>a.map(([c,w,door])=>door?[c,w,H,H+2.5,'none']:[c,w,H+1.05,H+2.45]); roomy2(x0,x1,z0,z1,H,m,t,win(E),win(W_),win(N_),win(S_),o); const [a,b,c,d]=hole, sl=(p,q,u,v)=>{if(q-p>.05&&v-u>.05)bx('planks',p,q,H-.22,H,u,v,{t:'#b89878',g:false})};
    sl(x0+.3,x1-.3,z0+.3,c); sl(x0+.3,x1-.3,d,z1-.3); sl(x0+.3,a,c,d); sl(b,x1-.3,c,d) };
  const roomy2=(x0,x1,z0,z1,y,m,t,E,W_,N_,S_,o)=>{o=Object.assign({g:false,trim},o);wall('z',x1-.15,z0,z1,y,y+3.1,.3,m,t,E,o);wall('z',x0+.15,z0,z1,y,y+3.1,.3,m,t,W_,o);wall('x',z0+.15,x0+.3,x1-.3,y,y+3.1,.3,m,t,N_,o);wall('x',z1-.15,x0+.3,x1-.3,y,y+3.1,.3,m,t,S_,o)};
  const hrail=(x0,x1,z0,z1,y)=>{bx('planks',x0,x1,y,y+1.0,z0,z1,{t:W3,g:false});guard(x0,x1,z0,z1,y,y+2.3)};
  // garage, upstairs: a loft over the workshop. the stairs climb west along the south wall
  { const H=3.7; upper(-27,-9,12,26,H,'brick','#ffffff',[[15.6,1.8],[19,1.6],[22.6,1.8]],[[16,1.7],[21,1.7]],[[-23,1.7],[-18,1.7],[-13,1.7]],[[-24.6,1.5],[-15.6,1.7],[-11.6,1.6]],[-22.9,-18.9,23.75,25.7],{trim:'#8a9aa0'});
    stairs('planks',-17,24.72,3,1.9,H,{t:'#c8a884',open:true}); hrail(-22.9,-18.8,23.65,23.77,H); hrail(-18.92,-18.8,23.65,25.7,H);
    for(const [n,x,z,d] of [['sofa',-24.6,13.6,0],['cabinet',-20,17,90],['toolbench',-15.6,13.2,0],['cabinet',-13,20.4,0],['desk',-25.6,18.4,90],['shelf_books',-16.4,18.4,90],['sofa_b',-11,24.4,180]]) put(n,x,z,d,{y:H}); crate(-10.6,17.2,1,H); crate(-17.4,21.6,1,H); carton(-22.4,20.4,1,H); dst('drywall',-20,20.6,3,2.8,.16,false,H); dst('drywall',-14.4,16.6,3,2.8,.16,true,H) }
  // --- apartments: ground floor, stairs, second floor with firing windows
  const H1=3.2, ax0=-27,ax1=-9,az0=-22,az1=-7;
  const E2=[[-10,1.7],[-14.6,1.7],[-18.9,1.7]];
  const storey=(y,E,W_,N_,S_)=>{wall('z',ax1-.15,az0,az1,y,y+3.1,.3,'brick',BR,E,{trim,g:y<1});wall('z',ax0+.15,az0,az1,y,y+3.1,.3,'brick',BR,W_,{trim,g:y<1});wall('x',az0+.15,ax0+.3,ax1-.3,y,y+3.1,.3,'brick',BR,N_,{trim,g:y<1});wall('x',az1-.15,ax0+.3,ax1-.3,y,y+3.1,.3,'brick',BR,S_,{trim,g:y<1})};
  storey(0,[[-9.8,1.9,1.05,2.4],[-14.6,2.4,0,2.6],[-18.9,1.9,1.05,2.4]],[[-18.6,2.2,0,2.5]],[[-13,2.2,0,2.5],[-20,1.9,1.05,2.4]],[[-13,1.9,1.05,2.4],[-19,2.2,0,2.5]]);
  storey(H1,E2.map(([c,w])=>c===-14.6?[c,1.9,H1,H1+2.5,'none']:[c,w,H1+1.05,H1+2.45]),[[-13,1.6,H1+1.05,H1+2.45]],[[-16,2.0,H1,H1+2.5],[-22,1.6,H1+1.05,H1+2.45]],[[-12.4,1.7,H1+1.05,H1+2.45],[-17,1.7,H1+1.05,H1+2.45],[-22.4,1.6,H1+1.05,H1+2.45]]);
  const slab=(x0,x1,z0,z1,y)=>bx('planks',x0,x1,y-.22,y,z0,z1,{t:'#b89878',g:false}); slab(-24.6,ax1+.0-.3,az0+.3,az1-.3,H1); slab(ax0+.3,-24.6,az0+.3,-14.6,H1); slab(ax0+.3,-24.6,-8.6,az1-.3,H1); stairs('planks',-25.6,-9.58,0,1.9,H1-.0,{t:'#c8a884',open:true}); // up the west wall, heading north
  hrail(-24.62,-24.5,-14.6,-8.6,H1); hrail(ax0+.3,-24.5,-8.62,-8.5,H1); cap(ax0,ax1,az0,az1,6.3,12.6,'brick',BR,'NSEW'); flat('tile',ax0+.3,ax1-.3,az0+.3,az1-.3,.02,'#d8c8b0');
  put('counter',-13.4,-17.6,90); put('sofa',-16.8,-9.2,180); put('shelf_books',-20.6,-13.4,90); put('shelf_books',-20.6,-15.4,90); put('sofa_b',-17.4,-19.8,0); dst('drywall',-17,-12.6,3.4,2.9,.16,false); dst('drywall',-23,-17.2,2.8,2.9,.16,false); crates(-23.6,-20.2); put('plant',-10.4,-12.4,0); put('mailbox',-10,-16.8,90); carton(-11.6,-9);
  for(const [n,x,z,d] of [['sofa',-11.2,-12.4,90],['desk',-13.6,-20.6,0],['cabinet',-18.6,-16.4,90],['shelf_books',-22,-20.9,0],['cabinet',-15,-11.4,0],['sofa_b',-20.4,-9,180]]) put(n,x,z,d,{y:H1}); crate(-11,-17,1,H1); crate(-12.2,-8.6,1,H1); carton(-17.4,-8.8,1,H1); dst('drywall',-16.8,-14.2,3.2,2.8,.16,false,H1); put('fireescape',-27.6,-14.5,90,{solid:false}); put('container_b',-16.5,-24.6,0); put('pallet',-20.6,-24.6,0);
  // --- diner
  roomy(9,25,12,25,3.6,'tile','#c8e0dc',[[21,2.0,0,2.5]],[[14.4,3.0,.75,2.6,'glass'],[18.4,2.2,0,2.6],[22.4,3.0,.75,2.6,'glass']],[[13,3,.95,2.5,'glass'],[19.6,2.2,0,2.5]],[[12.4,2.2,0,2.5],[18.4,3,.95,2.5,'bars']],{trim:'#c85a48'}); cap(9,25,12,25,3.6,4.6,'plaster','#e8c8b8',''); bx('corrug',8.6,25.4,3.6,4.3,11.6,12,{t:'#c85a48',c:false,g:false}); bx('corrug',8.6,9,3.6,4.3,11.6,25.4,{t:'#c85a48',c:false,g:false}); facade(12,25,14,25,4.6,10.4,'plaster','#d8cab4','NSEW',trim); flat('tile',9.3,24.7,12.3,24.7,.02,'#e8d0c4');
  for(const z of [15,17.4,19.8]) put('counter',18.6,z,90); put('counter',17.0,21.3,0); for(let z=14.4;z<21;z+=1.1) put('stool',17.4,z,0,{solid:false}); put('booth',10.7,14.4,0); put('booth',10.7,22.4,0); put('booth',13.6,13.6,90); put('booth',14,23.2,90); put('fridge',24.2,14,-90); put('fridge',24.2,15.2,-90); put('shelf_shop',22,17.4,90); put('vending',16.6,24.2,180); crates(22,23.4); carton(23.8,18.4); barrel(20.6,13); sign2(8.5,4.9,18.4,4.2,'#c8452f');
  // --- market arcade: open bays, aisles inside
  const BX='#d8c8ac'; roomy(9,29,-22,-7,3.8,'plaster',BX,[[-14.4,2.4,0,2.6]],[[-9.6,3.2,0,3.1],[-14.5,3.2,0,3.1],[-19.4,3.2,0,3.1]],[[14,2.8,0,2.9],[24,2.8,0,2.9]],[[13,3.2,0,3.0],[19.4,2.6,1.0,2.6],[25.4,3.0,0,3.0]],{trim:'#9a7a5a'}); cap(9,29,-22,-7,6.9,10.6,'plaster',BX,'NSEW'); flat('tile',9.3,28.7,-21.7,-7.3,.02,'#c8bca4');
  for(const x of [13.4,16.8,20.2]) for(const z of [-11.4,-17.2]) put('shelf_shop',x,z+(x===16.8?1.2:0),90); for(const z of [-10.6,-13.2]) put('counter',25.2,z,90); put('shelf_archive',27.9,-18.8,90); put('fridge',28.2,-9,-90); put('fridge',28.2,-10.2,-90); for(const [x,z] of [[11.4,-14.3],[22.8,-20.2]]) dst('stall',x,z,2.2,1,.9); crates(23.4,-16.4); crates(11.2,-20.4); put('pallet',26.4,-20.4,0); put('pallet',26,-16.4,20); barrel(22.8,-8.4); carton(18.4,-14.2); for(const [z,k] of [[-9.6,0],[-19.4,2]]) put('awning',8.3,z,90,{y:3.35,solid:false,s:1.35,t:k%2?'#c8d8b0':'#ffffff'});
  // market, upstairs, and the bridge over Mill Street that joins it to the apartments
  { const H=3.8; upper(9,29,-22,-7,H,'plaster',BX,[[-10.6,1.7],[-14.4,1.7],[-18.6,1.7]],[[-9.8,1.7],[-14.6,1.9,true],[-19.2,1.7]],[[12.4,1.7],[25,1.7]],[[12.4,1.7],[18.4,1.7],[25,1.7]],[17.8,21.72,-21.7,-19.75],{trim:'#9a7a5a'});
    stairs('planks',15.84,-20.72,1,1.9,H,{t:'#c8a884',open:true}); hrail(17.7,21.72,-19.77,-19.65,H); hrail(17.7,17.82,-21.7,-19.65,H);
    for(const [n,x,z,d] of [['shelf_shop',13.4,-11.6,90],['counter',17.6,-16.6,0],['sofa',24.4,-8.6,180],['cabinet',21.4,-12.6,90],['shelf_books',26.4,-16.2,0],['desk',12.2,-18.4,90],['sofa_b',27.6,-11.6,-90]]) put(n,x,z,d,{y:H}); crate(16.4,-9,1,H); crate(23.6,-18,1,H); carton(19,-10.4,1,H); dst('drywall',18,-13.4,3.2,2.8,.16,false,H); dst('drywall',23.6,-14.2,3,2.8,.16,true,H);
    const b0=-15.8,b1=-13.4,seg=[[-9.3,-2.6,3.2],[-2.6,2.6,3.5],[2.6,9.3,3.8]]; for(const [a,b,y] of seg){ bx('planks',a,b,y-.16,y,b0,b1,{t:'#c8b49a',g:false,v:1}); for(const z of [b0+.1,b1-.1]) bx('steel',a,b,y-.42,y-.16,z-.07,z+.07,{t:'#6a7078',c:false,g:false}) }
    const side=(a,b,y,z)=>{hrail(a,b,z-.05,z+.05,y)}; side(-9,-2.6,3.2,b1); side(-2.6,2.6,3.5,b1); side(2.6,9,3.8,b1); side(-9,-2.6,3.2,b0); side(-2.6,-.8,3.5,b0); side(.8,2.6,3.5,b0); side(2.6,9,3.8,b0); // the gap in the middle is for jumping down
    for(const x of [-6.6,6.6]) for(const z of [b0+.1,b1-.1]) bx('steel',x-.11,x+.11,0,x<0?3.05:3.65,z-.11,z+.11,{t:'#6a7078'}); crate(-5.4,-15.25,.85,3.2); crate(5.6,-13.95,.85,3.8) }
  // --- Mill Street
  put('citybus',.8,13.6,62,{sink:.06}); put('car_a',-3.6,20.6,-16); put('jersey',3.6,22.4,80); put('sandbags',-3.4,9.4,14); put('car_d',-3.4,-9.6,12); put('car_a',3.2,-14.4,168); put('sandbags',.4,-10.8,0); put('jersey',-2.6,-16.6,-12); put('jersey',.2,-17.2,0); put('scaffold',7.4,-12,90); put('planter',-7.4,-10.4,90); put('planter',7.4,10,90); put('planter',-7.5,9.8,90); put('mailbox',7.3,22.8,90); put('hydrant',-7.1,24,0); put('bench',-7.6,18.6,90); put('rubble',4,-21,0); put('car_c',-3,-22.4,96);
  for(const [x,z,d] of [[-6.6,7,90],[6.6,-5,-90],[-6.6,-20,90],[6.6,20.6,-90]]) put('lamp',x,z,d); put('trafficlight',-6.8,-4.8,-90); put('trafficlight',6.8,6.8,90);
  // --- checkpoint on the cross street
  for(const [n,x,z,d] of [['jersey',-9.6,1.2,90],['jersey',-9.6,3.9,90],['sandbags',-12.4,-1.4,0],['boxtruck',-19.6,1.2,84],['jersey',-26,3.6,60],['car_b',-31,.4,100],['jersey',9.6,-1.2,90],['sandbags',12.6,3.6,6],['truck',18.8,.6,-82],['jersey',24.4,-1.6,30],['car_d',30.6,2.4,78],['busshelter',14.4,7.4,180],['busshelter',-14.6,-5.6,0],['sandbags_low',0,-.6,90],['jersey',2.6,3.6,40],['tires',-4.2,.6,0],['planter_sq',22.6,7.4,0],['planter_sq',-23.4,7.6,0]]) put(n,x,z,d); crates(-15.2,3.8); crates(14.8,-2.6); barrel(27.4,3.6); barrel(-28.6,-2.4); crates(4.4,.4); put('container_a',37.2,1,90); put('container_c',-37.2,1,90);
  // --- service alleys
  for(const [n,x,z,d] of [['dumpster',-29.2,22,90],['dumpster',-34.8,16,-90],['pallet',-30,12.8,0],['container_a',-33.6,-12.6,90],['dumpster',-29.4,-20,90],['truck',-32.6,-22.6,8],['tires',-30.2,-9.4,0],['pallet',-31.4,8.4,30],['car_a',-33,27,20],['container_c',33.4,18,90],['dumpster',27.2,14,90],['pallet',28.4,23.4,0],['container_b',30.4,10.4,0],['dumpster',31,-20.6,-90],['boxtruck',34.4,-11,4],['tires',30.8,-15.6,0],['pallet',31.2,-8.4,0],['car_c',32.8,28.4,-15],['jersey',28.6,19,90]]) put(n,x,z,d); crates(-31.6,18.8); crates(-30.4,-16.4); crates(29.2,-18); crates(28,26.6); barrel(-35.4,21); barrel(35.6,-17.6);
  // --- plaza
  put('fountain',0,-34,0); for(let k=0;k<8;k++){if(k===2||k===6)continue;const a=k*45*D2R;put(k%2?'planter':'planter_sq',Math.sin(a)*7.2,-34+Math.cos(a)*6.4,k%2?k*45:0)} put('statue',-17,-35,0); for(const [x,z,d] of [[-13.6,-35,90],[-20.4,-35,-90],[-17,-31.4,180]]) put('bench',x,z,d); put('planter',-17,-39,0); put('kiosk',10.4,-27.4,0); dst('stall',-10.6,-28.6,2.2,1,.9); dst('stall',11.6,-41,2.2,1,.9); dst('stall',-9,-41.6,2.2,1,.9);
  put('container_b',22,-32,0); put('container_c',22.6,-34.6,0); put('container_a',21,-33.2,8,{y:2.58}); put('pallet',17.9,-32,0); climb('planks',24.1,-30.79,0,1.6,2.57,{t:W1}); put('sandbags_low',24.4,-34.8,0,{y:2.57}); guard(18.95,23.2,-30.85,-30.75,2.57,4.8); put('rubble',29.6,-37,0,{s:1.3}); put('rubble',27.4,-40.4,60,{s:1.2}); put('rubble',32.6,-32,90); put('sandbags',14.6,-37.4,50); put('sandbags',-25.4,-31,-30); put('car_b',-29,-37,60); put('jersey',-24.6,-39.4,20); put('jersey',18.4,-42,0); crates(-29.6,-30); crates(6.8,-43.4); crates(-4.4,-44); put('citybus',-30.6,-43.2,6); put('sandbags',3.6,-27,0); put('sandbags',-5,-27.4,8);
  // --- skyline closing the map
  const T=[['brick','#d8b8a4'],['plaster','#c8c0ae'],['brick','#ffffff'],['plaster','#a8b4b8'],['concrete','#c8c4b8'],['plaster','#d0b89a']]; let i=r()*6|0;
  for(const s of [-1,1]) for(const [a,b] of [[-52,-37],[-36,-22],[-21,-5.5],[7.5,20],[21,33],[34,52]]){const t=T[i++%6],h=9+r()*9;facade(s>0?39:-51,s>0?51:-39,a,b,0,h,t[0],t[1],s>0?'WN':'EN',trim);if(r()<.5)put(pick(['ac','watertank']),s*42,(a+b)/2,0,{y:h,solid:false})} for(const [a,b] of [[-38,-24],[-23,-9],[-8,8],[9,22],[23,38]]){const t=T[i++%6],h=10+r()*9;facade(a,b,-58,-47.4,0,h,t[0],t[1],'S',trim);if(r()<.5)put('watertank',(a+b)/2,-51,0,{y:h,solid:false})} for(const [a,b] of [[-38,-20],[-19,-4],[-3,14],[15,38]]){const t=T[i++%6];facade(a,b,47.4,56,0,9+r()*8,t[0],t[1],'N',trim)}
  for(const s of [-1,1]) facade(s>0?39:-51,s>0?51:-39,-5.4,7.4,0,2.6,'corrug','#8a9a9a','');
  for(const [x,z] of [[-8,-30],[9,-31.6],[-21,-28],[-12,-43],[14.6,-31],[34.6,-26],[-35.4,-27]]) if(free(x,z,.8)) put(pick(['oak_c','dead_tree','oak_a']),x,z,r()*360,{s:.9});
  for(let k=0,n=0;k<260&&n<12;k++){const x=rr(-35,35),z=rr(-42,24),ins=Math.abs(x)>8&&Math.abs(x)<30&&(z>11&&z<27||z<-6&&z>-23); if(!ins&&free(x,z,1.4)){dst(r()<.75?'plywood':'drywall',x,z,2.4,1.35,.12,r()<.5);n++}}
  fillCover([(x,z)=>crates(x,z),(x,z)=>put('jersey',x,z,pick([0,90,35])),(x,z)=>put('tires',x,z,0),(x,z)=>put('rubble',x,z,r()*180,{s:.8}),(x,z)=>put('pallet',x,z,r()*90)],5,4.4,(x,z)=>x<-9&&x>-27&&(z>12&&z<26||z<-7&&z>-22)||x>9&&x<29&&(z>12&&z<25||z<-7&&z>-22));
  weeds(.3,(x,z)=>Math.abs(x)<5.6&&z>-25&&z<30||(x<-9.4&&x>-26.6&&(z>12.4&&z<25.6||z<-7.4&&z>-21.6))||(x>9.4&&x<28.6&&(z>12.4&&z<24.6||z<-7.4&&z>-21.6)));
  for(let k=0;k<80;k++){const x=rr(-37,37),z=rr(-44,30);if(free(x,z,.3)&&!(Math.abs(x)<5&&z>24)&&!(Math.abs(x)>8.5&&Math.abs(x)<29.5&&(z>11&&z<27||z<-6&&z>-23)))put(pick(['tuft_a','tuft_b','fern','bush_b']),x,z,r()*360,{s:rr(.5,1),soft:false,ns:1})} for(const [x,z] of [[-7.6,14],[-28.4,16],[30,-24.4],[-35,-31],[12,-24.6],[-24,-25.6]]) if(free(x,z,.4)) put('bush_a',x,z,0,{s:.9});
  finish();
}
function sign2(x,y,z,L,t){ bx('paint',x-.07,x+.07,y,y+.9,z-L/2,z+L/2,{t,c:false,g:false}); for(let i=0;i<L*2.2;i++){const c=z-L/2+.35+i*.44;if(c>z+L/2-.3)break;bx('glow',x-.1,x+.1,y+.12,y+.2,c-.05,c+.05,{t:'#ffd890',c:false,g:false})} }

// ================= OFFICE TOWER =================
/* Lobby fort at the south. A two-storey atrium in the middle with a U-shaped mezzanine and two staircases.
   West wing: cubicle maze. East wing: studio with meeting rooms. North: server aisles, glass boardroom, archive stacks,
   then the corner offices. Drywall, partitions and glass all break, so cover changes as the fight goes on. */
function office(){
  const C=W.CEIL, wood='#e0d2c0';
  ground(100,110,()=>0,(x,z)=>{const X=x*M;const n=1;if(z>21)return [1,0,0,.7,.68,.64];if(Math.abs(X)<15&&z>-13)return [0,0,1,.74,.68,.6];if(z<-13&&X<-13&&z>-35)return [.0,1,0,.62,.66,.72];if(z<-13&&Math.abs(X)<13)return [0,1,0,.62,.5,.46];const c=X<0?[.56,.64,.72]:[.72,.62,.54];return [0,1,0,...c]},groundMat('tile','carpet','planks',0),2);
  const ce=wadd(new THREE.Mesh(new THREE.PlaneGeometry(100,110),W.OM.ceil)); ce.rotation.x=Math.PI/2; ce.position.y=C; addBox(-60,60,C,C+4,-60,60);
  for(let x=-39;x<=39;x+=3) bx('steel',x-.02,x+.02,C-.03,C-.004,-48,48,{t:'#d8d8d4',c:false,n:1,g:false}); for(let z=-48;z<=48;z+=3) bx('steel',-40,40,C-.03,C-.004,z-.02,z+.02,{t:'#d8d8d4',c:false,n:1,g:false});
  // shell with a real window band
  const win=[]; for(let x=-37;x<=37;x+=3.7) win.push([x,3.1,.95,4.6,'none']); const winZ=[]; for(let z=-44.4;z<=44.4;z+=3.7) winZ.push([z,3.1,.95,4.6,'none']);
  for(const s of [-1,1]){ wall('x',s*48,-40,40,0,C,.4,'plaster','#e8e4da',win,{n:1}); wall('z',s*40,-48,48,0,C,.4,'plaster','#e8e4da',winZ,{n:1}); addBox(-41,41,-1,C,s>0?48:-49,s>0?49:-48); addBox(s>0?40:-41,s>0?41:-40,-1,C,-49,49);
    const g1=wadd(new THREE.Mesh(new THREE.PlaneGeometry(81,4),W.OM.winBand)); g1.position.set(0,2.8,s*48.3); g1.rotation.y=s>0?Math.PI:0; const g2=wadd(new THREE.Mesh(new THREE.PlaneGeometry(97,4),W.OM.winBand)); g2.position.set(s*40.3,2.8,0); g2.rotation.y=s>0?-Math.PI/2:Math.PI/2;
    for(const [c] of win) bx('steel',c-.03,c+.03,.95,4.6,s*48-.05,s*48+.05,{t:'#5a6068',c:false,n:1,g:false}); for(const [c] of winZ) bx('steel',s*40-.05,s*40+.05,.95,4.6,c-.03,c+.03,{t:'#5a6068',c:false,n:1,g:false}) }
  const lp=[]; for(let x=-36;x<=36;x+=6)for(let z=-45;z<=45;z+=6)lp.push([x,z]); const li=new THREE.InstancedMesh(new THREE.BoxGeometry(1.5,.05,.4),W.officeLight,lp.length), dm=new THREE.Object3D(); lp.forEach(([x,z],i)=>{dm.position.set(x,C-.04,z);dm.updateMatrix();li.setMatrixAt(i,dm.matrix)}); wadd(li);
  const col=(x,z)=>bx('plaster',x-.35,x+.35,0,C,z-.35,z+.35,{t:'#f4f0e6',n:1});
  // --- lobby and box fort
  for(const [x,z,s] of [[-2.3,37,1.5],[2.3,37,1.5],[-2.2,38.6,1.3],[2.2,38.6,1.3]]){put('d_cardboard',x,z,0,{s,y:0});addBox(x*M-s/2,x*M+s/2,-1,s,z-s/2,z+s/2);put('d_cardboard',x,z,8,{s:s*.75,y:s});addBox(x*M-s*.38,x*M+s*.38,s,s*1.75,z-s*.38,z+s*.38)} put('d_cardboard',0,39,0,{s:1.4,y:0}); addBox(-.7,.7,-1,1.4,38.3,39.7); bx('fabric',-3.3,3.3,2.66,2.74,35.9,39.6,{t:'#8a5a9a',c:false,rz:2,g:false}); addBox(-3.2,3.2,2.6,2.8,36,39.6); sign(0,3.35,36,.78);
  put('reception',-4.6,27.4,0); put('reception',4.6,27.4,0); for(const x of [-12.6,12.6]){put('planter_office',x,24.6,0);put('planter_office',x-2.6*Math.sign(x),24.6,0)} for(const x of [-10,10]) for(const z of [30,41]) col(x,z);
  for(const s of [-1,1]){ put('sofa',s*15,34,s>0?-90:90); put('sofa_b',s*19,34,s>0?90:-90); put('coffeetable',s*17,34,90); put('armchair',s*17,31.6,180); put('planter_office',s*17,37,0); put('plant',s*7,23.4,0); put('vending',s*22,46.6,180); put('vending',s*23.3,46.6,180) }
  for(const z of [36,38.5,41]) put('counter',-29,z,90); for(let z=35.4;z<42;z+=1.1) put('stool',-27.8,z,0,{solid:false}); put('fridge',-36.6,37,90); put('fridge',-36.6,38.2,90); put('shelf_shop',-36.8,41,90); for(const [x,z] of [[-24,29],[-30,28.6],[-35,31.6],[-24.4,42]]) {put('coffeetable',x,z,0,{sy:1.75,s:1.05});for(const d of [-1,1])put('chair',x+d*1.0,z,d*90,{solid:false})} for(const x of [-32,-28,-24]) put('pendant',x,38.4,0,{y:C-1.5,solid:false});
  put('pingpong',27,30,90); put('lockers',37,28,-90); put('lockers',37,30.1,-90); put('lockers',37,34,-90); put('pod',23.4,41.8,0); put('pod',26.4,41.8,0); put('pod',29.4,41.8,0); put('sofa',33.4,38.6,0); put('coffeetable',33.4,36.8,0); put('planter_office',30.6,34.6,90); crates(33,45); crates(-19,45.4); dst('cooler',-21,26,.5,1.4,.5); dst('cooler',21,26,.5,1.4,.5); dst('board',11.4,34.6,1.8,1.7,.08); 
  W.drywallRun('x',21,-40,40,[-27,-6,6,27]);
  // --- atrium
  const srail=(x0,x1,z0,z1,y)=>{bx('steel',x0,x1,y,y+1.05,z0,z1,{t:'#8a9098',g:false});guard(x0,x1,z0,z1,y,y+2.3)};
  const Y=3.12, dk=(x0,x1,z0,z1)=>{bx('concrete',x0,x1,Y-.27,Y-.03,z0,z1,{t:'#ece8de',g:false});flat('planks',x0,x1,z0,z1,Y,wood,false)}; dk(-14.6,-10.6,-12.4,20.4); dk(10.6,14.6,-12.4,20.4); dk(-10.6,10.6,-12.4,-8.6);
  for(const s of [-1,1]) for(const z of [-8.9,-1,7,15]){ bx('plaster',s*10.95-.2,s*10.95+.2,0,Y-.27,z-.2,z+.2,{t:'#f4f0e6'}) } for(const x of [-4,4]) bx('plaster',x-.2,x+.2,0,Y-.27,-9.1,-8.7,{t:'#f4f0e6'});
  dk(-10.6,-9,10.9,12.2); stairs('planks',-9.8,17.22,0,1.6,Y,{t:wood,open:true}); dk(9,10.6,-3.0,-1.7); stairs('planks',9.8,-8.02+0,2,1.6,Y,{t:wood,open:true}); // climb north on the west side, south on the east side
  const gl=(x,z,L,rot)=>dst('glass',x,z,L,1.02,.05,rot,Y); for(const s of [-1,1]) for(let z=-7.4;z<20;z+=2.4){ const c=z; if(s<0&&c>10&&c<13.6||s>0&&c>-4.8&&c<-1) continue; if(Math.abs(c+.2)<.1) continue; gl(s*10.66,c,2.36,true) } for(let x=-9.4;x<10;x+=2.35) gl(x,-8.66,2.3,false); for(const s of [-1,1]) srail(s*12.6-2,s*12.6+2,20.36,20.44,Y);
  for(const s of [-1,1]){ srail(s*14.56-.04,s*14.56+.04,-12.4,20.4,Y) } srail(-14.6,14.6,-12.44,-12.36,Y);
  dk(-10.6,10.6,-1.35,.95); for(let x=-9.4;x<10;x+=2.35) for(const z of [-1.3,.9]) gl(x,z,2.3,false); for(const x of [-4,4]) for(const z of [-1.1,.7]) bx('plaster',x-.16,x+.16,0,Y-.27,z-.16,z+.16,{t:'#f4f0e6'}); crate(-2.2,-.7,.85,Y); crate(2.4,.3,.85,Y);
  for(const [x,z,d] of [[-11.6,4,90],[-11.6,17.4,90],[-11.6,-5,90],[11.6,3,90],[11.6,11,90],[11.6,17.6,90],[-5,-9.6,0],[5,-9.6,0]]) put('planter_office',x,z,d,{y:Y}); put('sofa',-13.6,8,90,{y:Y}); put('sofa_b',13.6,-6,-90,{y:Y}); put('cabinet',0,-11.8,0,{y:Y}); put('desk',-13,-9.4,0,{y:Y}); put('desk',13,14.4,180,{y:Y}); crate(13.4,7,1,Y); carton(-13.4,14.8,1,Y); crate(-13.5,0,1,Y);
  put('planter_sq',0,4,0,{s:1.9,sy:1.15}); put('oak_c',0,4,0,{s:.78,y:.55}); for(const [x,z,d] of [[-4.6,8.6,0],[4.6,8.6,0],[-4.6,-.6,0],[4.6,-.6,0]]) put('planter_office',x,z,d); put('sofa',-3.6,12.6,0); put('sofa',3.6,12.6,0); put('coffeetable',0,12.4,0); put('reception',0,17.2,180); put('sofa_b',-6.6,3.6,90); put('sofa_b',6.6,4.4,-90); put('armchair',-2.6,-4,200); put('armchair',2.6,-4,160); put('coffeetable',0,-4.6,0); dst('board',-6,-5.6,1.8,1.7,.08); dst('board',6.6,-1.8,1.8,1.7,.08,true); dst('board',7,16,1.8,1.7,.08); put('copier',-12.8,-3,90); put('cabinet',12.8,-10.6,0); put('cabinet',12.9,9.6,90); put('copier',12.8,18,-90); crates(-12.8,6.4); crates(12.6,2); for(const [x,z] of [[-5,4],[5,4],[0,10],[0,-2]]) put('pendant',x,z,0,{y:C-1.3,solid:false,s:1.3});
  // wing walls: cabinets and drywall with three ways through each side
  for(const s of [-1,1]){ W.drywallRun('z',s*15.4*M,-13,21,[-8,4,16].map(v=>v),3.0); for(const z of [-2,10]) bx('plaster',s*15.4-.3,s*15.4+.3,0,C,z-.3,z+.3,{t:'#f4f0e6',n:1}) }
  // --- cubicles, west
  const S=3.4, x0=-38, z0=-11; for(let j=0;j<6;j++){ const pb=(j>>1)*(2*S+2.4), ev=j%2===0, zc=z0+pb+(ev?S/2:S*1.5); for(let i=0;i<6;i++){ if(i===3) continue; const xc=x0+i*S+S/2; if(ev) dst('partition',xc,z0+pb+S,S,1.35,.08,false,0); dst('partition',x0+i*S,zc,S-.25,1.35,.08,true,0); if(i===5||i===2) dst('partition',x0+(i+1)*S,zc,S-.25,1.35,.08,true,0); put('desk',xc,ev?zc+S/2-.55:zc-S/2+.55,ev?0:180); put('chair',xc+rr(-.3,.3),ev?zc+.35:zc-.35,ev?180:0,{solid:false}) } if(ev) put(j%4?'cabinet':'copier',x0+3.5*S,z0+pb+S,90) } for(const [x,z] of [[-26.1,-3.0],[-17,18.6],[-38,19]]) put('plant',x,z,0); dst('cooler',-26.2,6.4,.5,1.4,.5);
  // --- studio, east
  const room=(a,b,c,d,door)=>{ const n=Math.round((b-a)/2.4),g=(b-a)/n,m=Math.round((d-c)/2.4),h=(d-c)/m; for(let k=0;k<n;k++){const x=a+g*(k+.5);if(!(door==='S'&&k===(n>>1)))dst('glass',x,d,g-.05,2.6,.05,false,0);if(!(door==='N'&&k===(n>>1)))dst('glass',x,c,g-.05,2.6,.05,false,0)} for(let k=0;k<m;k++){const z=c+h*(k+.5);if(!(door==='W'&&k===(m>>1)))dst('glass',a,z,h-.05,2.6,.05,true,0);dst('glass',b,z,h-.05,2.6,.05,true,0)} };
  room(28.5,38.1,-10,-2.8,'W'); put('conftable',33.3,-6.4,0); for(const k of [-1.4,0,1.4]) for(const s of [-1,1]) put('chair',33.3+k,-6.4+s*1.1,s>0?0:180,{solid:false}); room(28.5,38.1,8,15.2,'W'); put('sofa',33,9.2,180); put('sofa_b',33,14,0); put('coffeetable',33,11.6,0);
  for(const [n,x,z,d] of [['shelf_books',19,-8,90],['shelf_books',19,-6,90],['desk',22.6,-9,0],['desk',24.6,-9,0],['cabinet',23.6,-4.6,0],['conftable',22.4,0,90],['sofa',18.2,8.6,90],['coffeetable',20,8.6,90],['sofa_b',21.8,8.6,-90],['shelf_books',24.4,5.4,0],['shelf_books',22.5,5.4,0],['pod',36.6,2.4,-90],['pod',36.6,5,-90],['lockers',30.4,1.6,0],['lockers',30.4,2.2,180],['desk',20.4,14.4,90],['desk',21.8,14.4,-90],['desk',20.4,16.6,90],['desk',21.8,16.6,-90],['planter_office',25,12,90],['planter_office',25,17,90],['cabinet',30,18.4,0],['copier',34,19.8,180],['plant',38.6,19.6,0],['plant',17,-11.6,0]]) put(n,x,z,d); dst('board',26.4,-7.6,1.8,1.7,.08,true); dst('board',20,3.6,1.8,1.7,.08); dst('board',24.4,-1.4,1.8,1.7,.08,true); dst('board',23.4,19,1.8,1.7,.08); crates(33.6,18); dst('cooler',17,1.6,.5,1.4,.5);
  // decks on top of both meeting rooms, joined by a catwalk, with a stair at each end
  { const y=2.98, d=(x0,x1,z0,z1)=>{bx('concrete',x0,x1,y-.25,y-.03,z0,z1,{t:'#ece8de',g:false});flat('planks',x0,x1,z0,z1,y,wood,false)}; d(26.8,38.3,7.9,15.4); d(28.4,38.3,-10.2,-2.7); d(26.8,28.4,-4.6,-2.7); d(33,34.7,-2.7,7.9);
    for(const [x,z] of [[28.2,8.2],[38.1,8.1],[28.2,15.3],[38.1,15.3],[28.2,-10.1],[38.1,-10.1],[28.2,-2.9],[38.1,-2.9],[33.15,2.6],[34.55,2.6]]) bx('steel',x-.07,x+.07,0,y-.25,z-.07,z+.07,{t:'#8a9098'});
    stairs('planks',27.6,3.26,2,1.6,y,{t:wood,open:true}); stairs('planks',27.6,1.94,0,1.6,y,{t:wood,open:true});
    srail(28.4,33,7.86,7.94,y); srail(34.7,38.3,7.86,7.94,y); srail(26.76,26.84,7.9,15.4,y); srail(38.26,38.34,7.9,15.4,y); srail(26.8,38.3,15.36,15.44,y); srail(28.4,33,-2.74,-2.66,y); srail(34.7,38.3,-2.74,-2.66,y); srail(38.26,38.34,-10.2,-2.7,y); srail(28.4,38.3,-10.24,-10.16,y); srail(28.36,28.44,-10.2,-4.6,y); srail(26.76,26.84,-4.6,-2.7,y); srail(26.8,28.4,-4.64,-4.56,y); srail(32.96,33.04,-2.7,7.9,y); srail(34.66,34.74,-2.7,7.9,y);
    put('planter_office',31.4,10.2,0,{y}); put('cabinet',35.4,12.8,90,{y}); put('sofa',30,14.4,180,{y}); crate(36.9,9,1,y); put('planter_office',34,-6.6,90,{y}); crate(30,-8.6,1,y); crate(37,-4.2,1,y); carton(31.2,-4,1,y) }
  W.drywallRun('x',-13,-40,40,[-27,-7,7,27]);
  // --- server room, north-west
  for(const x of [-35.6,-31.4,-27.2,-23,-18.8]) for(const z of [-17.4,-19.9,-25.2,-27.7,-30.2]) if(!(x===-27.2&&z===-19.9||x===-18.8&&z===-25.2)) put('serverrack',x,z,90); W.drywallRun('z',-13.4*M,-34,-13,[-18.5,-29],C); crates(-27.2,-20.2); crates(-15.8,-22.6); barrel(-37.6,-33); put('toolbench',-15,-32.4,90); for(const x of [-33.5,-29.3,-25.1,-20.9]) bx('steel',x-.35,x+.35,C-.9,C-.78,-33,-15,{t:'#8a9098',c:false,n:1,g:false});
  // --- boardroom
  room(-9.6,9.6,-30,-17.4,'S'); put('conftable',-2.3,-23.6,0); put('conftable',2.3,-23.6,0); for(let k=-4;k<=4;k++) for(const s of [-1,1]) if(k%2===0) put('chair',k,-23.6+s*1.15,s>0?0:180,{solid:false}); put('cabinet',-6.6,-29.4,180); put('cabinet',6.6,-29.4,180); put('planter_office',-8.8,-20,90); put('planter_office',8.8,-27,90); dst('board',0,-28.8,2.6,1.8,.08); for(const x of [-3,0,3]) put('pendant',x,-23.6,0,{y:C-1.8,solid:false}); put('planter_office',-5.6,-15.2,0); put('planter_office',5.6,-15.2,0); put('sofa',0,-15,0);
  // --- archive stacks, north-east
  [-17,-20.6,-24.2,-27.8,-31.4].forEach((z,i)=>{for(const x of i%2?[17.4,21.2,29.4,33.2]:[19.4,25.4,29.2,35.4]) put('shelf_archive',x,z,0)}); W.drywallRun('z',13.4*M,-34,-13,[-18.5,-29],C); crates(23.6,-22.4); crates(33.6,-26); crates(16.4,-30); carton(27.4,-18.8); carton(37.6,-22.6); put('pallet',25.2,-29.6,0); put('copier',37.6,-15,-90);
  // --- lifts and corner offices
  bx('steel',-5,5,0,C,-41,-36,{t:'#c8ccd0',n:1}); for(const x of [-3,0,3]){bx('paint',x-.95,x+.95,0,2.5,-36.04,-35.94,{t:'#8f98a2',c:false,g:false});bx('steel',x-.02,x+.02,0,2.5,-35.95,-35.92,{t:'#3a4048',c:false,g:false});bx('glow',x-.15,x+.15,2.75,2.87,-36.03,-35.95,{t:'#ffb347',c:false,g:false});flat('steel',x-.9,x+.9,-35.9,-35,.02,'#9aa0a6')}
  const WX=[-39,-30.4,-22,-13.6,13.6,22,30.4,39]; for(const x of WX.slice(1,-1)) W.drywallRun('z',x*M,-47.6,-40.6,[],C); for(let k=0;k<7;k++){ if(k===3) continue; const a=WX[k],b=WX[k+1],c=(a+b)/2; dst('drywall',a+(b-a-2.2)/4,-40.6,(b-a-2.2)/2,C,.16,false,0); dst('drywall',b-(b-a-2.2)/4,-40.6,(b-a-2.2)/2,C,.16,false,0); put('desk_dark',c,-45.4,180); put('chair',c,-46.4,0,{solid:false}); put('shelf_books',a+1.4,-47.3,180); put('sofa',b-1,-43.4,-90); put('plant',a+.8,-41.4,0) }
  put('planter_office',-8.6,-38,90); put('planter_office',8.6,-38,90); put('sofa_b',-8.4,-44.6,90); put('sofa_b',8.4,-44.6,-90); put('reception',0,-44.6,180); crates(-11.6,-36); crates(11.6,-36.2); put('cabinet',-20,-37.4,0); put('cabinet',20,-37.4,0); put('copier',-29,-37.6,0); put('lockers',30,-37.4,0); put('cabinet',-35.4,-37.4,0); put('planter_office',35.6,-37.6,0);
  fillCover([(x,z)=>crates(x,z),(x,z)=>put('cabinet',x,z,pick([0,90])),(x,z)=>put('planter_office',x,z,pick([0,90])),(x,z)=>dst('board',x,z,1.8,1.7,.08,r()<.5)],5,4.2,(x,z)=>z>20||Math.abs(x)<3.4&&Math.abs(z-4)<4||Math.abs(x)>8&&Math.abs(x)<11&&z>-9&&z<18);
  finish();
}
return {build(kind,rng,TP,creekX){ begin(rng,rng()<.5?1:-1); if(kind==='city') city(); else if(kind==='office') office(); else { creekParams(TP); creek(TP,creekX) } quality(); },
  kitLoaded,dress,quality,tick(dt){uTime.value+=dt},ready:()=>ready,mirror:()=>M,tex,info:()=>({props:log.length,chunks:stat?stat.children.length:0}),mats:SM};
};
})();
