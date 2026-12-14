import {test} from 'node:test';
import assert from 'node:assert/strict';
import {localDisplay} from '../src/neural-display.ts';

function fixture(value:string|null,deny=false){
  const win=Object.assign(new EventTarget(),{location:{origin:'https://cafarnaum.example',pathname:'/index.html'}});
  let calls=0;
  const writes:string[]=[];
  const element=()=>({
    after(){},append(){},setAttribute(){},getContext(){return {};},
    style:{setProperty(){}},classList:{toggle(){}}
  });
  const localStorage={
    getItem(){if(deny)throw Error('denied');return value;},
    setItem(_key:string,v:string){if(deny)throw Error('denied');writes.push(v);}
  };
  Object.assign(globalThis,{window:win,localStorage,innerWidth:1920,
    document:{createElement:element,getElementById:element,body:element(),querySelector:()=>null},
    addEventListener:win.addEventListener.bind(win)});
  const canvas=element() as unknown as HTMLCanvasElement;
  const display=localDisplay(canvas,{width:2560,height:1440,endpoint:'shared'},async()=>{calls++;return new Uint16Array();});
  const f8=()=>win.dispatchEvent(Object.assign(new Event('keydown',{cancelable:true}),{key:'F8'}));
  return {display,canvas,writes,f8,get calls(){return calls;}};
}

test('native is the initial image, including after an invalid preference or inaccessible storage',async()=>{
  for(const [v,denied] of [[null,false],['off',false],['invalid',false],['on',true]] as const){
    const f=fixture(v,denied),d=f.display;
    assert.equal(d.enabled,false);
    assert.equal(await d.send(true),true);
    assert.equal(await d.send(),true);
    assert.equal(d.image,f.canvas);
    assert.equal(f.calls,0);
    assert.equal(d.stats().backlog,0);
    assert.equal(d.stats().cpuBuffers,false);
    assert.deepEqual(f.writes,[]);
    f.f8();
    assert.equal(d.enabled,true);
    assert.equal(d.verified,false);
    assert.equal(d.image,f.canvas,'wait for confirmed processing before replacing the image');
    f.f8();
    assert.equal(d.enabled,false);
    assert.deepEqual(f.writes,denied?[]:['on','off']);
    d.dispose();
  }
});

test('an explicit local opt-in is retained without writing on startup',()=>{
  const f=fixture('on');
  assert.ok(f.display.enabled);
  assert.deepEqual(f.writes,[]);
  assert.equal(f.display.verified,false);
  f.display.dispose();
});
