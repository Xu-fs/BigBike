'use strict';
const $=id=>document.getElementById(id);
const saved=key=>{try{return localStorage.getItem('BigBike.1.'+key)}catch{return null}};
const save=(key,v)=>{try{localStorage.setItem('BigBike.1.'+key,v);return true}catch{return false}};
const format=s=>{
  const hundredths=Math.floor(s*100);
  const pad=n=>String(n).padStart(2,'0');
  return pad(Math.floor(hundredths/6000))+':'+pad(Math.floor(hundredths/100)%60)+'.'+pad(hundredths%100);
};
let selected=clamp(parseInt(saved('course'))||0,0,tracks.length-1),mode='menu',bike;
const records=tracks.map((_,i)=>Number(saved('best'+i))||0);
let enabled=saved('sound')!=='off',audioCtx,wind,filter;
function initAudio(){
  if(!enabled||!window.AudioContext)return;
  if(!audioCtx){
    audioCtx=new AudioContext();
    const buf=audioCtx.createBuffer(1,audioCtx.sampleRate*2,audioCtx.sampleRate);
    const wave=buf.getChannelData(0);
    for(let i=0;i<wave.length;i++)wave[i]=Math.random()*2-1;
    const source=audioCtx.createBufferSource();source.buffer=buf;source.loop=true;
    wind=audioCtx.createGain();wind.gain.value=0;
    filter=audioCtx.createBiquadFilter();filter.type='lowpass';
    source.connect(filter).connect(wind).connect(audioCtx.destination);source.start();
  }
  if(audioCtx.state==='suspended')audioCtx.resume().catch(()=>{});
}
function effect(event){
  if(!enabled||!audioCtx)return;
  const ctx=audioCtx,start=ctx.currentTime;
  const a=ctx.createOscillator(),g=ctx.createGain();
  const [from,to,duration,vol]=({
    jump:[160,430,.105,.028],land:[115,38,.14,.09],fall:[120,28,.32,.13],
    hit:[145,45,.22,.13],perfect:[300,680,.14,.04],clear:[440,820,.08,.028],
    finish:[370,1100,.34,.055],click:[500,270,.065,.04]
  })[event];
  a.type=event==='hit'||event==='fall'?'triangle':'sine';
  a.frequency.setValueAtTime(from,start);a.frequency.exponentialRampToValueAtTime(to,start+duration);
  g.gain.setValueAtTime(vol,start);g.gain.exponentialRampToValueAtTime(.0001,start+duration);
  a.connect(g).connect(ctx.destination);a.start();a.stop(start+duration);
}
function windSpeed(){
  if(!audioCtx)return;
  const v=mode==='ride'&&enabled?bike.v:0;
  wind.gain.setTargetAtTime(.0065*v,audioCtx.currentTime,.06);
  filter.frequency.setTargetAtTime(160+v*33,audioCtx.currentTime,.08);
}
function tool(id,icon,label){
  $(id).querySelector('use').setAttribute('href','#'+icon);
  $(id).setAttribute('aria-label',label);$(id).title=label;
}
function soundIcon(){tool('audio',enabled?'sound':'mute',enabled?'关闭音效':'开启音效')}
soundIcon();
$('audio').onclick=()=>{enabled=!enabled;save('sound',enabled?'on':'off');soundIcon();initAudio();windSpeed();effect('click')};
if(!document.fullscreenEnabled)$('fullscreen').hidden=true;
$('fullscreen').onclick=async()=>{
  if(document.fullscreenElement)await document.exitFullscreen();
  else await document.documentElement.requestFullscreen().catch(()=>{});
};
document.addEventListener('fullscreenchange',()=>tool('fullscreen',document.fullscreenElement?'shrink':'expand',document.fullscreenElement?'退出全屏':'全屏'));
function choose(delta){
  selected=(selected+delta+tracks.length)%tracks.length;
  if(delta){save('course',selected);initAudio();effect('click')}
  const t=tracks[selected];
  $('course').textContent=t.name;$('number').textContent='TRAIL  0'+(selected+1)+'  /  03';
  $('length').textContent=t.length+' m';$('best').textContent=records[selected]?format(records[selected]):'--:--.--';
  const points=Array.from({length:145},(_,x)=>{
    let v=terrain(t,x*t.length/144)-(x*t.length/144*t.grade);
    return x+','+(6+x*.196+v*2.2).toFixed(2);
  }).join(' ');
  $('profile').innerHTML='<polygon points="0,42 '+points+' 144,42" fill="#ff62272c" stroke="none"/><polyline points="'+points+'" stroke="#ff682a" stroke-width="1.8"/>';
}
$('left').onclick=()=>choose(-1);$('right').onclick=()=>choose(1);choose(0);
const keys=new Set(),touches=new Map(),modal=$('modal');
function release(){
  keys.clear();touches.clear();
  document.querySelectorAll('.active').forEach(el=>el.classList.remove('active'));
}
const down=key=>keys.has(key)||Array.from(touches.values()).includes(key);
function showPage(home){
  $('home').hidden=!home;$('race').hidden=home;scene.hidden=home;$('pauseBtn').hidden=home;
}
function home(){
  mode='menu';modal.close();release();showPage(true);choose(0);windSpeed();
}
function start(){
  initAudio();effect('click');release();modal.close();document.activeElement.blur();
  bike=createBike(tracks[selected]);mode='ready';showPage(false);
  $('hint').hidden=false;$('stage').textContent=bike.track.name;
  render(bike,0);hud();windSpeed();
}
function dialog(tag,title,html,action){
  $('eyebrow').textContent=tag;$('title').textContent=title;$('content').innerHTML=html;
  $('accept').textContent=action;
  $('again').hidden=mode!=='pause';$('back').hidden=mode==='guide';$('dismiss').hidden=mode==='finish';
  release();windSpeed();modal.showModal();$('accept').focus();
}
function guide(){
  mode='guide';
  dialog('BIGBIKE   /   HOW TO PLAY','操作指南',[
    ['加速踩踏','↑ / W'],['刹车','↓ / S'],['后仰 / 前倾','← / →　或　A / D'],['跳跃','空格'],['重新挑战','R'],['暂停 / 继续','Esc / P']
  ].map(([a,b])=>'<div class="row">'+a+'<kbd>'+b+'</kbd></div>').join('')+
    '<p>从第一次踩踏开始计时。看到橙色标记，在倒木前起跳。飞跃时轻点方向键，让车轮顺着坡面落地，可获得短暂加速。</p><p>触屏可同时按住加速和跳跃键。横屏能看到更远的路。</p>','知道了');
}
let beforePause;
function pause(){
  if(mode!=='ride'&&mode!=='ready')return;
  beforePause=mode;mode='pause';
  dialog('PAUSED   /   '+bike.track.name,'已暂停','<div class="row">本次用时 <b>'+format(bike.time)+'</b></div><div class="row">剩余距离 <b>'+Math.ceil(bike.track.length-bike.x)+' m</b></div>','继续骑行');
}
function accept(){
  if(mode==='finish')return start();
  modal.close();document.activeElement.blur();
  if(mode==='pause'){mode=beforePause;windSpeed()}else mode='menu';
}
function finish(){
  mode='finish';effect('finish');
  const last=records[selected],isBest=!last||bike.time<last;
  let persisted=true;
  if(isBest){records[selected]=bike.time;persisted=save('best'+selected,bike.time)}
  const stats=[
    ['个人最佳',format(records[selected])],['最高时速',(bike.maxSpeed*3.6).toFixed(1)+' km/h'],
    ['越过倒木',bike.cleared+' / '+bike.track.logs.length],['摔车次数',bike.crashes]
  ];
  dialog('FINISH   /   '+bike.track.name,isBest?'刷新个人最佳':'挑战完成','<div class="result">'+format(bike.time)+'</div>'+
    stats.map(([key,v])=>'<div class="row">'+key+'<b>'+v+'</b></div>').join('')+
    (persisted?'':'<p>浏览器禁止本地存储，本次纪录仅保留到页面关闭。</p>'),'再来一次');
}
$('start').onclick=start;$('guide').onclick=guide;$('pauseBtn').onclick=pause;
$('dismiss').onclick=$('accept').onclick=accept;$('again').onclick=start;$('back').onclick=home;
modal.oncancel=e=>{e.preventDefault();mode==='finish'?home():accept()};
function press(key){
  if(mode==='ready'&&key==='ArrowUp'){mode='ride';$('hint').hidden=true}
  if(mode==='ride'&&key==='Space')bike.buffer=.16;
}
const alias={KeyW:'ArrowUp',KeyS:'ArrowDown',KeyA:'ArrowLeft',KeyD:'ArrowRight'};
addEventListener('keydown',e=>{
  if(e.metaKey||e.altKey||e.ctrlKey)return;
  const key=alias[e.code]||e.code;
  if(modal.open){
    if(key==='KeyP'&&mode==='pause'&&!e.repeat)accept();
    if(key==='KeyR'&&mode!=='guide'&&!e.repeat)start();
    return;
  }
  if(mode==='menu'){
    if(e.repeat)return;
    if(key==='ArrowLeft')choose(-1);
    if(key==='ArrowRight')choose(1);
    if((key==='Enter'||key==='Space')&&document.activeElement.tagName!=='BUTTON'){e.preventDefault();start()}
    return;
  }
  if(!['Space','ArrowUp','ArrowDown','ArrowLeft','ArrowRight','KeyP','KeyR','Escape'].includes(key))return;
  e.preventDefault();if(e.repeat&&keys.has(key))return;
  if(key==='KeyR'){if(!e.repeat)start();return}
  if(key==='Escape'||key==='KeyP'){if(!e.repeat)pause();return}
  keys.add(key);press(key);
});
addEventListener('keyup',e=>keys.delete(alias[e.code]||e.code));
for(const button of document.querySelectorAll('[data-key]')){
  const key=button.dataset.key;
  button.onpointerdown=e=>{
    e.preventDefault();button.setPointerCapture(e.pointerId);
    button.classList.add('active');touches.set(e.pointerId,key);press(key);
  };
  button.onpointerup=button.onpointercancel=button.onlostpointercapture=e=>{
    touches.delete(e.pointerId);if(!down(key))button.classList.remove('active');
  };
  button.oncontextmenu=e=>e.preventDefault();
}
addEventListener('blur',()=>{if(mode==='ride')pause();release()});
document.addEventListener('visibilitychange',()=>{if(document.hidden&&mode==='ride')pause()});
function hud(){
  $('timer').textContent=format(bike.time);
  const speed=Math.round(bike.v*3.6);
  if($('speed').dataset.v!==String(speed)){
    $('speed').dataset.v=speed;$('speed').innerHTML=speed+' <small>KM/H</small>';
  }
  $('distance').textContent=Math.floor(bike.x)+' / '+bike.track.length+' m';
  $('bar').style.width=(100*bike.x/bike.track.length)+'%';
  const left=bike.track.logs[bike.log]-bike.x;
  let msg=bike.until>bike.time?bike.message:'';
  if(left>0&&left<Math.max(bike.v*1.25,8)&&bike.ground&&!bike.stun)msg=left<Math.max(.47*bike.v,2)?'跳！':'前方倒木  ·  '+Math.ceil(left)+' m';
  $('notice').hidden=!msg;$('notice').textContent=msg;
}
let previous=performance.now(),acc=0;
function frame(now){
  const dt=Math.min(.1,(now-previous)/1000);previous=now;
  if(mode==='ride'){
    acc+=dt;
    const input={gas:down('ArrowUp'),brake:down('ArrowDown'),tilt:Number(down('ArrowRight'))-Number(down('ArrowLeft'))};
    while(acc>=1/120&&!bike.done){stepBike(bike,input,1/120,effect);acc-=1/120}
    render(bike,dt);hud();windSpeed();
    if(bike.done)finish();
  }else acc=0;
  requestAnimationFrame(frame);
}
function redraw(){if(bike&&mode!=='menu'&&mode!=='guide')render(bike,0)}
addEventListener('resize',redraw);vista.onload=redraw;
requestAnimationFrame(frame);
