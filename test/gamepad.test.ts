import {test} from 'node:test';
import assert from 'node:assert/strict';
import {direction,faces,gameAxes,PAD,PadReader,padStyle,Repeat,SliderSteps,stick} from '../src/gamepad-input.ts';
import {nextFocus} from '../src/gamepad-focus.ts';
import {gamepadHelp} from '../src/gamepad.ts';

function device(id='Xbox',index=0){
  return {id,index,mapping:'standard' as const,connected:true,axes:[0,0,0,0],
    buttons:Array.from({length:17},()=>({value:0,pressed:false}))};
}
const near=(a:number,b:number)=>assert.ok(Math.abs(a-b)<1e-6,`${a} != ${b}`);

test('radial deadzone rejects drift, normalizes diagonals, and preserves walking direction',()=>{
  assert.deepEqual(stick(.1,-.1),{x:0,y:0});
  assert.deepEqual(stick(NaN,Infinity),{x:0,y:0});
  const v=stick(1,-1);near(Math.hypot(v.x,v.y),1);near(v.x,-v.y);
  const a=stick(.39,.52);near(a.x/a.y,.75);
  const pad=device(),reader=new PadReader();
  reader.sample([pad]);pad.axes=[-.3,-.97,.2,-.75];
  const f=reader.sample([pad])!;
  assert.ok(f.x<0&&f.y>0&&f.rx>0&&f.ry<0);
  near(Math.hypot(f.x,f.y),1);
  assert.equal(direction(f),PAD.up);assert.equal(direction(f,false),0);
});

test('polling a mutable controller snapshot never repeats actions or accepts held keys on attachment',()=>{
  const pad=device(),reader=new PadReader();
  pad.buttons[0].pressed=true;pad.axes[1]=-1;
  let frame=reader.sample([pad])!;
  assert.equal(frame.pressed,0);assert.equal(frame.buttons,0);assert.equal(frame.y,0);
  pad.buttons[0].pressed=false;pad.axes.fill(0);frame=reader.sample([pad])!;
  assert.equal(frame.released,0);
  pad.buttons[0].pressed=true;
  assert.equal(reader.sample([pad])?.pressed,PAD.south);
  for(let i=0;i<15;i++){
    const held=reader.sample([pad])!;
    assert.equal(held.pressed,0);assert.equal(held.buttons,PAD.south);
  }
  pad.buttons[0].pressed=false;
  assert.equal(reader.sample([pad])?.released,PAD.south);
  pad.buttons[6].value=.64;assert.equal(reader.sample([pad])?.pressed,PAD.lt);
  pad.buttons[6].value=.49;assert.equal(reader.sample([pad])?.buttons,PAD.lt);
  pad.buttons[6].value=.33;assert.equal(reader.sample([pad])?.released,PAD.lt);
});

test('disconnect, reconnect, blur and a second controller never leak a prior action',()=>{
  const a=device('Xbox',0),b=device('DualSense',2),reader=new PadReader();
  const slots=[a,null,b,null];
  assert.equal(reader.sample(slots)?.index,0);
  b.buttons[3].pressed=true;
  const chosen=reader.sample(slots)!;
  assert.equal(chosen.index,2);assert.equal(chosen.pressed,PAD.north);
  b.connected=false;assert.equal(reader.sample(slots)?.index,0);
  b.connected=true;assert.equal(reader.sample(slots)?.pressed,0);
  a.buttons[2].pressed=true;assert.equal(reader.sample(slots)?.pressed,PAD.west);
  reader.clear();assert.equal(reader.sample(slots)?.pressed,0);
  assert.equal(reader.sample([null,null]),null);
  assert.equal(reader.sample([{...a,mapping:''}]),null);
  assert.equal(reader.sample([{...a,mapping:'xr-standard'}]),null);
  assert.equal(reader.sample([{...a,buttons:[]}]),null);
});

test('look speed tracks elapsed time, sprint is independent of movement, and stalls are bounded',()=>{
  const pad=device(),reader=new PadReader();
  reader.sample([pad]);pad.axes=[0,-1,1,1];pad.buttons[5].pressed=true;
  const p=reader.sample([pad])!,a=gameAxes(p,1/30),b=gameAxes(p,1/60);
  near(a.dx,b.dx*2);near(a.dy,b.dy*2);assert.equal(a.run,true);near(a.y,1);
  assert.ok(gameAxes(p,10).dx<90);
  assert.equal(gameAxes(p,NaN).dy,0);
  assert.deepEqual(gameAxes(null,1),{x:0,y:0,dx:0,dy:0,run:false});
});

test('D-pad repeats are rate limited and directional focus follows the visible layout',()=>{
  const repeat=new Repeat();
  assert.equal(repeat.tick(PAD.down,7),PAD.down);
  assert.equal(repeat.tick(PAD.down,220),0);
  assert.equal(repeat.tick(PAD.down,420),PAD.down);
  assert.equal(repeat.tick(PAD.down,450),0);
  assert.equal(repeat.tick(PAD.up,455),PAD.up);
  repeat.tick(0,468);assert.equal(repeat.tick(PAD.up,470),PAD.up);
  const grid=[{x:0,y:0},{x:90,y:1},{x:167,y:2},{x:0,y:80},{x:86,y:81}];
  assert.equal(nextFocus(grid,0,PAD.down),3);
  assert.equal(nextFocus(grid,3,PAD.right),4);
  assert.equal(nextFocus(grid,4,PAD.up),1);
  assert.equal(nextFocus(grid,4,PAD.down),4);
  assert.equal(nextFocus([],0,PAD.down),-1);
});

test('settings navigation reaches narrow controls between wide rows in a short window',()=>{
  const points=[
    {x:668,y:28},{x:792,y:143},{x:240,y:201},{x:634,y:201},
    {x:759,y:316},{x:677,y:567},{x:677,y:622},{x:791,y:677},{x:791,y:732},
    {x:98,y:802},{x:89,y:854},
  ];
  const down=[0,1,3,4,5,6,7,8,9,10];
  for(let i=1;i<down.length;i++){
    assert.equal(nextFocus(points,down[i-1],PAD.down),down[i]);
    assert.equal(nextFocus(points,down[i],PAD.up),down[i-1]);
  }
  assert.equal(nextFocus(points,3,PAD.left),2,'the button next to fullscreen is Compare');
  assert.equal(nextFocus(points,2,PAD.left),2,'left cannot jump to Reset in another row');
  assert.equal(nextFocus(points,3,0),3);
});

test('camera and comparison sliders respond to taps and remain frame-rate independent',()=>{
  for(const fps of [20,30,60,120,144]){
    const rate=new SliderSteps();
    const totals=Array.from({length:fps},()=>rate.tick(1,1/fps));
    assert.ok(totals[0]>0);
    assert.equal(totals.reduce((n,v)=>n+v,0),70);
    assert.equal(rate.tick(-1,1/240),-1);
    assert.equal(rate.tick(0,0),0);
    assert.equal(rate.tick(-1,1/240),-1);
    rate.clear();
    assert.equal(rate.tick(1,5),7);
  }
});

test('the help legend uses controller-specific face labels without exposing raw device IDs',()=>{
  assert.equal(padStyle('Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)'),'playstation');
  assert.equal(faces[padStyle('Nintendo Switch Pro')].a,'B');
  assert.equal(faces[padStyle('Standard')].a,'A');
  assert.match(gamepadHelp(),/Controle/);assert.match(gamepadHelp(),/Segure LB/);
  assert.match(gamepadHelp(),/<span>Pular[^<]*convés<\/span><b>B<\/b>/);
  assert.match(gamepadHelp(),/Saltar pela lateral do barco<\/span><b>Analógico esquerdo para o lado \+ B<\/b>/);
  assert.match(gamepadHelp(),/impulso[^<]*<\/span><b>B<\/b>/);
  assert.equal(faces.playstation.b,'○');
  assert.equal(faces.switch.b,'A');
});
