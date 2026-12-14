import assert from 'node:assert/strict';
import {test} from 'node:test';
import {Input} from '../src/input.ts';

class Button extends EventTarget {
  hidden = true;
  dataset:Record<string,string> = {};
  classList = {toggle(){},remove(){}};
  style = {transform:''};
  label = {textContent:'',setAttribute(){}};
  setAttribute(){}
  querySelector(){return this.label;}
  press(){
    const down=Object.assign(new Event('pointerdown',{cancelable:true}),{button:0,isPrimary:false});
    this.dispatchEvent(down);
    assert.equal(down.defaultPrevented,true);
  }
}

// Each Node test file has its own process. Use the real listeners, including
// the browser's second-pointer and keyboard paths, without advancing a tick.
function controls(){
  const win=new EventTarget(),button=new Button();
  Object.assign(globalThis,{window:win,document:{},matchMedia:()=>({matches:true}),
    addEventListener:win.addEventListener.bind(win),Element:Button});
  const html=()=>new Button() as unknown as HTMLElement;
  const input=new Input(html() as HTMLCanvasElement,html(),html(),html(),button as unknown as HTMLButtonElement);
  return {input,button,win};
}

test('Nadar keeps the rail shown to the second finger after release and a last-moment stick reversal',()=>{
  const {input,button}=controls();
  for(const sign of [1,-1,1]){
    input.setJumpMode('dive',sign);
    assert.equal(button.label.textContent,'Nadar');
    button.press();
    input.poll();
    assert.equal(input.move.x,0);
    input.poll({x:-sign,y:0,dx:0,dy:0,run:false});
    assert.equal(input.move.x,-sign);
    input.setJumpMode('dive',-sign);
    button.press(); // second event in the same tick does not redirect the first
    assert.equal(input.takeJump()?.side,sign);
    assert.equal(input.takeJump(),null);
    button.press();
    assert.equal(input.takeJump()?.side,-sign,'same caption, other rail');
  }
});

test('a Pular tap is neutral while a controller or Space can sample the direction on the next tick',()=>{
  const {input,button,win}=controls();
  input.setJumpMode('jump',1);
  button.press();
  input.setJumpMode('dive',-1);
  assert.equal(input.takeJump()?.side,0);
  input.queueJump();
  assert.deepEqual(input.takeJump(),{side:undefined});
  win.dispatchEvent(Object.assign(new Event('keydown',{cancelable:true}),{code:'Space'}));
  assert.deepEqual(input.takeJump(),{side:undefined});
  assert.equal(input.takeJump(),null);
});

test('pause, loss of focus and a hidden button discard any queued departure',()=>{
  const {input,button,win}=controls();
  input.setJumpMode('dive',1);
  button.press();
  input.setSuspended(true);
  button.press();
  assert.equal(input.takeJump(),null);
  input.setSuspended(false);
  button.press();
  win.dispatchEvent(new Event('blur'));
  assert.equal(input.takeJump(),null);
  button.press();
  input.setJumpMode('hidden');
  button.press();
  assert.equal(input.takeJump(),null);
});
