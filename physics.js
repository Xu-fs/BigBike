// World coordinates are metres, with +y downhill on screen. Time is in seconds.
const tracks = [
  {name:'落日松径',length:480,grade:.135,waves:[ [.8,51],[1.4,98] ],ramps:[57,160,262,376],logs:[111,215,324,435],height:1.1},
  {name:'云雾山脊',length:660,grade:.17,waves:[ [1.1,45],[1.7,81] ],ramps:[46,115,217,304,395,470,589],logs:[85,176,264,353,441,545,627],height:1.45},
  {name:'赤岩峭壁',length:820,grade:.195,waves:[ [1.55,51],[1.8,90],[.28,20] ],ramps:[37,117,201,276,360,433,517,589,672,756],logs:[83,165,244,320,400,483,556,636,718,792],height:1.8}
];
const TAU=Math.PI*2, clamp=(v,a,b)=>Math.min(b,Math.max(a,v));
const wrap=a=>a-TAU*Math.round(a/TAU);
const smooth=t=>t*t*(3-2*t);
function terrain(track,x){
  let y=x*track.grade;
  for(const [a,period] of track.waves) y+=a*Math.sin(TAU*x/period);
  for(const p of track.ramps){
    const d=x-p;
    if(d>=-6 && d<0)y-=track.height*smooth(1+d/6);
    if(d>=0 && d<3)y-=track.height*(1-smooth(d/3));
  }
  return y;
}
const axle=.61,radius=.36;
function gradeAt(track,x){
  return (terrain(track,x+axle)-terrain(track,x-axle))/(2*axle);
}
function createBike(track){
  return {track,x:0,y:-radius,v:0,vy:0,angle:Math.atan(gradeAt(track,0)),spin:0,
    air:0,ground:true,time:0,pedal:0,travel:0,maxSpeed:0,lean:0,squash:0,
    jumps:0,cleared:0,crashes:0,log:0,stun:0,boost:0,buffer:0,done:false,
    message:'',until:0};
}
function say(b,text,duration=1.1){b.message=text;b.until=b.time+duration}
function stepBike(b,input,dt,fx=()=>{}){
  if(b.done)return;
  b.time+=dt;
  const t=b.track,g=15.5;
  b.squash*=Math.exp(-dt*10);
  b.buffer=Math.max(0,b.buffer-dt);
  b.boost=Math.max(0,b.boost-dt);
  if(b.stun>0){b.stun-=dt;return}
  const slope=gradeAt(t,b.x);
  b.lean+=(input.tilt-b.lean)*dt*9;
  if(b.ground){
    // Low gear lets the rider restart even after braking on a steep ramp.
    const drive=input.gas?6+Math.max(0,-9.8*slope-4)*Math.max(0,1-b.v/4):0;
    const accel=drive+9.8*slope-.55-.022*b.v*b.v-(input.brake?14:0);
    b.v=clamp(b.v+accel*dt,0,b.boost?24:21);
    b.vy=b.v*slope;
    if(input.gas)b.pedal+=Math.min(12,b.v*.86)*dt;
    if(b.buffer>0 && b.v>0){
      b.vy=Math.min(1,b.vy*.72)-5.25;
      b.ground=false;b.spin=-.42;b.buffer=0;b.jumps++;fx('jump');
    }
  }
  b.x+=b.v*dt;b.travel+=b.v*dt;
  const floor=terrain(t,b.x)-radius, tilt=Math.atan(gradeAt(t,b.x));
  // On a convex lip the trail can fall away faster than the wheels.
  if(b.ground && b.v>6 && b.v*gradeAt(t,b.x)-b.vy>g*dt*1.2 && slope<.18){
    b.ground=false;b.spin=-.1;
  }
  if(!b.ground){
    b.air+=dt;b.vy+=g*dt;b.y+=b.vy*dt;
    b.spin+=(input.tilt*10.5+.62-b.spin*1.85)*dt;
    b.angle+=b.spin*dt;
    if(b.y>=floor && b.vy>=b.v*Math.tan(tilt)){
      const error=Math.abs(wrap(b.angle-tilt));
      if(b.air>.16){
        if(error>1.16){
          b.v=1.8;b.stun=.85;b.crashes++;say(b,'落地失衡 · 重新上车',1.4);fx('fall');
        } else if(error<.23 && b.air>.47){
          b.v=Math.min(24,b.v+1.9);b.boost=1.3;say(b,'完美落地  +  加速');fx('perfect');
        } else {
          b.v*=1-Math.max(0,error-.3)*.27;fx('land');
        }
        b.squash=Math.min(.18,b.air*.22);
      }
      b.air=0;b.ground=true;b.spin=0;
    }
  }
  if(b.ground){b.y=floor;b.angle=tilt+b.lean*.055}
  if(b.x>=t.logs[b.log]){
    b.log++;
    if(floor-b.y>.31){
      b.cleared++;say(b,'越过倒木');fx('clear');
    }else{
      b.v*=.45;b.squash=.16;say(b,'碰到倒木 · 减速',1.45);fx('hit');
    }
  }
  b.maxSpeed=Math.max(b.maxSpeed,b.v);
  if(b.x>=t.length){
    b.time-=(b.x-t.length)/Math.max(b.v,.01);
    b.x=t.length;b.done=true;
  }
}
if(typeof module!=='undefined')module.exports={tracks,createBike,stepBike,terrain};
