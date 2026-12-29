const scene=document.querySelector('#scene'), c=scene.getContext('2d');
const vista=new Image();vista.src='assets/alpine.png';
let W,H,scale,baseScale,dpr,camY,camX,particles=[];
const rand=n=>{const v=Math.sin(n*127.1+1.37)*43758.5453;return v-Math.floor(v)};
function resize(){
  W=innerWidth;H=innerHeight;dpr=Math.min(devicePixelRatio||1,2);
  baseScale=scale=Math.min(H/8.7,Math.max(W/20,Math.min(W/12,H/19)));
  scene.width=W*dpr;scene.height=H*dpr;
}
addEventListener('resize',resize);resize();
function line(color,w,...pts){
  c.strokeStyle=color;c.lineWidth=w;c.beginPath();c.moveTo(...pts[0]);
  for(let i=1;i<pts.length;i++)c.lineTo(...pts[i]);c.stroke();
}
function poly(color,...pts){
  c.fillStyle=color;c.beginPath();c.moveTo(...pts[0]);
  for(let i=1;i<pts.length;i++)c.lineTo(...pts[i]);c.fill();
}
function circle(x,y,r,color,w=0){
  c.beginPath();c.arc(x,y,r,0,TAU);
  if(w){c.lineWidth=w;c.strokeStyle=color;c.stroke()}else{c.fillStyle=color;c.fill()}
}
// Cache the pine silhouettes so dense forests only cost one blit per tree.
const firCache=new Map();
function fir(x,y,h,n){
  const seed=Math.abs(n)%7, key=c.fillStyle+seed;
  let sprite=firCache.get(key);
  if(!sprite){
    sprite=document.createElement('canvas');sprite.width=260;sprite.height=640;
    const pen=sprite.getContext('2d');
    pen.fillStyle=c.fillStyle;pen.translate(130,0);
    pen.beginPath();pen.moveTo(0,0);pen.lineTo(-6,640);pen.lineTo(6,640);pen.fill();
    for(let i=0;i<47;i++){
      const level=8+i*11.1;
      for(const sign of [-1,1]){
        const k=i*173+sign*13+seed*59;
        const length=(9+106*Math.pow(i/46,.85))*(.4+rand(k)*.66);
        const sag=24+rand(k+1)*28;
        pen.beginPath();pen.moveTo(0,level-7);
        for(let j=1;j<=12;j++){
          const u=j/12,tx=sign*length*u,ty=level+sag*Math.pow(u,.65);
          pen.lineTo(tx,ty-rand(k+j)*10);
          pen.lineTo(tx+sign*rand(k-j)*7,ty+rand(k+j*9)*12);
        }
        for(let j=12;j>=1;j--){
          const u=j/12,tx=sign*length*u,ty=level+sag*Math.pow(u,.65)+9;
          pen.lineTo(tx+sign*6,ty+rand(k+j*3)*19);
          pen.lineTo(tx,ty-5);
        }
        pen.lineTo(0,level+21);pen.fill();
      }
    }
    firCache.set(key,sprite);
  }
  c.drawImage(sprite,x-h*130/640,y-h,h*260/640,h);
}
function horizon(b){
  if(vista.naturalWidth){
    const w=Math.max(W*1.22,H*1.94),h=w*vista.naturalHeight/vista.naturalWidth;
    const progress=b.x/b.track.length;
    const offset=(W-w)*(.47+progress*.41);
    c.drawImage(vista,offset,Math.min(0,H*.3-h*.33),w,h);
  }
  if(b.track===tracks[1]){c.fillStyle='#91bee657';c.fillRect(0,0,W,H)}
  if(b.track===tracks[2]){c.fillStyle='#f7663833';c.fillRect(0,0,W,H)}
  for(let layer=0;layer<3;layer++){
    const gap=H*[.026,.049,.088][layer],x=b.x*baseScale*[.048,.135,.32][layer];
    const level=[.57,.68,.87][layer]*H;
    const baseline=i=>level+H*(.044*Math.sin(i*gap/H*5)+.048*Math.cos(i*gap/H*2.7+layer*4));
    c.fillStyle=['#668a90','#426d75','#244d56'][layer];
    c.beginPath();c.moveTo(0,H);
    for(let i=Math.floor(x/gap)-3;i<(x+W)/gap+4;i++)c.lineTo(i*gap-x,baseline(i)-gap*.6);
    c.lineTo(W,H);c.fill();
    for(let i=Math.floor(x/gap)-3;i<(x+W)/gap+4;i++){
      const height=(1.8+3.25*rand(i+48*layer))*gap;
      fir(i*gap-x,baseline(i)+.45*gap,height,i);
    }
  }
}
function scenery(track,lo,hi){
  for(let n=Math.floor(lo/3)-2;n<hi/3+2;n++){
    const x=n*3+rand(n)*2, y=terrain(track,x);
    if((n%9===0||rand(n+60)>.74) && Math.abs(x)>2){
      c.fillStyle=n%2?'#18373c':'#15323a';fir(x,y+.35,3.8+rand(n+222)*5,n);
    }
    for(let j=0;j<4;j++){
      const a=x+j*.47,r=.09+rand(n+j)*.28,h=terrain(track,a);
      poly('#1a3935',[a-r,h+.17],[a-.8*r,h-.39*r],[a-.16*r,h-r],[a+.25*r,h-r*.6],[a+r,h+.17]);
    }
  }
}
function gate(track,x,finish){
  c.save();c.translate(x,terrain(track,x));
  const col=finish?'#ff6123':'#12252a';
  line('#17232b',.057,[0,0],[0,-2.8]);
  poly(col,[0,-2.82],[1.75,-2.82],[1.61,-2.34],[0,-2.34]);
  c.fillStyle='#fffaed';c.font='italic 800 26px Arial';c.scale(.01,.01);
  c.fillText(finish?'FINISH':'START',16,-248);
  for(let i=0;i<4;i++)for(let j=0;j<4;j++)if((i+j)%2===0)c.fillRect(118+i*10,-278+j*10,10,10);
  c.restore();
}
function obstacle(track,x){
  const y=terrain(track,x);
  c.save();c.translate(x,y);c.rotate(Math.atan(gradeAt(track,x)));
  poly('#472f24',[-.52,-.13],[.02,-.38],[.35,.01],[-.38,.06]);
  circle(.04,-.163,.208,'#42251d');circle(.04,-.163,.157,'#ffba63');circle(.04,-.163,.095,'#a54a24',.022);
  circle(.04,-.163,.038,'#b15d31');
  c.restore();
  c.save();c.translate(x,y-1.1);
  const size=Math.max(1,48/scale);c.scale(size,size);
  poly('#ff6a20',[-.24,-.35],[.24,-.35],[0,-.09]);
  line('#18242a',.045,[-.115,-.275],[0,-.16],[.115,-.275]);c.restore();
}
function trail(b,lo,hi){
  const t=b.track;
  scenery(t,lo,hi);gate(t,0,false);gate(t,t.length,true);
  for(const p of t.logs)if(p>lo-1&&p<hi+1)obstacle(t,p);
  for(const p of t.ramps)if(p>lo&&p<hi+6){
    const x=p-4,y=terrain(t,x);
    line('#18282a',.054,[x,y],[x,y-1.05]);
    poly('#fc631d',[x-.39,y-1.22],[x+.39,y-1.22],[x+.39,y-.85],[x-.39,y-.85]);
    for(let j=-.22;j<.3;j+=.2)line('#102328',.055,[x+j-.06,y-1.14],[x+j+.05,y-1.04],[x+j-.06,y-.94]);
  }
  const path=new Path2D();path.moveTo(lo,terrain(t,lo));
  for(let i=Math.ceil(lo*10);i<=Math.ceil(hi*10);i++)path.lineTo(i/10,terrain(t,i/10));
  path.lineTo(hi+1,camY+H/scale+5);path.lineTo(lo,camY+H/scale+5);path.closePath();
  c.fillStyle='#11232a';c.fill(path);
  c.save();c.clip(path);
  for(const [w,col] of [[1.42,'#382d28'],[.81,'#78462e'],[.41,'#bd6b38'],[.17,'#f3a558']]){
    c.lineWidth=w;c.strokeStyle=col;c.stroke(path);
  }
  for(let n=Math.floor(lo*5)-4;n<hi*5+4;n++){
    const x=n/5,y=terrain(t,x);
    const r=rand(n),a=rand(n+9);
    const h=y+.24+a*.65;
    const width=.35+r*.59,depth=.44+rand(n*11)*1.37;
    poly(n%3?'#322c27':'#513729',[x,h],[x+width*.66,h-.06],[x+width,h+.37],[x-.16,h+.82]);
    poly(n%3?'#102027':'#192a2f',[x-.1,h+.22],[x+width*.56,h+.04],[x+width,h+.26],[x+width*.7,h+depth],[x-.48,h+depth*.78]);
    poly('#0c1b2199',[x+width*.56,h+.04],[x+width,h+.26],[x+.24,h+depth*.9],[x+.05,h+.45]);
    for(let j=0;j<4;j++){
      const dx=rand(n*4+j)*.36,dy=rand(n*7+j)*1.22;
      circle(x+dx,h+dy,.01+rand(n*33+j)*.046,j%2?'#93634757':'#050e1555');
    }
    if(r>.34)line(n%3?'#80452f':'#f7c277',.015+r*.023,[x,y+.08+a*.16],[x+.13*r,y+.06+a*.18]);
  }
  c.restore();
}
const ink='#0b151d',red='#ff5415';
function drawWheel(x,spin){
  c.save();c.translate(x,0);c.rotate(spin);
  for(let i=0;i<20;i++){
    c.rotate(TAU/20);line('#1e2a2baf',.006,[.025,.03],[0,.324]);
    line(ink,.022,[0,.35],[.03,.35]);
  }
  circle(0,0,.33,ink,.061);circle(0,0,.298,'#71808a',.009);
  circle(0,0,.09,'#bec4ba',.02);circle(0,0,.042,ink);
  for(let i=0;i<2;i++){
    c.beginPath();c.arc(0,0,.325,.18,.47);c.strokeStyle='#ffad56';c.lineWidth=.013;c.stroke();c.rotate(Math.PI);
  }
  c.restore();
}
function drawBike(b){
  const q=b.squash,shift=b.lean*.12;
  c.save();c.translate(b.x,b.y);c.rotate(b.angle);
  if(b.stun>0){c.rotate(-.4);c.globalAlpha=.57+Math.cos(b.stun*20)*.3}
  const seat=[-.215,-.46+q*.5],crank=[-.09,.015],top=[.36,-.48+q*.5],hands=[.375,-.588+q*.55];
  const hip=[-.235+shift,-.58+q+.023*Math.cos(b.pedal*2)],shoulder=[.126+shift,-.96+q+.06*b.lean];
  const foot=s=>[crank[0]+s*.15*Math.cos(b.pedal),s*.15*Math.sin(b.pedal)-.025];
  function leg(s){
    const f=foot(s),knee=[.086+f[0]*.31+shift*.5,-.326+f[1]*.54+q*.48-.053*s*Math.cos(b.pedal)];
    line(ink,.132,hip,knee);line(s===1?'#283038':ink,.105,knee,f);
    line('#101921',.076,[f[0]-.04,f[1]],[f[0]+.115,f[1]+.01]);
    if(s===1){
      line('#424246',.033,[hip[0]+.015,hip[1]-.048],[knee[0]+.04,knee[1]-.05]);
      circle(...knee,.075,ink);line('#fe762d',.019,[f[0]-.055,f[1]+.027],[f[0]+.116,f[1]+.039]);
    }
  }
  leg(-1);
  drawWheel(-axle,b.travel/radius);drawWheel(axle,b.travel/radius);
  line(ink,.033,seat,crank);line(ink,.053,[-.32,seat[1]],[-.135,seat[1]]);
  line(ink,.01,[-axle,-.04],[-.09,-.066]);line(ink,.011,[-axle,.04],[-.09,.098]);
  line('#c43c16',.043,[-axle,0],[-.18,-.251],top);
  line(red,.046,[-axle,0],crank,[-.197,-.36+q*.48],top);
  line(ink,.061,[axle,0],top,hands);line('#ffc040',.037,[.495,-.218+q*.22],top);
  line(ink,.026,[-.13,-.12],[.04,-.329]);line('#e4e2cb',.052,[-.116,-.14],[-.01,-.277]);
  line(red,.071,crank,[.395,top[1]+.09],top);line('#ffaf49',.014,[.078,-.155],[.31,top[1]+.102]);
  circle(...crank,.084,ink);circle(...crank,.048,'#596269',.011);
  line(ink,.036,crank,foot(1));leg(1);
  line('#be3113',.105,shoulder,[.35,shoulder[1]+.086],hands);
  line('#9b2b15',.235,hip,shoulder);
  line(red,.185,[hip[0]-.02,hip[1]-.033],shoulder);
  line('#ffb13f',.019,[hip[0]-.072,hip[1]-.119],[shoulder[0]-.061,shoulder[1]-.089]);
  line(ink,.124,[hip[0]-.064,hip[1]-.184],[shoulder[0]-.139,shoulder[1]-.083]);
  line('#2e393a',.059,[hip[0]-.086,hip[1]-.215],[shoulder[0]-.159,shoulder[1]-.089]);
  const elbow=[.12+shift*.58,-.71+q];
  line('#b23116',.124,shoulder,elbow,hands);line(red,.094,shoulder,elbow,hands);
  line(ink,.063,[elbow[0],elbow[1]-.053],elbow,[elbow[0]+.054,elbow[1]+.031]);
  circle(...hands,.062,ink);
  c.translate(shoulder[0]+.123,shoulder[1]-.127);
  c.rotate(-b.angle*.6+.13);
  circle(0,0,.159,ink);
  poly(ink,[0,-.056],[.16,-.032],[.196,.128],[.059,.168],[-.06,.097]);
  poly(red,[-.152,.017],[-.154,-.081],[-.067,-.157],[.06,-.164],[.151,-.101],[.242,-.074],[.103,-.054],[-.015,-.083],[-.07,.003]);
  line('#ffb13f',.014,[-.145,-.085],[-.06,-.158],[.06,-.164],[.175,-.085]);
  poly('#ffa82d',[.059,-.038],[.168,-.026],[.129,.055],[.058,.028]);
  line('#eee0b3',.012,[.092,-.02],[.147,-.018]);
  line(red,.018,[.169,.091],[.143,.114],[.055,.101]);c.restore();
}
function render(b,dt){
  const t=b.track;
  const airHeight=Math.max(0,terrain(t,b.x)-radius-b.y);
  const desired=Math.min(baseScale,H/(6.2+airHeight*1.38));
  scale=dt?scale+(desired-scale)*(1-Math.exp(-dt*6)):desired;
  camX=b.x-W/scale*(W>H?.266:.222);
  const ground=terrain(t,b.x);
  const target=ground+.33*(terrain(t,b.x+5)-ground)-airHeight*.58;
  if(dt===0 || camY==null)camY=target;
  else camY+=(target-camY)*(1-Math.exp(-dt*12));
  camY=clamp(camY,b.y-H*.16/scale,b.y+H*.37/scale-1.36);
  c.setTransform(dpr,0,0,dpr,0,0);c.clearRect(0,0,W,H);
  c.lineJoin='round';c.lineCap='round';horizon(b);
  c.translate(-camX*scale,H*.61-camY*scale);c.scale(scale,scale);
  trail(b,camX-2,camX+W/scale+2);
  if(dt===0)particles=[];
  if(b.ground&&b.v>4&&dt>0&&!b.stun&&Math.random()<dt*48){
    particles.push({x:b.x-.67,y:terrain(t,b.x-.67),v:-Math.random()*2,up:-Math.random()*2.1,life:.4});
  }
  particles=particles.filter(p=>p.life>0);
  for(const p of particles){
    p.x+=dt*p.v;p.y+=dt*p.up;p.up+=dt*4;p.life-=dt;
    circle(p.x,p.y,.012+Math.max(p.life,0)*.08,'#ffbe70b3');
  }
  drawBike(b);
}
