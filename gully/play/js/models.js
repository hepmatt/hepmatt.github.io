/* Gully Foam War: Blender models.
   Loads the GLB models built by tools/blender (packed as .js files so they also load from file:// and in the desktop app),
   then builds and animates enemies and the first-person blaster. Optional: if anything here is missing or fails,
   game.js keeps using its original box-and-cylinder models. The Low graphics preset also uses the originals. */
(function(){
'use strict';
const V3=THREE.Vector3, Q4=THREE.Quaternion, V=(x,y,z)=>new V3(x,y,z);
const PEOPLE=['scout_a','scout_b','runner','sniper','heavy','boss','bigbro'];
const WHO={basic:['scout_a','scout_b'],runner:['runner'],sniper:['sniper'],heavy:['heavy'],boss:['boss'],ally:['bigbro']};
const FOE={blaster:'foe_blaster',small:'foe_small',long:'foe_long',bat:'foe_bat'};
const lib={}; let guns=null, env=null, state='idle', MATS=null;
const MP=window.GULLY_MODELS=window.GULLY_MODELS||{};

// ---------------- loading ----------------
function script(src){const have=/models\/(\w+)\.js$/.exec(src);if(have&&MP[have[1]]) return Promise.resolve(); return new Promise((ok,no)=>{const s=document.createElement('script');s.src=src;s.onload=ok;s.onerror=()=>no(new Error('missing '+src));document.head.appendChild(s)})}
function parse(name){
  const b=atob(MP[name]); MP[name]=null; const u=new Uint8Array(b.length); for(let i=0;i<b.length;i++)u[i]=b.charCodeAt(i);
  return new Promise((ok,no)=>new THREE.GLTFLoader().parse(u.buffer,'',ok,no));
}
async function load(renderer,done,kit){
  if(state!=='idle'||!THREE.GLTFLoader||!THREE.SkeletonUtils) return; state='loading';
  try{
    makeEnv(renderer);
    if(kit) script('assets/models/kit.js').then(()=>parse('kit')).then(g=>kit(g.scene)).catch(e=>console.warn('Level kit unavailable, using plain blocks.',e));
    await Promise.all(['blasters',...PEOPLE].map(async n=>{ await script('assets/models/'+n+'.js'); const g=await parse(n); if(n==='blasters') prepGuns(g.scene); else prepPerson(n,g.scene,renderer) }));
    state='ready'; done&&done();
  }catch(err){ state='failed'; console.warn('Blender models unavailable, using the built-in ones.',err) }
}
function makeEnv(R){ // small studio environment so metal, lenses and plastic have something to reflect
  const s=new THREE.Scene(), g=new THREE.SphereGeometry(10,32,16), c=[], p=g.attributes.position, sky=new THREE.Color('#a9c4dc'), mid=new THREE.Color('#d9d6c8'), low=new THREE.Color('#4a4a38'), t=new THREE.Color();
  for(let i=0;i<p.count;i++){const y=p.getY(i)/10; y>0?t.copy(mid).lerp(sky,Math.min(1,y*1.6)):t.copy(mid).lerp(low,Math.min(1,-y*4)); c.push(t.r,t.g,t.b)}
  g.setAttribute('color',new THREE.Float32BufferAttribute(c,3)); s.add(new THREE.Mesh(g,new THREE.MeshBasicMaterial({vertexColors:true,side:THREE.BackSide})));
  const card=(x,y,z,w,h,k)=>{const m=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({color:new THREE.Color(k,k,k*0.95),side:THREE.DoubleSide}));m.position.set(x,y,z);m.lookAt(0,0,0);s.add(m)};
  card(4,7,3,4,4,5); card(-6,4,-2,1.2,6,2.4); card(6,2,-5,1,5,1.8);
  const pm=new THREE.PMREMGenerator(R); env=pm.fromScene(s,0.03).texture; pm.dispose();
}

// ---------------- people ----------------
// Rest pose is read once per model. Every frame each bone gets a "delta" rotation D (model space) from its rest pose.
function prepPerson(name,scene,R){
  scene.updateMatrixWorld(true); const bones={}, order=[], grip={}; let body=null, lens=null;
  scene.traverse(o=>{ if(o.isBone){const p=V(),q=new Q4(),s=V(); o.matrixWorld.decompose(p,q,s); bones[o.name]={p,q,parent:o.parent&&o.parent.isBone?o.parent.name:null}; order.push(o.name)} if(o.isSkinnedMesh){ if(/lens/i.test(o.name)||/lens/i.test(o.material.name)) lens=o; else if(!/^far/i.test(o.name)) body=o }
    if(o.userData.grip_l) for(const h of['l','r']){const g=o.userData['grip_'+h];grip[h]={c:V(g[0],g[1],g[2]),u:V(g[3],g[4],g[5]).normalize(),p:V(g[6],g[7],g[8]).normalize()}} });
  scene.traverse(o=>{ if(o.isSkinnedMesh){o.geometry.userData.keep=true; o.geometry.boundingSphere=new THREE.Sphere(V(0,0.6,0),2.4)} });
  const m=body.material; m.skinning=true; m.metalness=0; m.envMap=null; m.side=THREE.DoubleSide; m.shadowSide=THREE.DoubleSide;
  for(const k of['map','normalMap','roughnessMap']) if(m[k]){m[k].encoding=THREE.LinearEncoding; m[k].anisotropy=Math.min(4,R.capabilities.getMaxAnisotropy())} // the game renders without gamma conversion
  m.metalnessMap=null; m.color.setScalar(1.3); m.normalScale.set(1.15,1.15*Math.sign(m.normalScale.y||1));
  for(const b in bones){const B=bones[b]; if(B.parent) B.off=B.p.clone().sub(bones[B.parent].p)}
  const L=(a,b)=>bones[a].p.distanceTo(bones[b].p);
  for(const h in grip){const G=grip[h];G.p.addScaledVector(G.u,-G.p.dot(G.u)).normalize();G.off=G.c.clone().sub(bones['hand_'+h].p);G.inv=basis(new Q4(),V().crossVectors(G.u,G.p),G.u,G.p.clone()).invert()}
  lib[name]={scene,grip,bones,order,mat:m,k:1.36/(bones.head.p.y+0.065),len:{ua:L('upperarm_l','lowerarm_l'),fa:L('lowerarm_l','hand_l'),th:L('thigh_l','calf_l'),sh:L('calf_l','foot_l')}};
}
const LENSM={};
function lensMat(c){ if(!LENSM[c]){const m=new THREE.MeshStandardMaterial({color:'#3a3d46',roughness:0.1,metalness:0.9,envMap:env,envMapIntensity:1.1,emissive:c,emissiveIntensity:0.24,skinning:true}); m.userData.keep=true; LENSM[c]=m; if(window.GFX)GFX.glow(m,1.5)} return LENSM[c] }
const foeM={};
function makeRig(T){
  const names=WHO[T.key]; if(!names) return null; const A=lib[names[Math.random()*names.length|0]]; if(!A) return null;
  const g=new THREE.Group(), body=THREE.SkeletonUtils.clone(A.scene), mat=A.mat.clone(), bone={}; mat.skinning=true;
  body.traverse(o=>{ if(o.isBone) bone[o.name]=o; if(o.isSkinnedMesh){ const isL=/lens/i.test(o.name)||/lens/i.test(o.material.name); o.material=isL?lensMat(T.eye):mat; o.castShadow=!isL; o.receiveShadow=!isL; } });
  let near=null,far=null; body.traverse(o=>{if(o.isSkinnedMesh&&o.material===mat){if(/^far/i.test(o.name))far=o;else near=o}}); if(far)far.visible=false;
  const inner=new THREE.Group(); inner.add(body); inner.scale.setScalar(A.k*T.s); g.add(inner);
  const gun=guns[FOE[T.gun]].clone(); const L=gun.getObjectByName('handL'), hl=L?L.position.clone():V(0,-0.014,-0.15);
  if(!foeM[T.gunCol]){const m=MATS.skinBase.clone();m.map=null;m.color.set(T.gunCol).multiplyScalar(1.25);m.userData.keep=true;foeM[T.gunCol]=m}
  gun.traverse(o=>{ if(o.isMesh){ if(o.material.name==='foe') o.material=foeM[T.gunCol]; o.castShadow=true } });
  inner.add(gun);
  const D={}, W={}; A.order.forEach(b=>{D[b]=new Q4();W[b]=V()});
  return {g,inner,gun,mats:{body:mat},s:T.s,model:A,bone,D,W,T,hl,aimK:0,kick:0,aim:false,pitch:0,seed:Math.random()*9,skel:body,near,far};
}
function freeRig(r){ r.skel.traverse(o=>{ if(o.isSkinnedMesh&&o.skeleton&&o.skeleton.boneTexture){o.skeleton.boneTexture.dispose();o.skeleton.boneTexture=null} }) }

const X=V(1,0,0),Y=V(0,1,0),Z=V(0,0,1), a=V(),b=V(),c=V(),d=V(),e=V(),q=new Q4(),q2=new Q4(),m4=new THREE.Matrix4(), ql=new Q4();
const rotX=t=>q2.setFromAxisAngle(X,t);
function place(r,n){const B=r.model.bones[n]; if(B.parent) r.W[n].copy(B.off).applyQuaternion(r.D[B.parent]).add(r.W[B.parent])}
function follow(r,n){place(r,n); r.D[n].copy(r.D[r.model.bones[n].parent])}
function aimBone(r,n,child,dir){ // swing bone so it points along dir, keeping its parent's twist
  const B=r.model.bones, p=B[n].parent; a.copy(B[child].p).sub(B[n].p).normalize().applyQuaternion(r.D[p]); q.setFromUnitVectors(a,b.copy(dir).normalize()); r.D[n].copy(q).multiply(r.D[p]);
}
function limb(r,n1,n2,n3,l1,l2,target,pole){ // two-bone IK
  const s=r.W[n1]; c.copy(target).sub(s); let L=c.length(); const mx=(l1+l2)*0.995; if(L>mx){c.multiplyScalar(mx/L);L=mx} L=Math.max(L,Math.abs(l1-l2)+0.02);
  const dir=d.copy(c).normalize(), ca=Math.max(-1,Math.min(1,(l1*l1+L*L-l2*l2)/(2*l1*L))), h=Math.sqrt(1-ca*ca); e.copy(pole).addScaledVector(dir,-pole.dot(dir)).normalize();
  const el=V().copy(s).addScaledVector(dir,ca*l1).addScaledVector(e,h*l1), wr=V().copy(s).addScaledVector(dir,L);
  aimBone(r,n1,n2,V().copy(el).sub(s)); place(r,n2); aimBone(r,n2,n3,V().copy(wr).sub(r.W[n2])); place(r,n3); return wr;
}
function basis(out,x,y,z){m4.makeBasis(x,y,z);return out.setFromRotationMatrix(m4)}
/* Put a hand around something. ctr: centre of the thing being held, u: its axis (little finger to index finger side),
   p: direction the palm faces. The rest-pose equivalents are measured from each character's own hand in Blender. */
function handTo(r,s,ctr,u,p,pole){
  const G=r.model.grip[s]; u.normalize(); p.addScaledVector(u,-u.dot(p)).normalize(); const Dh=basis(new Q4(),V().crossVectors(u,p),u,p).multiply(G.inv), L=r.model.len;
  limb(r,'upperarm_'+s,'lowerarm_'+s,'hand_'+s,L.ua,L.fa,ctr.clone().sub(G.off.clone().applyQuaternion(Dh)),pole); r.D['hand_'+s].copy(Dh);
}
function apply(r){
  const B=r.model.bones; for(const n of r.model.order){const o=r.bone[n], P=B[n].parent;
    q.copy(r.D[n]).multiply(B[n].q); if(P){q2.copy(r.D[P]).multiply(B[P].q).invert(); o.quaternion.copy(q2.multiply(q))} else {o.position.copy(r.W[n]); o.quaternion.copy(q)}}
}
function pose(r,P,alive,yaw,gunPitch,dt){
  if(r.far){const c=window.MODELS.eye, p=alive?P.meta:P[2], f=!!c&&(c.x-p.x)**2+(c.z-p.z)**2>(r.s>1.5?900:300); if(f!==r.far.visible){r.far.visible=f;r.near.visible=!f}}
  const M=r.model,B=M.bones,D=r.D,W=r.W,ks=M.k*r.s; dt=dt||0.016; r.kick=Math.max(0,r.kick-dt*7);
  if(alive){
    const o=P.meta, ph=o.phase, k=o.amp, bat=r.T.gun==='bat'; r.inner.position.set(o.x,o.y,o.z); r.inner.rotation.set(0,yaw,0); r.aimK+=((r.aim||bat?1:0)-r.aimK)*Math.min(1,dt*8); const t=(r.clock=(r.clock||0)+dt)+r.seed;
    const dk=o.duck||0, run=k*(r.T.key==='runner'?1.15:1), breathe=Math.sin(t*1.9)*0.006, lean=0.06+0.10*k+0.05*r.aimK+0.42*dk, sw=Math.sin(ph);
    W.pelvis.copy(B.pelvis.p); W.pelvis.y+=-0.045-0.50*dk-0.02*k+Math.abs(Math.cos(ph))*0.045*k+breathe*0.4; W.pelvis.x+=Math.cos(ph)*0.018*k; W.pelvis.z=-0.02;
    const blade=0.42*r.aimK*(bat?0.4:1); // side-on shooting stance
    D.pelvis.setFromAxisAngle(Y,-blade*0.5+sw*0.10*k).multiply(rotX(lean*0.45));
    [['spine_01',.35],['spine_02',.4],['spine_03',.45]].forEach(([n,f])=>{place(r,n); D[n].setFromAxisAngle(Y,-blade*(0.5+f*0.6)-sw*0.10*k*f).multiply(rotX(lean*(0.5+f)+breathe*2))});
    place(r,'neck_01'); D.neck_01.setFromAxisAngle(Y,-blade*0.3).multiply(rotX(0.10+r.pitch*-0.3)); place(r,'head'); D.head.setFromAxisAngle(Y,(1-r.aimK)*Math.sin(t*0.7)*0.35*(1-k)).multiply(rotX(0.05+0.13*r.aimK-r.pitch*0.5-0.32*dk)); if(!bat&&r.T.gun!=='small') D.head.multiply(q2.setFromAxisAngle(Z,0.16*r.aimK)); // cheek to the stock
    // legs
    for(const s of['r','l']){ const f=ph+(s==='l'?Math.PI:0), sg=s==='l'?1:-1; place(r,'thigh_'+s); const fw=Math.sin(f)*0.40*run, lift=Math.max(0,Math.cos(f))*(0.10+0.14*k)*k, st=(1-k)*(s==='l'?0.15:-0.15)*(0.4+0.6*r.aimK+dk);
      const tgt=V(B['foot_'+s].p.x*(1-0.35*k)*0.86,B['foot_'+s].p.y+lift,fw+st-0.03); limb(r,'thigh_'+s,'calf_'+s,'foot_'+s,M.len.th,M.len.sh,tgt,V(sg*0.18,0,1)); D['foot_'+s].setFromAxisAngle(Y,sg*0.10*(1-k)-blade*0.3).multiply(rotX((lift*1.9-Math.min(0,Math.sin(f))*0.25*k)))}
    for(const s of['l','r']){place(r,'clavicle_'+s);D['clavicle_'+s].copy(D.spine_03);place(r,'upperarm_'+s)}
    // weapon and hands
    const sh=W.upperarm_r, gp=V(), gq=new Q4(), kind=r.T.gun, small=kind==='small', stock=kind==='long'?0.300:0.262; let gpitch, gyaw=0;
    if(bat){ const p=gunPitch==null?-1.1:gunPitch, up=Math.max(0,Math.min(1,-p-0.6)); gp.set(-0.13+Math.sin(ph)*0.02*k,B.spine_03.p.y+0.02+up*0.10-0.45*dk,0.36-up*0.08); gpitch=p; gyaw=-0.30*up }
    else { const A=r.aimK, low=1-A, ax=small?-0.02:sh.x*0.74, ay=sh.y+(small?0.035:0.005), az=small?sh.z+0.40:sh.z+0.075+stock; // butt of the stock in the shoulder pocket
      gp.set(ax*A-0.12*low,ay*A+(sh.y-0.30)*low+Math.sin(ph*2)*0.012*k,az*A+(sh.z+0.27)*low-r.kick*0.045); gpitch=(gunPitch||0)-r.pitch*A+0.55*low-r.kick*0.07; gyaw=0.75*low }
    gq.setFromAxisAngle(Y,gyaw).multiply(rotX(gpitch)); r.gun.position.copy(gp); r.gun.quaternion.copy(gq).multiply(q2.setFromAxisAngle(Y,Math.PI)); // models point down -Z
    const gv=(x,y,z)=>V(x,y,z).applyQuaternion(gq), at=(x,y,z)=>gp.clone().add(gv(x,y,z)); // x: his left, y: up, z: down the barrel
    if(bat){ handTo(r,'r',at(0,0,0.055),gv(0,0,1),gv(0.75,-0.35,0),V(-0.8,-1,-0.1)); handTo(r,'l',at(0,0,-0.045),gv(0,0,1),gv(-0.75,-0.35,0),V(0.8,-1,-0.1)) }
    else { handTo(r,'r',at(0,-0.052,-0.012),gv(0,0.95,0.27),gv(0.94,0,0.34),V(-0.55,-1,-0.1));
      if(small) handTo(r,'l',at(0.012,-0.066,0.004),gv(0,0.95,0.27),gv(-0.62,0,0.55),V(0.6,-1,0)); // cup the other hand
      else handTo(r,'l',at(0,r.hl.y+0.012,-r.hl.z),gv(0,0,1),gv(-0.35,1,0),V(0.35,-1,0.05)) }
    r.gun.visible=true;
  } else {
    // follow the ragdoll points
    const s=1/ks, p=i=>V().copy(P[i]).sub(P[2]).multiplyScalar(s), up=p(1).normalize(), side=V(); r.inner.position.copy(P[2]); r.inner.rotation.set(0,0,0); r.gun.visible=false;
    const fr=(out,i,j)=>{side.copy(P[j]).sub(P[i]).addScaledVector(up,0); side.addScaledVector(up,-side.dot(up)); if(side.lengthSq()<1e-6) side.copy(X); side.normalize(); return basis(out,side.clone(),up,V().crossVectors(side,up))};
    W.pelvis.set(0,0.03,0); fr(D.pelvis,7,9); const ch=fr(new Q4(),3,5); if(D.pelvis.angleTo(ch)>1.5) ch.copy(D.pelvis).slerp(fr(q2.clone(),3,5),0.5);
    [['spine_01',.3],['spine_02',.65],['spine_03',1]].forEach(([n,f])=>{place(r,n);D[n].copy(D.pelvis).slerp(ch,f)});
    place(r,'neck_01'); aimBone(r,'neck_01','head',V().copy(P[0]).sub(P[1])); D.neck_01.slerp(D.spine_03,0.5); follow(r,'head'); q.setFromUnitVectors(a.copy(Y).applyQuaternion(D.neck_01),b.copy(P[0]).sub(P[1]).normalize()); D.head.copy(q).multiply(D.neck_01);
    for(const [s2,el,ha,kn,ft] of[['r',3,4,7,8],['l',5,6,9,10]]){
      place(r,'clavicle_'+s2);D['clavicle_'+s2].copy(D.spine_03);place(r,'upperarm_'+s2); aimBone(r,'upperarm_'+s2,'lowerarm_'+s2,p(el).sub(W['upperarm_'+s2])); place(r,'lowerarm_'+s2); aimBone(r,'lowerarm_'+s2,'hand_'+s2,V().copy(P[ha]).sub(P[el])); follow(r,'hand_'+s2);
      place(r,'thigh_'+s2); aimBone(r,'thigh_'+s2,'calf_'+s2,p(kn).sub(W['thigh_'+s2])); place(r,'calf_'+s2); aimBone(r,'calf_'+s2,'foot_'+s2,V().copy(P[ft]).sub(P[kn])); follow(r,'foot_'+s2);
    }
  }
  apply(r);
}

// ---------------- blasters ----------------
function noiseTex(draw,rep){const cv=document.createElement('canvas');cv.width=cv.height=256;const x=cv.getContext('2d');draw(x);const t=new THREE.CanvasTexture(cv);t.wrapS=t.wrapT=THREE.RepeatWrapping;t.repeat.set(rep,rep);t.anisotropy=4;return t}
function prepGuns(scene){
  const grain=noiseTex(x=>{const im=x.createImageData(256,256);for(let i=0;i<65536;i++){const v=128+(Math.random()-.5)*90;im.data.set([v,v,v,255],i*4)}x.putImageData(im,0,0)},3);
  const wear=noiseTex(x=>{x.fillStyle='#b4b4b4';x.fillRect(0,0,256,256);for(let i=0;i<160;i++){x.strokeStyle=`rgba(${Math.random()<.5?255:90},${Math.random()<.5?255:90},90,${.05+Math.random()*.2})`;x.lineWidth=.5+Math.random()*1.4;const a=Math.random()*256,b=Math.random()*256,t=Math.random()*6.3,l=6+Math.random()*46;x.beginPath();x.moveTo(a,b);x.lineTo(a+Math.cos(t)*l,b+Math.sin(t)*l);x.stroke()}
    for(let i=0;i<30;i++){const g=x.createRadialGradient(0,0,0,0,0,30);g.addColorStop(0,'rgba(255,255,255,.22)');g.addColorStop(1,'rgba(255,255,255,0)');x.save();x.translate(Math.random()*256,Math.random()*256);x.fillStyle=g;x.fillRect(-30,-30,60,60);x.restore()}},1);
  const wood=noiseTex(x=>{x.fillStyle='#fff';x.fillRect(0,0,256,256);for(let i=0;i<120;i++){x.strokeStyle=`rgba(50,24,6,${.05+Math.random()*.22})`;x.lineWidth=.6+Math.random()*2.6;const y=Math.random()*256;x.beginPath();x.moveTo(0,y);x.bezierCurveTo(80,y+Math.random()*14-7,170,y+Math.random()*14-7,256,y);x.stroke()}},1);
  const std=(o)=>{const m=new THREE.MeshStandardMaterial(Object.assign({envMap:env,envMapIntensity:0.45,roughnessMap:wear,bumpMap:grain,bumpScale:0.00025},o));m.userData.keep=true;return m};
  MATS={skinBase:std({color:'#8a8f96',roughness:0.68,envMapIntensity:0.28}),dark:std({color:'#26282b',roughness:0.7}),rubber:std({color:'#191a1b',roughness:1,envMapIntensity:0.2,bumpScale:0.0008}),metal:std({color:'#a9afb4',roughness:0.42,metalness:0.95,envMapIntensity:0.95}),steel:std({color:'#4d535a',roughness:0.5,metalness:0.85,envMapIntensity:0.9}),
    orange:std({color:'#ff6a12',roughness:0.6}),white:std({color:'#dcdad2',roughness:0.6}),wood:std({color:'#9a5f2e',roughness:0.6,map:wood}),glass:std({color:'#16425c',roughness:0.1,metalness:0.6,envMapIntensity:1.4,roughnessMap:null}),dart:std({color:'#2f8fc4',roughness:1}),red:std({color:'#e0241c',roughness:0.4,emissive:'#a00c06'}),
    paint:std({color:'#ff3fa4',roughness:0.25,envMapIntensity:0.8}),green:std({color:'#5d6a45',roughness:0.75}),lucky:std({color:'#5fae5a',roughness:0.3}),webbing:std({color:'#2a2820',roughness:1}),glove:std({color:'#38342e',roughness:0.95,bumpScale:0.0009}),gloveback:std({color:'#565c60',roughness:0.6}),sleeve:std({color:'#6a6f5a',roughness:1,envMapIntensity:0.15,bumpScale:0.0012}),fpskin:std({color:'#c98f6c'}),foe:std({color:'#2f4f2a'})};
  guns={}; scene.traverse(o=>{ if(o.isMesh){o.geometry.userData.keep=true; const n=o.material.name; if(MATS[n]) o.material=MATS[n]; else {o.material=MATS.skinBase.clone();o.material.userData.keep=true} o.material.name=n} });
  scene.children.slice().forEach(o=>guns[o.name]=o);
}
const GUN_OF={rosa:'drizzle',dev:'broadside',tibbs:'pinpoint'}, armM=V();
/* o: {id, boom, skinMap, gold, tier:{dmg..}, colors, on:{mod_dmg,...,twin,laser,scope,lucky}, ammo, paint, sleeve} */
function viewGun(o){
  const src=guns[o.boom?'boomtube':GUN_OF[o.id]], g=new THREE.Group(), gun=src.clone(), own=[]; gun.position.set(0,0,0);
  const mk=(base,f)=>{const m=base.clone();m.userData={};f(m);own.push(m);return m};
  const skin=mk(MATS.skinBase,m=>{m.map=o.skinMap;m.color.setScalar(o.gold?1:0.82);if(o.gold){m.metalness=0.9;m.roughness=0.32;m.envMapIntensity=1.25;m.emissive.set('#3a2a04')}});
  const paint=mk(MATS.paint,m=>m.color.set(o.paint||'#ff3fa4')), up={}, sleeve=mk(MATS.sleeve,m=>m.color.set(o.sleeve||'#6a6f5a'));
  for(const k in o.colors||{}) up['up_'+k]=mk(MATS.skinBase,m=>{m.color.set(o.colors[k]);m.roughness=0.5});
  const dress=r=>r.traverse(x=>{ if(!x.isMesh) return; x.frustumCulled=false; const n=x.material.name; if(n==='skin')x.material=skin; else if(n==='paint')x.material=paint; else if(n==='sleeve')x.material=sleeve; else if(up[n])x.material=up[n] });
  const base=n=>n.replace(/_?\d+$/,'');
  gun.children.slice().forEach(c=>{const n=base(c.name); if(/^(mod_|twin|laser|scope|lucky|ammo_)/.test(n)&&!(o.on&&o.on[n])) gun.remove(c)});
  dress(gun); g.add(gun); const part=n=>gun.children.find(c=>base(c.name)===n)||null;
  const hop=part('ammo_paint'); if(hop&&(o.id==='tibbs'||part('scope'))){hop.rotation.z=0.75;hop.position.set(0.012,0.012,0.0)} // clear of the scope
  const R=part('fp_R'), L=part('fp_L'); // hands fitted to this blaster by tools/blender/hands.py
  const pump=part('pump');
  g.userData.parts={gun,L,R,pump,own,l0:L.position.clone(),lq:L.quaternion.clone(),p0:pump&&pump.position.clone(),id:o.boom?'boom':o.id};
  return g;
}
/* A picture of the blaster as it is built right now, for the HUD, shop and win screen. Same options as viewGun.
   Parts that can still be bought are drawn as faint outlines where they would bolt on. Returns a data URL. */
let picRT=null, ghostM=null, ghostL=null; const edgeC=new Map();
function picture(R,o,w,h){
  const all={mod_dmg:1,mod_rate:1,mod_mag:1,mod_reload:1,mod_speed:1,twin:1,laser:1,lucky:1,scope:o.id!=='tibbs'}, on=o.on||{}; for(const k in on) if(on[k]) all[k]=1;
  const g=viewGun(Object.assign({},o,{on:all})), p=g.userData.parts, gun=p.gun, base=n=>n.replace(/_?\d+$/,''), sc=new THREE.Scene(), S=2, W=w*S, H=h*S;
  if(!ghostM){ ghostM=new THREE.MeshBasicMaterial({color:'#d8e6c4',transparent:true,opacity:.10,depthWrite:false}); ghostL=new THREE.LineBasicMaterial({color:'#dbe8c8',transparent:true,opacity:.42,depthWrite:false}); ghostM.userData.keep=ghostL.userData.keep=true }
  gun.children.slice().forEach(c=>{ const n=base(c.name); if(/^fp_/.test(n)){gun.remove(c);return} if(!(n in all)||on[n]) return;
    c.traverse(m=>{ if(!m.isMesh) return; m.material=ghostM; let e=edgeC.get(m.geometry); if(!e){e=new THREE.EdgesGeometry(m.geometry,38);e.userData.keep=true;edgeC.set(m.geometry,e)} const l=new THREE.LineSegments(e,ghostL); l.userData.line=1; (m.userData.addL=m.userData.addL||[]).push(l) }); const ls=[]; c.traverse(m=>{if(m.userData.addL){ls.push([m,m.userData.addL]);delete m.userData.addL}}); ls.forEach(([m,a])=>a.forEach(l=>m.add(l))) });
  sc.add(g); const key=new THREE.DirectionalLight('#fff4e0',1.15), rim=new THREE.DirectionalLight('#bcd8ff',.55); key.position.set(1.4,2,1.2); rim.position.set(1.0,.4,-2); sc.add(key,rim,new THREE.HemisphereLight('#f2f6ff','#59604a',.75));
  const cam=new THREE.OrthographicCamera(-1,1,1,-1,.01,10); cam.position.set(2,.42,-.55); cam.lookAt(0,0,0); cam.updateMatrixWorld(); g.updateMatrixWorld(true);
  const b=new THREE.Box3(), v=V(), inv=cam.matrixWorldInverse.copy(cam.matrixWorld).invert(); // frame what is really there
  gun.traverse(m=>{ if(!m.isMesh) return; if(!m.geometry.boundingBox) m.geometry.computeBoundingBox(); const q=m.geometry.boundingBox; for(let i=0;i<8;i++) b.expandByPoint(v.set(i&1?q.max.x:q.min.x,i&2?q.max.y:q.min.y,i&4?q.max.z:q.min.z).applyMatrix4(m.matrixWorld).applyMatrix4(inv)) });
  const cx=(b.min.x+b.max.x)/2, cy=(b.min.y+b.max.y)/2, k=Math.max((b.max.x-b.min.x)/w,(b.max.y-b.min.y)/h)*.52; Object.assign(cam,{left:cx-w*k,right:cx+w*k,top:cy+h*k,bottom:cy-h*k}); cam.updateProjectionMatrix();
  if(!picRT||picRT.width!==W||picRT.height!==H){ if(picRT)picRT.dispose(); picRT=new THREE.WebGLRenderTarget(W,H) }
  const oldT=R.getRenderTarget(), oldC=R.getClearColor(new THREE.Color()), oldA=R.getClearAlpha(), oldS=R.shadowMap.enabled, oldAuto=R.autoClear, px=new Uint8Array(W*H*4);
  R.shadowMap.autoUpdate=false; R.autoClear=true; R.setRenderTarget(picRT); R.setClearColor('#000000',0); R.clear(); R.render(sc,cam); R.readRenderTargetPixels(picRT,0,0,W,H,px); R.setRenderTarget(oldT); R.setClearColor(oldC,oldA); R.autoClear=oldAuto; R.shadowMap.autoUpdate=true; freeView(g);
  const cv=document.createElement('canvas'); cv.width=W; cv.height=H; const c=cv.getContext('2d'), im=c.createImageData(W,H);
  for(let y=0;y<H;y++) for(let x=0;x<W;x++){ const i=(y*W+x)*4, j=((H-1-y)*W+x)*4, a=px[i+3], f=a?Math.min(255/a,4):1; im.data[j]=Math.min(255,px[i]*f); im.data[j+1]=Math.min(255,px[i+1]*f); im.data[j+2]=Math.min(255,px[i+2]*f); im.data[j+3]=a }
  c.putImageData(im,0,0); return cv.toDataURL('image/png');
}
const ease=t=>t<0?0:t>1?1:t*t*(3-2*t);
function animView(g,s){ // s:{kick, reload 0..1 or -1, cycle 0..1, sway, dt}
  const p=g.userData.parts; if(!p) return; let roll=0,pitch=0,drop=0,lh=0;
  if(s.reload>=0){const t=s.reload; roll=ease(t/0.18)*(1-ease((t-0.8)/0.2)); lh=ease((t-0.12)/0.2)*(1-ease((t-0.55)/0.25)); }
  p.gun.rotation.set(roll*0.42+s.kick*0.055,roll*0.30,-roll*0.55); p.gun.position.set(-roll*0.03,roll*0.035,s.kick*0.028);
  p.L.position.copy(p.l0); p.L.position.y-=lh*0.30; p.L.position.z+=lh*0.20; p.L.position.x-=lh*0.08; 
  if(p.pump){const c=s.cycle>0&&s.cycle<1?Math.sin(Math.PI*ease((s.cycle-0.12)/0.76)):0; p.pump.position.copy(p.p0); p.pump.position.z+=c*0.075; p.L.position.z+=c*0.075}
}
function freeView(g){ const p=g.userData.parts; if(p) p.own.forEach(m=>m.dispose()) }
window.MODELS={eye:null,load,env:()=>env,makeRig,pose,freeRig,viewGun,picture,animView,freeView,ready:()=>state==='ready'&&(!window.GFX||GFX.quality()!=='low'),loaded:()=>state==='ready',state:()=>state,lib};
})();
