/* Gully Foam War: navigation and cover.
   Builds a walkable grid from the collision boxes (ramps, stairs, decks and bridges included), finds routes with A*,
   and knows which spots have something solid between you and a given direction. */
window.GullyNav=function(W){
'use strict';
const X0=-37, Z0=-45, NX=75, NZ=91, DIR=[[1,0],[1,1],[0,1],[-1,1],[-1,0],[-1,-1],[0,-1],[1,-1]], near=W.near, STEP=.45;
let ns=[], cells=[], covers=[], home=null, stamp=0, dirty=[], enabled=false;
const ci=(x,z)=>{const i=Math.round(x)-X0,j=Math.round(z)-Z0;return i<0||j<0||i>=NX||j>=NZ?-1:j*NX+i};
const sup=(x,z,y)=>{let h=W.GH(x,z);for(const b of near(x,z))if(x>b.x0-.1&&x<b.x1+.1&&z>b.z0-.1&&z<b.z1+.1&&y>=b.y1-STEP&&b.y1>h)h=b.y1;return h};
const hit=(x,z,y,r,top)=>{for(const b of near(x,z)){if(y>=b.y1-STEP||y+top<=b.y0)continue;const dx=x-Math.max(b.x0,Math.min(b.x1,x)),dz=z-Math.max(b.z0,Math.min(b.z1,z));if(dx*dx+dz*dz<r*r)return true}return false};
function cellNodes(i,j){ const x=i+X0,z=j+Z0,g=W.GH(x,z),hs=[g]; for(const b of near(x,z)) if(b.y1>g+.05&&b.y1<g+4.6&&x>b.x0&&x<b.x1&&z>b.z0&&z<b.z1&&!hs.some(h=>Math.abs(h-b.y1)<.12)) hs.push(b.y1);
  const out=[]; for(const h of hs) if(!hit(x,z,h+.02,.34,1.45)) out.push({x,z,y:h,e:[],wide:!hit(x,z,h+.02,.78,2.75),wet:h<W.WATER-.1,cl:0,ch:0,s:0,g:0,f:0,p:null,d:false,ok:false}); return out }
function walk(a,b){ let y=sup(a.x,a.z,a.y); for(let k=1;k<=9;k++){const t=k/9,x=a.x+(b.x-a.x)*t,z=a.z+(b.z-a.z)*t; if(hit(x,z,y,.31,1.42)) return false; const n=sup(x,z,y); if(y-n>3.4) return false; y=n} return Math.abs(y-b.y)<.3 }
function link(c){ for(const a of cells[c]||[]){ a.e=[]; for(let k=0;k<8;k++){const q=ci(a.x+DIR[k][0],a.z+DIR[k][1]); if(q<0) continue; for(const b of cells[q]) if(!b.d&&walk(a,b)) a.e.push(b,k&1?1.414:1)} cover(a) } }
function cover(a){ a.cl=a.ch=0; for(let k=0;k<4;k++){const [dx,dz]=DIR[k*2]; for(const d of [.75,1.1]){const x=a.x+dx*d,z=a.z+dz*d;let t=0;for(const b of near(x,z))if(x>b.x0&&x<b.x1&&z>b.z0&&z<b.z1&&b.y0<a.y+.5)t=Math.max(t,b.y1-a.y);if(t>=1.55){a.ch|=1<<k;break}if(t>=.72){a.cl|=1<<k;break}}} }
function flood(){ const s=nearest(0,31,0,true); ns.forEach(n=>n.ok=false); covers=[]; if(!s) return; const q=[s]; s.ok=true; while(q.length){const n=q.pop(); if((n.cl|n.ch)&&!n.wet)covers.push(n); for(let i=0;i<n.e.length;i+=2)if(!n.e[i].ok){n.e[i].ok=true;q.push(n.e[i])}} home=s }
function build(){ cells=[]; ns=[]; dirty=[]; for(let j=0;j<NZ;j++)for(let i=0;i<NX;i++){const c=cellNodes(i,j);cells.push(c);for(const n of c)ns.push(n)} for(let c=0;c<cells.length;c++) link(c); flood(); enabled=!!home&&covers.length>20 }
let floodT=0;
function changed(b){ dirty.push([b.x0,b.x1,b.z0,b.z1]) } // something broke: re-check just that patch of floor
function tick(dt){ if(dirty.length&&enabled){ const D=dirty.splice(0,4), set=new Set(), ring=new Set();
    for(const [x0,x1,z0,z1] of D) for(let x=Math.floor(x0-1);x<=Math.ceil(x1+1);x++)for(let z=Math.floor(z0-1);z<=Math.ceil(z1+1);z++){const c=ci(x,z);if(c>=0)set.add(c)}
    for(const c of set){ const i=c%NX,j=c/NX|0; cells[c].forEach(n=>n.d=true); cells[c]=cellNodes(i,j); for(let a=-1;a<=1;a++)for(let b=-1;b<=1;b++){const q=ci(i+X0+a,j+Z0+b);if(q>=0)ring.add(q)} } ring.forEach(link); floodT=.6 }
  if(floodT>0&&(floodT-=dt)<=0){ ns=[].concat(...cells); flood() } }
function nearest(x,z,y,any){ let best=null,bd=1e9; for(let r=0;r<=4&&bd>1.3+r*.6;r++) for(let i=-r;i<=r;i++)for(let j=-r;j<=r;j++){ if(Math.max(Math.abs(i),Math.abs(j))!==r) continue; const c=ci(x+i,z+j); if(c<0) continue; for(const n of cells[c]){ if(!any&&!n.ok) continue; const d=Math.hypot(n.x-x,n.z-z)+Math.abs(n.y-y)*2.2; if(d<bd){bd=d;best=n} } } return best }
// A* with a binary heap; "bias" makes different enemies prefer different streets, which is where flanking comes from
const H=[]; const up=i=>{const n=H[i];while(i>0){const p=(i-1)>>1;if(H[p].f<=n.f)break;H[i]=H[p];i=p}H[i]=n}, down=i=>{const n=H[i],L=H.length;for(;;){let c=i*2+1;if(c>=L)break;if(c+1<L&&H[c+1].f<H[c].f)c++;if(H[c].f>=n.f)break;H[i]=H[c];i=c}H[i]=n};
function path(a,b,o){ if(!a||!b) return null; o=o||{}; stamp++; H.length=0; a.s=stamp;a.g=0;a.p=null;a.c=false;a.f=0; H.push(a); let it=0, best=a, bh=1e9; const seed=o.seed||0;
  while(H.length&&it++<5200){ const n=H[0],l=H.pop(); if(H.length){H[0]=l;down(0)} if(n===b){best=b;break} n.c=true;
    for(let i=0;i<n.e.length;i+=2){ const m=n.e[i]; if(m.d||m.s===stamp&&m.c) continue; let w=n.e[i+1]; if(m.wet) w*=2.2; if(o.wide&&!m.wide) w+=9; if(seed) w*=1+.75*(Math.sin((m.x>>3)*12.9+(m.z>>3)*78.2+seed*3.7)*.5+.5);
      const g=n.g+w+Math.abs(m.y-n.y)*.5; if(m.s!==stamp||g<m.g){ const nw=m.s!==stamp; m.s=stamp;m.c=false;m.g=g;m.p=n;const h=Math.hypot(m.x-b.x,m.z-b.z)+Math.abs(m.y-b.y);m.f=g+h;if(h<bh){bh=h;best=m} if(nw){H.push(m);up(H.length-1)} else {const k=H.indexOf(m);if(k>=0)up(k);else{H.push(m);up(H.length-1)}} } } }
  const out=[]; for(let n=best;n;n=n.p) out.push(n); return out.reverse() }
function clear(ax,az,ay,bx,bz,by,r){ const L=Math.hypot(bx-ax,bz-az),n=Math.max(1,Math.ceil(L/.35)); let y=ay; for(let k=1;k<=n;k++){const t=k/n,x=ax+(bx-ax)*t,z=az+(bz-az)*t; if(hit(x,z,y,r,1.42)) return false; const s=sup(x,z,y); if(y-s>1.2) return false; y=s} return Math.abs(y-by)<.6 }
/* where should this enemy walk right now to end up at (tx,tz)? returns [x,z,final?] */
function steer(e,tx,tz,ty,dt){ if(!enabled) return [tx,tz,true]; const N=e.nav||(e.nav={t:0,ct:Math.random()*.2,seed:Math.random()*50});
  N.t-=dt; N.ct-=dt; const moved=N.gx==null||Math.hypot(tx-N.gx,tz-N.gz)>(Math.hypot(tx-e.x,tz-e.z)>14?4:1.6)||Math.abs(ty-N.gy)>.8, r=Math.min(.36,.3*e.t.s+.04);
  if(N.t<=0||moved&&N.t<1.1||!N.path){ N.t=1.6+Math.random()*.7; N.gx=tx;N.gz=tz;N.gy=ty; N.goal=nearest(tx,tz,ty); N.path=path(nearest(e.x,e.z,e.y),N.goal,{seed:e.t.boss?0:N.seed,wide:e.t.boss}); N.i=0; N.ct=0 }
  const P=N.path; if(!P||!P.length) return [tx,tz,true];
  if(N.ct<=0){ N.ct=.18+Math.random()*.08; if(Math.hypot(tx-e.x,tz-e.z)<9&&clear(e.x,e.z,e.y,tx,tz,ty,r)){N.direct=true} else { N.direct=false; let j=N.i; for(let k=Math.min(P.length-1,N.i+7);k>N.i;k--) if(clear(e.x,e.z,e.y,P[k].x,P[k].z,P[k].y,r)){j=k;break} N.i=j } }
  if(N.direct) return [tx,tz,true]; const w=P[N.i]; if(Math.hypot(w.x-e.x,w.z-e.z)<.45&&N.i<P.length-1) N.i++; const q=P[N.i]; return [q.x,q.z,N.i>=P.length-1] }
// ---------------- cover ----------------
const quad=(dx,dz)=>Math.abs(dx)>Math.abs(dz)?(dx>0?0:2):(dz>0?1:3);
function pickCover(e,P,o){ if(!covers.length) return null; let best=null,bs=1e9,los=0; const a=new THREE.Vector3(),b=new THREE.Vector3(P.x,P.y+o.eye,P.z);
  for(let t=0;t<90&&los<9;t++){ const n=covers[Math.random()*covers.length|0]; if(n.d||!n.ok) continue; const de=Math.hypot(n.x-e.x,n.z-e.z); if(de>o.reach) continue; const dx=P.x-n.x,dz=P.z-n.z,dp=Math.hypot(dx,dz); if(dp<o.min||dp>o.max) continue; const k=1<<quad(dx,dz); if(!((n.cl|n.ch)&k)) continue; if(o.taken(n)) continue; const low=!!(n.cl&k);
    let sc=de*.55+Math.abs(dp-o.want)*.8+(low?0:1.5)-Math.min(3,n.y)*(o.high||.4)+Math.random()*4; if(sc>=bs) continue; los++; a.set(n.x,n.y+(low?.62:1.15),n.z); if(W.hasLOS(a,b,0)) continue; let peek=null;
    if(low){a.y=n.y+1.22;if(!W.hasLOS(a,b,1))continue} else { for(let i=0;i<n.e.length;i+=2){const m=n.e[i];if(m.wet||Math.abs(m.y-n.y)>.5)continue;a.set(m.x,m.y+1.15,m.z);if(W.hasLOS(a,b,1)){peek=m;break}} if(!peek) continue }
    bs=sc;best={n,low,peek} } return best }
// ---------------- spawning and loot ----------------
function spot(o){ let best=null,bs=-1e9; const a=new THREE.Vector3(),b=new THREE.Vector3(o.px,o.py+1.2,o.pz); for(let t=0;t<(o.tries||160);t++){ const n=ns[Math.random()*ns.length|0]; if(!n.ok||n.d||n.wet||Math.abs(n.x)>34||Math.abs(n.z)>42||n.e.length<10||o.wide&&!n.wide) continue; if(o.ground&&Math.abs(n.y-W.GH(n.x,n.z))>.3) continue; const d=Math.hypot(n.x-o.px,n.z-o.pz); if(d<o.min) continue; let sc=Math.random()*3+(o.score?o.score(n,d):0); if(sc<=bs) continue; if(o.hidden){a.set(n.x,n.y+1.3,n.z);if(W.hasLOS(a,b,0))sc-=9} if(sc>bs){bs=sc;best=n} } return best }
return {build,changed,tick,steer,pickCover,spot,nearest,path,on:()=>enabled,stats:()=>({nodes:ns.length,reach:ns.filter(n=>n.ok).length,covers:covers.length}),all:()=>ns,covers:()=>covers};
};
