// Ice floating in a tall glass while the drink is sipped away. Records poses per step of drain.
import R from '@dimforge/rapier3d-compat';
import { writeFileSync } from 'node:fs';
await R.init();
const H=5,B=.36,RI=.925,FULL=4.42,IR=.10,N=10,KEYS=60;
let seed=+(process.argv[2]||7); const rnd=()=>{seed=(seed*16807)%2147483647;return seed/2147483647;};
const G=28, world=new R.World({x:0,y:-G,z:0}); world.timestep=1/120; world.numSolverIterations=12;
const fix=world.createRigidBody(R.RigidBodyDesc.fixed());
world.createCollider(R.ColliderDesc.cuboid(2,.5,2).setTranslation(0,B-.5,0).setFriction(.12),fix);
const SEG=32; for(let i=0;i<SEG;i++){const a=i/SEG*2*Math.PI,t=.3;
  world.createCollider(R.ColliderDesc.cuboid(t,6,.13).setTranslation(Math.cos(a)*(RI+t),6,Math.sin(a)*(RI+t)).setRotation({x:0,y:Math.sin(-a/2),z:0,w:Math.cos(-a/2)}).setFriction(.04),fix);}
// straw: same line the shader draws
const P0=[-.35,B,.70],P1=[.72,5,.38]; const u=P1.map((v,i)=>v-P0[i]),l=Math.hypot(...u);u.forEach((v,i)=>u[i]=v/l);
const mid=P0.map((v,i)=>v+u[i]*4.5); // quaternion from +y to u
{const c=[u[2],0,-u[0]],w=1+u[1],m=Math.hypot(c[0],c[2],w);
 world.createCollider(R.ColliderDesc.cylinder(4.6,.105).setTranslation(...mid).setRotation({x:c[0]/m,y:0,z:c[2]/m,w:w/m}).setFriction(.05),fix);}
const cubes=[];
const spawn=(i)=>{const s=[.33+rnd()*.07,.29+rnd()*.07,.33+rnd()*.07];
  const q=[rnd()-.5,rnd()-.5,rnd()-.5,rnd()-.5],m=Math.hypot(...q);
  const b=world.createRigidBody(R.RigidBodyDesc.dynamic().setTranslation(-.15+(rnd()-.5)*.3,5.2,-.2+(rnd()-.5)*.2).setRotation({x:q[0]/m,y:q[1]/m,z:q[2]/m,w:q[3]/m}).setCcdEnabled(true));
  world.createCollider(R.ColliderDesc.roundCuboid(s[0]-IR,s[1]-IR,s[2]-IR,IR).setDensity(.917*.92*s[0]*s[1]*s[2]/((s[0]-IR)*(s[1]-IR)*(s[2]-IR))).setFriction(.06).setRestitution(.05),b);
  cubes.push({b,s});};
const rot=(q,v)=>{const{x,y,z,w}=q,t=[2*(y*v[2]-z*v[1]),2*(z*v[0]-x*v[2]),2*(x*v[1]-y*v[0])];return[v[0]+w*t[0]+y*t[2]-z*t[1],v[1]+w*t[1]+z*t[0]-x*t[2],v[2]+w*t[2]+x*t[1]-y*t[0]];};
function step(L){
  for(const{b,s}of cubes){b.resetForces(true);b.resetTorques(true);const p=b.translation(),q=b.rotation(),v=b.linvel(),w=b.angvel();
    const vol=8*s[0]*s[1]*s[2]*.92,f=vol*G/8;let wet=0;
    for(let k=0;k<8;k++){const c=rot(q,[(k&1?1:-1)*s[0]*.6,(k&2?1:-1)*s[1]*.6,(k&4?1:-1)*s[2]*.6]);
      const d=Math.min(1,Math.max(0,(L-(p.y+c[1]))/.22+.5));if(d>0){wet+=d/8;b.addForceAtPoint({x:0,y:f*d,z:0},{x:p.x+c[0],y:p.y+c[1],z:p.z+c[2]},true);}}
    const k=vol*(.25+5.5*wet);b.addForce({x:-v.x*k,y:-v.y*k,z:-v.z*k},true);const kt=vol*(.03+.55*wet);b.addTorque({x:-w.x*kt,y:-w.y*kt,z:-w.z*kt},true);}
  world.step();}
for(let i=0;i<N;i++){spawn(i);for(let k=0;k<200;k++)step(FULL);} for(let k=0;k<2400;k++)step(FULL);
const keys=[];const snap=()=>keys.push(cubes.map(({b})=>{const p=b.translation(),q=b.rotation();return[p.x,p.y,p.z,q.x,q.y,q.z,q.w];}));
snap(); const SUB=34;
for(let k=1;k<=KEYS;k++){for(let j=0;j<SUB;j++)step(FULL+(B-.05-FULL)*((k-1+(j+1)/SUB)/KEYS));snap();}
// settle, folded into a few more keys
for(let k=0;k<6;k++){for(let j=0;j<40;j++)step(0);snap();}
// same hemisphere between keys so blending never takes the long way round
for(let k=1;k<keys.length;k++)keys[k].forEach((c,i)=>{const a=keys[k-1][i];if(a[3]*c[3]+a[4]*c[4]+a[5]*c[5]+a[6]*c[6]<0)for(let j=3;j<7;j++)c[j]*=-1;});
const top=k=>Math.max(...keys[k].map(c=>c[1])).toFixed(2),bot=k=>Math.min(...keys[k].map(c=>c[1])).toFixed(2);
let worst=0;keys.forEach(K=>K.forEach((c,i)=>{worst=Math.max(worst,Math.hypot(c[0],c[2]));}));
let jump=0;for(let k=1;k<keys.length;k++)keys[k].forEach((c,i)=>{jump=Math.max(jump,Math.hypot(c[0]-keys[k-1][i][0],c[1]-keys[k-1][i][1],c[2]-keys[k-1][i][2]));});
console.log('seed',process.argv[2],'full top/bot',top(0),bot(0),'mid',top(30),bot(30),'end',top(keys.length-1),bot(keys.length-1),'max r',worst.toFixed(2),'max jump',jump.toFixed(2));
const i16=new Int16Array(keys.flat(2).map(v=>Math.round(v*6000)));
writeFileSync('ice-'+process.argv[2]+'.json',JSON.stringify({n:N,keys:keys.length,sip:KEYS,s:cubes.map(c=>c.s.map(v=>+(v-IR).toFixed(3))),d:Buffer.from(i16.buffer).toString('base64')}));
