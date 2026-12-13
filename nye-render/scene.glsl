#version 300 es
precision highp float;
precision highp sampler3D;
/* A highball on a bar, ray traced. Each pixel follows a few rays through glass,
   drink and ice until they leave and see the dark room (or, at the end, the
   headline under the glass). Nothing here is allowed to be perfect: the ice is
   melted and cracked, the glass is sweating, the drink is cloudy. */
out vec4 frag;
uniform vec2 uRes;
uniform float uTan,uTime,uSeed,uCamZ,uPlaneZ,uPlaneH,uReveal,uFill,uInk,uLod,uTable;
uniform int uAA;
uniform vec3 uSurf;            /* drink: level, and how far it leans in x and z */
uniform vec3 uPos,uTN,uTP;     /* glass centre, table normal, table point */
uniform mat3 uG;               /* glass space to room space */
uniform vec3 uIceP[10];uniform vec4 uIceQ[10];uniform vec3 uIceS[10];
uniform sampler2D uText;uniform sampler3D uN;
/* motion pass: where is what this pixel shows going to be in the next frame? (2 = next frame) */
uniform float uMotion,uCamZ2;uniform vec3 uSurf2,uPos2,uTP2;uniform mat3 uG2;
uniform vec3 uIceP2[10];uniform vec4 uIceQ2[10];
int mObj=-1;vec3 mPt=vec3(0.);float mLev=0.;bool mSure=false;   /* 0-9 ice, 10 on the glass, 11 the bar, 12 the headline */

const float H=5.,B=.36,RO=1.,RI=.925,FULL=4.42,BIG=1e9,PI=3.14159265,IR=.10,SR=.088;
const int NI=10,OUTSIDE=0,GLASS=1,AIR=2,DRINK=3,ICE=4;
const float IOR[5]=float[5](1.,1.47,1.,1.335,1.25);
const vec3 S0=vec3(-.35,B,.70),SU=vec3(.22422,.97230,-.06705);   /* straw */

uint rs;
float rnd(){rs=rs*747796405u+2891336453u;uint w=((rs>>((rs>>28u)+4u))^rs)*277803737u;return float((w>>22u)^w)*2.3283064e-10;}
vec3 rv(){return vec3(rnd(),rnd(),rnd())-.5;}
float h1(vec2 p){p=fract(p*vec2(123.34,345.45));p+=dot(p,p+34.345);return fract(p.x*p.y);}
float n3(vec3 p){return textureLod(uN,p/32.,0.).r;}
float fbm(vec3 p){return n3(p)*.58+n3(p*2.07+5.2)*.28+n3(p*4.3+1.7)*.14;}
vec3 qr(vec4 q,vec3 v){return v+2.*cross(q.xyz,cross(q.xyz,v)+q.w*v);}
vec3 qi(vec4 q,vec3 v){return qr(vec4(-q.xyz,q.w),v);}
float surf(vec3 p){return uSurf.x+dot(uSurf.yz,p.xz);}

/* ------------------------------------------------ the room, out of focus -- */
vec3 bokeh(vec2 q,float cell,float seed){
  vec2 g=q/cell+seed*7.3,i=floor(g),f=fract(g)-.5;
  float a=h1(i+seed),b=h1(i*1.31+seed+4.7),e=h1(i.yx+seed*3.1);
  if(a>.38)return vec3(0.);
  f-=(vec2(b,e)-.5)*.3;
  float r=.15+.17*b,m=length(f);
  float disc=smoothstep(r,r*.66,m)*(.7+.3*smoothstep(r*.3,r*.9,m));
  vec3 c=e<.52?vec3(1.,.50,.20):e<.8?vec3(1.,.20,.30):vec3(1.,.78,.60);
  return c*disc*(.25+.75*b*b)*(.9+.1*sin(uTime*(.3+b)+a*40.));
}
vec3 room(vec3 w){
  float f=smoothstep(.02,.35,-w.z);
  vec2 q=w.xy/max(.12,-w.z);
  float n=n3(vec3(q*6.,1.5));
  vec3 c=vec3(.0026,.0011,.0019)*(.6+.8*n);
  c+=f*vec3(.040,.011,.010)*exp(-pow((q.y-.17)*6.5,2.))*(.35+n)*mix(1.,.30,uReveal);
  c+=f*vec3(.030,.003,.014)*exp(-dot(q,q)*22.)*(.6+.7*n);
  float band=exp(-pow((q.y-.175)*9.5,2.))+.03*smoothstep(.1,.2,q.y);
  c+=f*band*mix(1.,.25,uReveal)*(bokeh(q,.112,3.)*.50+bokeh(q*1.03+.03,.066,5.)*.40);
  return c;
}
/* big soft lights off to the sides and behind: never seen straight on */
const vec3 L1=vec3(-.760,.405,.507),L2=vec3(.905,.100,.412),L3=vec3(.262,.680,-.685),L4=vec3(-.830,.06,-.555);
vec3 lamps(vec3 w){
  float a=max(dot(w,L1),0.),b=max(dot(w,L2),0.),c=max(dot(w,L3),0.),d=max(dot(w,L4),0.);
  a*=a;b*=b;c*=c;d*=d;
  vec3 l=vec3(1.,.86,.74)*(.34*a*a+1.7*pow(a,11.));
  l+=vec3(1.,.36,.44)*(.22*b*b+.85*pow(b,8.));
  l+=vec3(1.,.66,.44)*(.25*c*c+1.1*pow(c,9.));
  l+=vec3(1.,.74,.74)*(.16*d*d+.65*pow(d,9.));
  l*=.55+.9*n3(w*3.1+4.);
  return (l+mix(vec3(.018,.009,.011),vec3(.060,.034,.034),w.y*.5+.5))*smoothstep(.95,.62,-w.z);
}
vec3 lambert(vec3 n){
  return vec3(1.,.86,.74)*.62*max(dot(n,L1),0.)+vec3(1.,.42,.50)*.34*max(dot(n,L2),0.)+vec3(1.,.66,.44)*.42*max(dot(n,L3),0.)+vec3(.055,.034,.038);
}
vec3 table(vec3 h,vec3 w,float dist){
  vec3 e=h-uTP;float x=e.x,z=dot(e,vec3(0.,-uTN.z,uTN.y)),r=length(vec2(x,z));
  float far=smoothstep(26.,12.,dist);
  float n=mix(.5,fbm(vec3(x*.9,z*2.6,3.)),far),wet=smoothstep(B,FULL,uSurf.x);
  vec3 c=vec3(.0105,.0060,.0062)*(.45+1.1*n);
  vec3 rf=reflect(w,uTN);float F=.035+.5*pow(1.-max(dot(-w,uTN),0.),5.);
  c+=F*(vec3(.46,.17,.09)*exp(-pow((rf.y-.14)*4.,2.))+vec3(.030,.014,.016))*(.5+n);
  float o=max(r-1.,0.);
  c+=vec3(1.,.15,.23)*wet*.20*exp(-o*1.35)*(.55+.8*n);
  /* light that came through the drink and landed on the bar */
  float lobe=pow(max(dot(vec2(x,z)/max(r,.01),vec2(.50,.866)),0.),5.);
  c+=mix(vec3(.10,.075,.07),vec3(1.,.25,.33)*.42,wet)*lobe*exp(-o*.75)*smoothstep(.0,.5,o)*(.3+1.3*n3(vec3(x*2.2,z*2.2,7.)));
  c*=mix(.22,1.,smoothstep(0.,.34,o+step(r,1.)));
  /* it has been sitting there sweating */
  float pud=smoothstep(.60,.64,n3(vec3(x*3.4,z*3.4,11.)))*smoothstep(1.75,1.08,r)*step(1.,r);
  c+=pud*(vec3(.020,.011,.012)+vec3(.060,.014,.022)*wet)*(.6+.9*n);
  if(r<1.)c=mix(vec3(.030,.018,.019),vec3(.62,.11,.17),wet)*(.5+.6*n);
  return c;
}

/* ------------------------------------------------------------- shapes -- */
float cylNear(vec3 o,vec3 d,float R){float a=dot(d.xz,d.xz),b=dot(o.xz,d.xz),h=b*b-a*(dot(o.xz,o.xz)-R*R);return(a<1e-9||h<0.)?BIG:(-b-sqrt(h))/a;}
float cylFar(vec3 o,vec3 d,float R){float a=dot(d.xz,d.xz),b=dot(o.xz,d.xz),h=b*b-a*(dot(o.xz,o.xz)-R*R);return(a<1e-9||h<0.)?BIG:(-b+sqrt(h))/a;}
float straw(vec3 o,vec3 d){
  vec3 c=o-S0;float cu=dot(c,SU),du=dot(d,SU);vec3 a=c-SU*cu,b=d-SU*du;
  float A=dot(b,b),K=dot(a,b),h=K*K-A*(dot(a,a)-SR*SR);if(h<0.||A<1e-9)return BIG;
  float t=(-K-sqrt(h))/A;return(t>1e-3&&cu+du*t>0.)?t:BIG;
}
vec3 strawLit(vec3 p){
  vec3 c=p-S0;float s=dot(c,SU);vec3 n=normalize(c-SU*s);
  vec3 a=normalize(cross(SU,vec3(0.,0.,1.))),b=cross(SU,a);
  float an=atan(dot(n,a),dot(n,b))/(2.*PI);
  float f=abs(fract(s*1.18+an)-.5);                                  /* one slow spiral */
  float fib=n3(vec3(an*30.,s*9.,2.))*.5+n3(vec3(an*9.,s*44.,6.))*.5;
  vec3 al=mix(vec3(.035,.026,.028),vec3(.80,.73,.66),smoothstep(.135,.160,f+(fib-.5)*.02));
  al*=.86+.28*fib;
  float stain=smoothstep(FULL+.12,FULL-.5,p.y+.25*(n3(p*5.)-.5));     /* paper drinks too */
  al*=mix(vec3(1.),vec3(.98,.60,.63),stain*.75);
  vec3 l=lambert(uG*n);
  if(p.y<surf(p))l=l*.55+vec3(.40,.17,.19);
  else if(p.y<H)l*=.82;
  return al*l*1.25;
}

/* ice: a rounded block that has been melting, with the dimple a tray leaves */
float iceL(int i,vec3 l){
  vec3 s=uIceS[i];float f=float(i)*1.93;
  l.xz*=1.+.16*sin(f*2.3)*l.y/(s.y+IR);l.x+=.10*sin(f)*l.y;
  vec3 q=abs(l)-s;
  float d=length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-IR;
  float k=length(l-vec3(.04*sin(f*3.),s.y+IR+.30,.05*cos(f*5.)))-.40;   /* dimple */
  float m=max(d,-k),w=max(.07-abs(d+k),0.);d=m+w*w*3.6;
  return d+.018*sin(l.x*6.1+f)*sin(l.y*5.3+f*1.3)+.018*sin(l.y*6.7-f)*sin(l.z*5.9+f*.7);
}
float iceD(int i,vec3 l){
  float f=float(i)*1.93;
  return iceL(i,l)+.0036*(sin(l.x*17.+f+2.3*sin(l.y*8.))+sin(l.y*15.+f*2.+2.*sin(l.z*7.))+sin(l.z*18.-f+2.1*sin(l.x*9.)));
}
vec3 iceN(int i,vec3 p){
  vec3 l=qi(uIceQ[i],p-uIceP[i]);vec2 e=vec2(.006,-.006);
  vec3 n=e.xyy*iceD(i,l+e.xyy)+e.yyx*iceD(i,l+e.yyx)+e.yxy*iceD(i,l+e.yxy)+e.xxx*iceD(i,l+e.xxx);
  return normalize(qr(uIceQ[i],n));
}
float iceIn(int i,vec3 o,vec3 d,float tm){
  vec3 lo=qi(uIceQ[i],o-uIceP[i]),ld=qi(uIceQ[i],d),s=uIceS[i]+IR+.05;
  vec3 m=1./ld,n=m*lo,k=abs(m)*s,t1=-n-k,t2=-n+k;
  float a=max(max(t1.x,t1.y),t1.z),b=min(min(t2.x,t2.y),t2.z);
  if(a>b||b<0.||a>tm)return BIG;
  float t=max(a,0.);
  for(int j=0;j<12;j++){float h=iceL(i,lo+ld*t);if(h<.0020)return t>.0015?t:BIG;t+=h*.90;if(t>b||t>tm)return BIG;}
  return BIG;
}

/* sweat on the outside of the glass. xy = how a bead tips the surface, z = bead, w = wiped clear */
vec4 dew(vec2 u,float seed){
  vec4 r=vec4(0.);
  for(int k=0;k<3;k++){
    float n=k==0?34.:k==1?66.:124.,cell=2.*PI/n;vec2 g=u/cell;
    float cx=floor(g.x);g.y+=h1(vec2(cx,float(k)+seed))*7.;
    vec2 id=vec2(mod(cx,n),floor(g.y)),f=fract(g)-.5;
    float a=h1(id+float(k)*17.3+seed),b=h1(id*1.7+float(k)*5.1+seed);
    if(a>(k==0?.15:k==1?.28:.40))continue;
    f-=(vec2(b,fract(a*37.))-.5)*.42;
    float R=.13+.27*fract(b*13.+a*7.);f.y*=f.y>0.?.72:1.05;
    f+=(vec2(n3(vec3(g*1.9,3.)),n3(vec3(g*1.9,9.)))-.5)*.14;
    float m=length(f)/R;
    if(m<1.){r.xy=f/R*(.55+.45*m*m);r.z=1.;return r;}
  }
  float n=26.,cell=2.*PI/n,cx=floor(u.x/cell),a=h1(vec2(mod(cx,n),seed+3.));
  if(a<.34){                                                             /* a bead that ran */
    float x=u.x-(cx+.5+.5*(fract(a*31.)-.5))*cell+.018*sin(u.y*4.+a*60.)+.008*sin(u.y*11.+a*20.),y0=.5+3.1*fract(a*97.);
    float wd=.017+.012*fract(a*53.);
    if(u.y>y0&&u.y<y0+2.6)r.w=smoothstep(wd*1.5,wd*.7,abs(x))*smoothstep(y0+2.6,y0+1.4,u.y);
    vec2 f=vec2(x,(u.y-y0)*.62)/(wd*1.75);float m=length(f);
    if(m<1.){r.xy=f*(.55+.45*m*m);r.z=1.;}
  }
  return r;
}
/* small bubbles: most cling, a few climb, each in its own time */
float fizz(vec2 u){
  float s=0.;
  for(int k=0;k<2;k++){
    float n=k==0?88.:146.,cell=2.*PI/n;vec2 g=u/cell;float cx=mod(floor(g.x),n);
    bool go=k==0&&h1(vec2(cx,4.))<.14;
    if(go)g.y-=uTime*(2.2+3.*h1(vec2(cx,8.)));
    float row=floor(g.y);vec2 f=vec2(fract(g.x),g.y-row)-.5;
    float a=h1(vec2(cx,row)+float(k)*9.);if(a>(go?.10:.085))continue;
    f-=(vec2(h1(vec2(row,cx)),a*9.)-.5)*.5;if(go)f.x+=.12*sin(uTime*2.+cx+row);
    float r=.10+.22*h1(vec2(row*1.3,cx)),m=length(f)/r;
    s+=smoothstep(1.,.8,m)*(.10+.55*smoothstep(.45,.95,m)*smoothstep(-.4,.8,f.y/r-f.x/r*.5))+.7*smoothstep(.34,0.,length(f/r-vec2(-.3,.35)));
  }
  return s;
}
vec3 pinkAt(float y){
  float k=clamp((y-B)/4.1,0.,1.);
  return mix(vec3(1.10,.085,.285),vec3(1.16,.345,.495),smoothstep(0.,1.,k));
}

/* what a ray sees once it is out in the open */
vec3 leave(vec3 o,vec3 d,bool through,float lampAmt){
  vec3 w=uG*d,ow=uG*(o-vec3(0.,H*.5,0.))+uPos;
  vec3 c=room(w)+lamps(w)*lampAmt*mix(vec3(1.),vec3(.80,.50,.62),uReveal);
  if(uTable>0.){
    float k=dot(w,uTN);
    if(k<-1e-3){float t=dot(uTP-ow,uTN)/k;if(t>-.02){vec3 h=ow+w*t;float dist=uCamZ-h.z;
      c=mix(c,table(h,w,dist),uTable*smoothstep(44.,20.,dist));}}
  }
  if(uReveal>0.&&through&&w.z<-.05){
    vec2 q=(ow+w*((uPlaneZ-ow.z)/w.z)).xy/uPlaneH;
    vec2 uv=vec2(q.x*uRes.y/uRes.x,q.y)*.5+.5;
    if(uv.x>0.&&uv.x<1.&&uv.y>0.&&uv.y<1.)c=mix(c,vec3(3.5,1.88,1.64),textureLod(uText,uv,uLod).a*uReveal*uInk);
  }
  return c;
}

void note(int obj,vec3 p,float lev,bool sure){if(uMotion>.5&&!mSure){mObj=obj;mPt=p;mLev=lev;mSure=sure;}}
void noteOut(vec3 o,vec3 d,bool through){
  if(uMotion<.5||mSure)return;
  vec3 w=uG*d,ow=uG*(o-vec3(0.,H*.5,0.))+uPos;
  if(uReveal>.02&&through&&w.z<-.05&&(mObj<0||mPt.y<B+.05)){
    vec3 h=ow+w*((uPlaneZ-ow.z)/w.z);vec2 uv=vec2(h.x/uPlaneH*uRes.y/uRes.x,h.y/uPlaneH)*.5+.5;
    if(uv.x>0.&&uv.x<1.&&uv.y>0.&&uv.y<1.&&textureLod(uText,uv,6.).a>.004)note(12,h,0.,true);
    return;
  }
  if(mObj<0&&uTable>0.){float k=dot(w,uTN);if(k<-1e-3){float t=dot(uTP-ow,uTN)/k;if(t>-.02)note(11,ow+w*t,0.,true);}}
}
vec3 trace(vec3 o,vec3 d){
  vec3 col=vec3(0.),thr=vec3(1.);
  int m=OUTSIDE,inIce=-1;bool through=false;
  if(o.y<H&&dot(o.xz,o.xz)<RI*RI){through=true;if(o.y>B)m=o.y<surf(o)?DRINK:AIR;else o.y=min(o.y,-.002);}
  for(int it=0;it<13;it++){
    float t=BIG,s;vec3 n=vec3(0.),p;int to=-1,hit=-1;bool bend=true,onStraw=false;
    if(m==OUTSIDE){
      s=cylNear(o,d,RO);float y=o.y+d.y*s;
      if(s>1e-4&&s<BIG&&y>0.&&y<H){t=s;to=GLASS;p=o+d*s;n=vec3(p.x,0.,p.z);float e=smoothstep(.17,0.,y);n.y-=e*e*1.5;n=normalize(n);}
      if(d.y<0.&&o.y>H){s=(H-o.y)/d.y;vec2 q=o.xz+d.xz*s;float r=length(q);
        if(r<RO&&s<t){t=s;if(r<RI){to=AIR;bend=false;}else{to=GLASS;float k=((r-RI)/(RO-RI)*2.-1.)*.9;n=vec3(q.x/r*k,sqrt(1.-k*k),q.y/r*k);}}}
      if(d.y>0.&&o.y<0.){s=-o.y/d.y;vec2 q=o.xz+d.xz*s;if(dot(q,q)<RO*RO&&s<t){t=s;to=GLASS;n=vec3(0.,-1.,0.);}}
    }else if(m==GLASS){
      s=cylFar(o,d,RO);if(s>1e-4){t=s;to=OUTSIDE;p=o+d*s;n=vec3(p.x,0.,p.z);}
      if(d.y>0.){s=(H-o.y)/d.y;if(s<t){t=s;to=OUTSIDE;vec2 q=o.xz+d.xz*s;float r=length(q),k=clamp((r-RI)/(RO-RI)*2.-1.,-1.,1.)*.9;n=vec3(q.x/r*k,sqrt(1.-k*k),q.y/r*k);}}
      else{s=-o.y/d.y;if(s<t){t=s;to=OUTSIDE;n=vec3(0.,-1.,0.);}}
      s=cylNear(o,d,RI);if(s>1e-4&&s<t){float y=o.y+d.y*s;if(y>B&&y<H){t=s;p=o+d*s;n=vec3(p.x,0.,p.z);to=y<surf(p)?DRINK:AIR;}}
      if(d.y>0.&&o.y<B){s=(B-o.y)/d.y;p=o+d*s;if(s>1e-4&&s<t&&dot(p.xz,p.xz)<RI*RI){t=s;n=vec3(0.,1.,0.);to=B<uSurf.x-.004?DRINK:AIR;}}
      n=normalize(n);
    }else if(m==ICE){
      vec3 lo=qi(uIceQ[inIce],o-uIceP[inIce]),ld=qi(uIceQ[inIce],d);
      t=.004;for(int j=0;j<10;j++){float h=-iceL(inIce,lo+ld*t);if(h<.0018)break;t+=h*.94;}
      p=o+d*t;n=iceN(inIce,p);to=p.y<surf(p)?DRINK:AIR;hit=inIce;
    }else{
      s=cylFar(o,d,RI);if(s>1e-4){t=s;to=GLASS;p=o+d*s;n=normalize(vec3(p.x,0.,p.z));}
      if(d.y<0.){s=(B-o.y)/d.y;if(s<t){t=max(s,0.);to=GLASS;n=vec3(0.,1.,0.);}}
      else{s=(H-o.y)/d.y;if(s<t){t=max(s,0.);to=OUTSIDE;bend=false;}}
      if(uSurf.x>B+.004){
        float k=d.y-dot(uSurf.yz,d.xz);s=(surf(o)-o.y)/k;
        if(s>1e-4&&s<t&&(m==AIR?k<0.:k>0.)){t=s;to=m==AIR?DRINK:AIR;bend=true;
          p=o+d*s;float r=length(p.xz);
          vec2 w=-uSurf.yz+(vec2(n3(vec3(p.xz*2.6,uTime*.22)),n3(vec3(p.zx*2.6+9.,uTime*.22)))-.5)*.10;
          w-=p.xz/max(r,.01)*smoothstep(RI-.13,RI,r)*.8;n=normalize(vec3(w.x,1.,w.y));}
      }
      for(int i=0;i<NI;i++){
        vec3 c=uIceP[i]-o;float b=dot(c,d),q=length(uIceS[i])+IR+.05;
        if(dot(c,c)-b*b>q*q||b<-q||b-q>t)continue;
        s=iceIn(i,o,d,t);if(s<t){t=s;to=ICE;hit=i;bend=true;}
      }
      if(to==ICE)n=iceN(hit,o+d*t);
    }
    if(m==OUTSIDE||m==AIR||m==DRINK){s=straw(o,d);if(s<t){t=s;onStraw=true;}}
    if(m==OUTSIDE&&to<0&&!onStraw){noteOut(o,d,through);col+=thr*leave(o,d,through,it>0?mix(.72,.34,uReveal):0.);return col;}
    if(t>=BIG)break;
    p=o+d*t;

    /* what happened along the way */
    if(m==DRINK){
      vec3 q=o+d*t*rnd();float sy=surf(q);
      float cl=fbm(q*vec3(1.5,.75,1.5)+vec3(0.,uTime*.035,uTime*.02));
      float a=1.-exp(-(.16+.95*cl*cl*1.5)*t);
      float side=.62+.30*smoothstep(.9,-.9,(uG*q).x)+.22*smoothstep(sy-2.2,sy,q.y);
      vec3 e=pinkAt(q.y)*side;
      e+=vec3(.55,.42,.42)*smoothstep(.80,.90,n3(q*17.))*.5;           /* pulp and tiny bubbles */
      col+=thr*a*e*.86;
      thr*=exp(-vec3(.06,.84,.50)*t);
    }else if(m==ICE){
      vec3 lo=qi(uIceQ[inIce],o-uIceP[inIce]),ld=qi(uIceQ[inIce],d);float f=float(inIce)*2.7;
      bool wet=p.y<surf(p);
      vec3 lit=wet?vec3(.95,.50,.53):vec3(.50,.465,.47);
      /* cloudy heart, with the trapped air drawn out in threads */
      for(int k=0;k<2;k++){
        vec3 q=lo+ld*t*((float(k)+rnd())*.5);vec3 z=q/(uIceS[inIce]+IR);
        float core=exp(-dot(z,z)*3.2);
        float a=core*(smoothstep(.34,.80,fbm(q*6.+f))*1.25+smoothstep(.72,.82,n3(q*vec3(34.,8.,34.)+f))*3.2);
        a=1.-exp(-a*t*.5);col+=thr*a*lit*(.55+.45*core);thr*=1.-a;
      }
      /* cracks: thin curved sheets that catch the light */
      for(int k=0;k<2;k++){
        vec3 cn=normalize(vec3(h1(vec2(f,float(k)))-.5,h1(vec2(f+3.,float(k)))-.5,h1(vec2(f+7.,float(k)))-.5));
        float c0=(h1(vec2(f+11.,float(k)))-.5)*.34,dn=dot(cn,ld);if(abs(dn)<.03)continue;
        float tc=(c0-dot(cn,lo))/dn;vec3 q=lo+ld*tc;tc+=(.05*sin(q.x*7.+f)+.05*sin(q.z*6.-f))/dn;
        if(tc<0.||tc>t)continue;q=lo+ld*tc;
        float a=smoothstep(.50,.58,n3(q*3.4+f*1.3))*(.25+.75*smoothstep(.3,.75,n3(q*vec3(26.,7.,15.)+f)));
        a*=.30*min(1.,.35/abs(dn));col+=thr*a*lit*1.15;thr*=1.-a;
      }
      thr*=exp(-vec3(.10,.09,.085)*t);
    }else if(m==GLASS){
      float my=o.y+d.y*t*.5,wb=smoothstep(B-.05,B+.6,uSurf.x);
      if(my<B)col+=thr*(1.-exp(-.40*t))*mix(vec3(.030,.020,.022),vec3(.60,.075,.16),wb)*smoothstep(-.1,B,my);
      thr*=exp(-vec3(.13,.13,.12)*t);
    }
    if(onStraw){note(10,p,0.,true);col+=thr*strawLit(p);return col;}
    if(to<0)break;
    if(uMotion>.5&&!mSure){
      if(to==ICE)note(hit,qi(uIceQ[hit],p-uIceP[hit]),0.,true);
      else if(m==AIR&&to==DRINK)note(10,p,1.,true);                      /* the top of the drink sinks */
      else if(mObj<0||m==AIR)note(10,p,1.-smoothstep(.05,.16,abs(p.y-surf(p))),false);
    }

    /* the wall between the drink and the glass */
    bool wall=abs(n.y)<.5;
    if(wall&&(m==GLASS||to==GLASS)&&m!=OUTSIDE&&to!=OUTSIDE){
      vec2 u=vec2(atan(p.x,p.z)+PI,p.y);float sy=surf(p);
      if(p.y<sy){
        col+=thr*vec3(1.,.62,.64)*fizz(u)*.34;
        col+=thr*vec3(1.,.52,.54)*smoothstep(.055,.0,sy-p.y)*(.12+.5*n3(vec3(u.x*13.,sy*3.,4.)));
      }else if(p.y<FULL+.10){
        /* where the drink used to be: a thin film that runs, and a few beads */
        float legs=smoothstep(.36,.74,n3(vec3(u.x*5.5,u.y*.55,2.))*.7+n3(vec3(u.x*13.,u.y*1.1,8.))*.3);
        float film=smoothstep(FULL+.10,FULL-.02,p.y+.10*n3(vec3(u.x*4.,0.,5.)))*(.16+.84*legs)*(.28+.72*exp(-(p.y-sy)*.55));
        film=max(film,.8*smoothstep(.05,.0,abs(p.y-FULL+.03*n3(vec3(u.x*9.,1.,3.)))-.012));
        thr*=mix(vec3(1.),vec3(.98,.62,.66),film*.62);
        col+=thr*vec3(1.,.22,.28)*film*.050;
        vec4 b=dew(u*1.35+vec2(0.,20.),40.);
        if(b.z>0.&&uMotion<.5&&uReveal<.5&&b.x*b.x+b.y*b.y<.9){vec3 T=normalize(vec3(p.z,0.,-p.x));n=normalize(n+(T*b.x+vec3(0.,b.y,0.))*.5);thr*=vec3(1.,.82,.84);}
      }
    }
    if(m==AIR&&to==GLASS&&p.y<B+.01){
      float r=length(p.xz),st=smoothstep(.30,.80,r+.5*(n3(vec3(p.xz*2.4,21.))-.5))*(.55+.6*n3(vec3(p.xz*6.,4.)));
      thr*=mix(vec3(1.),vec3(1.,.42,.56),st*.8);col+=thr*vec3(1.,.13,.27)*st*.10;
    }
    if(!bend){o=p+d*1e-3;m=to;continue;}

    /* sweat on the outside */
    float rough=0.;
    if(wall&&m==OUTSIDE){
      vec2 u=vec2(atan(p.x,p.z)+PI,p.y);
      float cold=smoothstep(FULL+.25,FULL-.75,p.y+.5*(n3(vec3(u*1.6,6.))-.5))*smoothstep(.02,.3,p.y);
      vec4 b=dew(u,1.);float keep=step(h1(floor(u*9.)),cold*1.15*(1.-.92*uReveal));
      if(uMotion>.5){if(b.z*keep>0.)note(13,p,0.,true);keep=0.;}              /* a bead stays on the glass, whatever moves behind it */
      if(b.z*keep>0.){vec3 T=normalize(vec3(p.z,0.,-p.x));n=normalize(n+(T*b.x+vec3(0.,b.y,0.))*.66);col+=thr*vec3(.9,.75,.72)*.10*smoothstep(.35,.0,length(b.xy-vec2(-.35,.45)));}
      else{
        float fog=cold*(1.-b.w)*(.45+.75*n3(vec3(u*2.3,12.)));rough=.060*fog;
        float lv=smoothstep(.25,-.25,p.y-surf(p));
        col+=thr*fog*(vec3(.020,.015,.015)+vec3(.085,.034,.036)*lv)*(.7+.6*n3(vec3(u*14.,2.)));
      }
      /* fingerprints and wiped patches above the cold line */
      rough=max(rough,.022*smoothstep(.52,.72,fbm(vec3(u*1.3,17.))));
    }else if(wall&&to==OUTSIDE)rough=.03*smoothstep(FULL+.2,FULL-.7,p.y);
    if(to==ICE||m==ICE)rough=.030;
    if(rough>0.&&uMotion<.5)n=normalize(n+rv()*rough);

    if(p.y>H-.05&&(m==OUTSIDE||to==OUTSIDE))col+=thr*vec3(.85,.62,.58)*.11*smoothstep(H-.05,H-.015,p.y);
    if(dot(n,d)>0.)n=-n;
    float n1=IOR[m],n2=IOR[to];
    vec3 rd=refract(d,n,n1/n2),rf=reflect(d,n);
    if(dot(rd,rd)<.5){
      /* light that rattles around inside picks up the room as it goes */
      float lk=m==ICE?.13:.10;vec3 a=m==ICE?(p.y<surf(p)?vec3(.60,.20,.23):vec3(.20,.165,.165)):lamps(uG*rf)*.6;
      col+=thr*lk*a;thr*=1.-lk;d=rf;o=p+n*2e-3;continue;
    }
    float c0=n1>n2?abs(dot(rd,n)):abs(dot(d,n)),r0=(n1-n2)/(n1+n2);r0*=r0;
    float F=r0+(1.-r0)*pow(1.-c0,5.);
    if(m==OUTSIDE||m==AIR||to==AIR||to==OUTSIDE)col+=thr*F*lamps(uG*rf)*(m==OUTSIDE?1.:m==AIR&&to==GLASS?.45:.8);
    thr*=1.-F;
    if(to==ICE)inIce=hit;
    d=rd;o=p-n*2e-3;m=to;through=true;
    if(max(thr.r,max(thr.g,thr.b))<.015)break;
  }
  return col;
}

vec2 project(vec3 r,float z){return r.xy/max(.05,z-r.z)/uTan*.5*uRes.y;}
void motion(){
  vec3 o=(vec3(0.,0.,uCamZ)-uPos)*uG+vec3(0.,H*.5,0.);
  trace(o,normalize(vec3((gl_FragCoord.xy*2.-uRes)/uRes.y*uTan,-1.))*uG);
  vec2 v=vec2(0.);
  if(mObj>=0){
    vec3 c=vec3(0.,H*.5,0.),a,b;
    if(mObj<NI){a=uG*(qr(uIceQ[mObj],mPt)+uIceP[mObj]-c)+uPos;b=uG2*(qr(uIceQ2[mObj],mPt)+uIceP2[mObj]-c)+uPos2;}
    else if(mObj==10||mObj==13){a=uG*(mPt-c)+uPos;vec3 q=mPt;q.y+=mLev*(uSurf2.x-uSurf.x+dot(uSurf2.yz-uSurf.yz,q.xz));b=uG2*(q-c)+uPos2;}
    else{a=mPt;b=a+(mObj==11?uTP2-uTP:vec3(0.));}
    v=project(b,uCamZ2)-project(a,uCamZ);
  }
  frag=vec4(v/uRes.y,float(mObj),1.);                                    /* as a share of the frame height, y up */
}
void main(){
  if(uMotion>.5){rs=1u;motion();return;}
  rs=uint(gl_FragCoord.x)*1973u+uint(gl_FragCoord.y)*9277u+uint(uSeed)*26699u|1u;rnd();rnd();
  vec3 o=(vec3(0.,0.,uCamZ)-uPos)*uG+vec3(0.,H*.5,0.),c=vec3(0.);
  if(uFill<1.){
    for(int k=0;k<uAA;k++){
      vec2 j=(vec2(rnd(),rnd())-.5)*1.1;
      vec2 s=((gl_FragCoord.xy+j)*2.-uRes)/uRes.y;
      c+=1.-exp(-max(trace(o,normalize(vec3(s*uTan,-1.))*uG),0.)*1.3);
    }
    c=pow(c/float(uAA),vec3(.68));
  }
  if(uFill>0.){
    /* a yes: the drink comes back up the screen */
    vec2 q=gl_FragCoord.xy/uRes.y;float asp=uRes.x/uRes.y,mov=uFill*(1.-uFill)*4.;
    float lean=(q.x/asp-.5)*.10*sin(uFill*9.)*mov;
    float top=uFill*1.14-.05+lean+.010*mov*(n3(vec3(q.x*9.,uTime*1.2,3.))-.5);
    float a=smoothstep(top+.0016,top-.0016,q.y);
    float cl=fbm(vec3(q*vec2(3.2,2.2),uTime*.05));
    vec3 k=mix(vec3(.86,.22,.36),vec3(.99,.56,.62),smoothstep(0.,1.,q.y+(cl-.5)*.5));
    k+=vec3(.12,.14,.13)*smoothstep(.022,0.,top-q.y);
    for(int i=0;i<2;i++){
      float cell=.042+.05*float(i);vec2 g=q/cell;float cx=floor(g.x);
      g.y-=uTime*(.25+.45*h1(vec2(cx,float(i))));vec2 id=floor(g),f=fract(g)-.5;
      float b=h1(id+float(i)*3.);if(b>.10)continue;
      f-=(vec2(h1(id.yx),b*9.)-.5)*.5;float r=.04+b*1.1,m=length(f);
      k+=vec3(.16,.18,.17)*smoothstep(r,r*.8,m)*(.15+.85*smoothstep(r*.4,r,m)*smoothstep(-.6,.8,f.y/r));
    }
    c=mix(c,k,a);
  }
  frag=vec4(c,1.);
}
