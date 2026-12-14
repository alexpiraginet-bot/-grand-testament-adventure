import {test} from 'node:test';
import assert from 'node:assert/strict';
import {DepthInput,type DivePad} from '../src/dive-controls.ts';
import {FreeDive} from '../src/free-dive.ts';

function scene(){
 const here={x:0,z:0};
 const dive=new FreeDive(()=>-10,()=>true);
 const input=new DepthInput();
 const tick=(n=1,pad:DivePad|null=null,h=1/60)=>{
  let thrust=0;
  for(let i=0;i<n;i++){
   thrust=input.apply(dive,h,pad);
   dive.update(here,h);
  }
  return thrust;
 };
 assert.ok(dive.start(here));input.enable(true);tick(168);
 return {input,dive,tick};
}
const pad=(up=false,down=false,change=false):DivePad=>({up,down,change,labels:['LT','RT','L3']});

test('tap between frames nudges once then holds without residual thrust',()=>{
 const {input,dive,tick}=scene(),start=dive.offset;
 input.press('p7',-1);input.release('p7');input.release('p7',true);
 assert.equal(tick(1,null,.09),-1);assert.ok(dive.manual);
 tick(165);const d=dive.offset;
 assert.ok(d<start-.14&&d>start-.6);
 const held=dive.diagnostics().trimTarget;
 assert.equal(tick(110),0);
 // The set point is fixed. The body keeps a small breathing oscillation.
 assert.equal(dive.diagnostics().trimTarget,held);
 assert.ok([d,dive.offset].every(y=>Math.abs(y-held)<.031));
});
test('opposing thrust is neutral, direction and capture cancel are per finger',()=>{
 const {input,dive,tick}=scene();
 input.press('p1',-1);input.press('p2',1);
 assert.equal(tick(9),0);assert.ok(!dive.manual);
 input.release('p1',true);assert.equal(tick(1),1);
 input.press('KeyX',1);input.release('p2',true);
 assert.equal(tick(1),1);input.release('KeyX',true);
 assert.equal(tick(1),0);assert.ok(dive.manual);
});
test('mode switch while holding thrust requires release before manual resumes',()=>{
 const {input,dive,tick}=scene();
 input.press('KeyZ',-1);tick(2);
 input.toggle();assert.equal(tick(9),0);assert.equal(dive.manual,false);
 input.press('KeyZ',-1);tick(1);assert.ok(!dive.manual);
 input.release('KeyZ');input.toggle();tick(2);
 assert.ok(dive.manual);assert.equal(dive.diagnostics().trim,0);
 input.press('p5',-1);assert.equal(tick(),-1);
});
test('a panel or focus change suppresses pending impulses and latched gamepad triggers',()=>{
 const {input,dive,tick}=scene();
 input.press('p7',-1);input.toggle();input.enable(false);
 input.press('p7',-1);input.toggle();
 assert.equal(tick(2,pad(false,true)),0);
 input.enable(true);
 assert.equal(tick(2,pad(false,true)),0);assert.ok(!dive.manual);
 tick(1,pad());
 assert.equal(tick(2,pad(false,true)),1);
 assert.equal(tick(1,pad(false,true,true)),0);
 assert.ok(!dive.manual);assert.equal(tick(18,pad(false,true)),0);
 tick(1,pad());assert.equal(tick(3,pad(true)), -1);
 input.press('KeyX',1);assert.equal(tick(1,pad(true)),0);
 input.reset();assert.equal(tick(),0);
 assert.equal(dive.diagnostics().trim,0);
});
test('a cancelled tap never changes depth mode and a time ascent overrides held descent',()=>{
 const {input,dive,tick}=scene();
 input.press('p7',-1);input.release('p7',true);
 assert.equal(tick(),0);assert.ok(!dive.manual);
 input.press('KeyX',1);
 for(let n=0;n<120&&!dive.rising;n++)tick(1,null,.237);
 assert.ok(dive.rising);assert.ok(!dive.manual);assert.equal(tick(3),0);
 assert.equal(dive.diagnostics().reason,'time');
});
