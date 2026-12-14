import {test} from 'node:test';
import assert from 'node:assert/strict';
import {BASKET_ID,BASKET_OWNER,basketGoal,basketHint,basketLocation,basketTarget,useBasket,type BasketContext,type BasketStage} from '../src/lake-basket.ts';
import {ContextAction,WaterActionBuffer} from '../src/context-action.ts';
import {receiver,switchFocus,type Target} from '../src/interactions.ts';
import {WorldStateStore,savedStage,recordStage,worldStateKey} from '../src/world-state.ts';
import {windName} from '../src/places.ts';

const owner:Target={id:'crew:5',kind:'talk',label:'Cumprimentar',anchor:{x:-23.84,z:357.17},height:.16,available:true};
const basket={x:-16,z:385};
const beside=(distance:number,aboard=false):BasketContext=>({
  pos:{x:owner.anchor.x+distance,z:owner.anchor.z},aboard,owner,basket:null,
});
const near=(distance:number,aboard=false):BasketContext=>({
  pos:{x:basket.x+distance,z:basket.z},aboard,owner:null,basket,
});
const view=(stage:BasketStage,ctx:BasketContext|null):Target|null=>basketTarget(stage,ctx);

test('the optional favour needs a visible owner on boat 5, separately from the greeting',()=>{
  const ctx=beside(6),before=structuredClone(ctx);
  assert.equal(BASKET_OWNER,5);
  assert.equal(view(null,null),null);
  assert.equal(view(null,beside(7.51)),null);
  assert.equal(view(null,beside(7.5))?.label,'Ajudar o pescador');
  assert.equal(view(null,{...ctx,owner:null}),null);
  for(const id of [4,7,8,9,11,14,15])assert.equal(view(null,{...ctx,owner:{...owner,id:'crew:'+id}}),null);
  for(const invalid of [{available:false},{height:NaN},{anchor:{x:Infinity,z:0}}])
    assert.equal(view(null,{...ctx,owner:{...owner,...invalid}}),null);
  assert.equal(view(null,{...ctx,pos:{x:0,z:NaN}}),null);
  assert.equal(useBasket(null,'crew:5',ctx),null);
  assert.equal(useBasket(null,'basket:pick',near(1)),null);
  assert.equal(useBasket(null,'basket:give',ctx),null);
  assert.deepEqual(ctx,before);
});

test('focus selects the favour without replacing the normal action, swim return or Q cycle',()=>{
  const ctx=beside(4);
  const help=view(null,ctx)!;
  const back:Target={id:'shore:return',kind:'act',anchor:ctx.pos,height:0,label:'Voltar à margem',available:true};
  const options=[owner,help,back];
  const show=(targets:Target[],focus:string|null)=>receiver({ongoing:null,candidates:targets,chosen:focus,mission:null});
  const first=show(options,null);
  assert.deepEqual(first,{to:'target',id:'crew:5',label:'Cumprimentar'});
  const focus=switchFocus(options,owner.id);
  assert.equal(focus,'basket:help');
  assert.equal(switchFocus(options,focus),back.id);
  assert.equal(switchFocus(options,back.id),owner.id);
  const button=new ContextAction();
  const chosen=show(options,focus);
  button.present(chosen);
  assert.deepEqual(button.take(true,show([back],null)),{to:'none'});
  button.present(chosen);
  const selection=button.take(true,chosen);
  assert.ok(selection.to==='target');
  assert.equal(useBasket(null,selection.id,ctx)?.stage,'accepted');
  assert.deepEqual(button.take(true,chosen),{to:'none'});
  assert.equal(useBasket('accepted',selection.id,ctx),null);
  assert.equal(view('accepted',ctx),null);
  assert.equal(owner.label,'Cumprimentar');
});

test('the pickup follows the moving handle and rechecks the boat or swimmer after input',()=>{
  for(const aboard of [false,true]){
    const reach=aboard?2.65:1.55;
    const ctx=near(reach-.01,aboard),before=structuredClone(ctx);
    const target=view('accepted',ctx)!;
    assert.equal(target.id,'basket:pick');
    assert.equal(target.label,'Recolher cesto');
    assert.equal(view('accepted',near(reach+.01,aboard)),null);
    assert.equal(view('accepted',{...ctx,basket:null}),null);
    assert.equal(view('accepted',{...ctx,basket:{x:NaN,z:385}}),null);
    const drift={...ctx,basket:{x:basket.x-.12,z:basket.z}};
    assert.equal(useBasket('accepted',target.id,drift),null);
    assert.equal(useBasket('accepted',target.id,null),null);
    const success=useBasket('accepted',target.id,ctx)!;
    assert.equal(success.stage,'returned');
    assert.equal(success.speaker,'Você');
    assert.match(success.line,/pela alça/);
    assert.equal(useBasket(success.stage,target.id,ctx),null);
    assert.notEqual(target.anchor,basket);
    assert.deepEqual(ctx,before);
  }
});

test('touch and keyboard hints wait for the precise offer before suggesting a press',()=>{
  assert.equal(basketHint(null,null,true),null);
  for(const offer of [basketTarget(null,beside(3))!,basketTarget('accepted',near(1))!,basketTarget('returned',beside(2))!]){
    const switchTouch=basketHint(offer,'crew:5',true)!,confirmTouch=basketHint(offer,offer.id,true)!;
    assert.ok(switchTouch.includes('Trocar ação')&&switchTouch.includes(offer.label));
    assert.ok(confirmTouch.startsWith('Toque em “'+offer.label+'”'));
    assert.doesNotMatch(confirmTouch,/Trocar ação|\b[QE]\b/);
    assert.match(basketHint(offer,null,false)!,/Use Q/);
    assert.match(basketHint(offer,offer.id,false)!,/Pressione E/);
    assert.ok(offer.label.length<=18);
  }
});

test('the spoken handoff stays local, works across modes and cannot repeat or reward twice',()=>{
  for(const aboard of [false,true]){
    const ctx=beside(aboard?6.65:2.7,aboard);
    const spot=near(1.36,!aboard);
    const ask=useBasket(null,'basket:help',ctx)!;
    const found=useBasket(ask.stage,'basket:pick',spot)!;
    assert.equal(view(found.stage,beside(aboard?7.51:3.01,aboard)),null);
    assert.equal(useBasket(found.stage,'basket:give',{...ctx,owner:null}),null);
    assert.equal(useBasket(found.stage,'basket:give',{...ctx,owner:{...owner,id:'crew:7'}}),null);
    const done=useBasket(found.stage,'basket:give',ctx)!;
    assert.equal(done.stage,'completed');
    assert.equal(done.speaker,'Pescador');
    assert.match(done.line,/Obrigado/);
    assert.equal(view(done.stage,ctx),null);
    for(const id of ['basket:help','basket:give','basket:pick','crew:5'])assert.equal(useBasket(done.stage,id,ctx),null);
    for(const reply of [ask,found,done]){
      assert.deepEqual(Object.keys(reply).sort(),['line','seconds','speaker','stage']);
      assert.ok(reply.seconds>2.5&&reply.line.length/reply.seconds<18);
    }
  }
});

test('the HUD points south from the owner to the drift, then back to the stern, with no unresolved pin',()=>{
  assert.equal(basketGoal(null,basket),null);
  assert.equal(basketGoal('accepted',null),null);
  const pin=(p:{stage:'accepted'|'returned';x:number;z:number})=>p.stage;
  const to=basketGoal('accepted',basket)!,back=basketGoal('returned',null)!;
  assert.equal(pin(to),'accepted');
  assert.equal(pin(back),'returned');
  const distance=Math.hypot(to.x-back.x,to.z-back.z);
  assert.ok(distance>28&&distance<30);
  assert.equal(windName(to.x-back.x,to.z-back.z),'sul');
  assert.equal(to.label,'Cesto de junco');
  assert.equal(back.label,'Pescador');
  assert.equal(basketGoal('completed',null),null);
  to.x=0;back.z=1;
  assert.equal(basketGoal('accepted',basket)!.x,-16);
  assert.equal(basketGoal('returned',null)!.z,owner.anchor.z);
});

function memory(){
  const data=new Map<string,string>();
  return {getItem:(k:string)=>data.get(k)??null,setItem:(k:string,v:string)=>{data.set(k,v);},
    removeItem:(k:string)=>{data.delete(k);}};
}

test('the real profile store resumes all three facts without touching teaching or a second save',()=>{
  const slot=memory(),store=new WorldStateStore(slot);
  const load=(id='ana')=>store.load(id,'cafarnaum-r15',10);
  const prior=recordStage(load(),'ensino-cafarnaum','completed',1);
  assert.equal(store.write(prior),true);
  const stale=recordStage(load(),BASKET_ID,'accepted',2);
  assert.equal(basketLocation(savedStage(load(),BASKET_ID)),'hidden');
  const ana=beside(2.3);
  const stages=[
    ['basket:help',ana,'accepted'],['basket:pick',near(1.2),'returned'],['basket:give',ana,'completed'],
  ] as const;
  for(const [i,[id,ctx,expected]] of stages.entries()){
    const record=load(),stage=savedStage(record,BASKET_ID);
    const action=useBasket(stage,id,ctx)!;
    const next=recordStage(record,BASKET_ID,action.stage,11+i);
    assert.ok(store.write(next));
    assert.equal(savedStage(load(),BASKET_ID),expected);
    assert.equal(basketLocation(savedStage(load(),BASKET_ID)),['lake','held','owner'][i]);
    assert.deepEqual(load().encounters['ensino-cafarnaum'],prior.encounters['ensino-cafarnaum']);
    assert.equal(savedStage(load('joao'),BASKET_ID),null);
  }
  assert.equal(store.write(stale),true);
  assert.deepEqual(load().encounters[BASKET_ID],{stage:'completed',at:13});
  assert.equal(view(savedStage(load(),BASKET_ID),ana),null);
  assert.equal(basketLocation(savedStage(load('joao'),BASKET_ID)),'hidden');
  assert.equal(view(savedStage(load('joao'),BASKET_ID),ana)?.id,'basket:help');
  assert.equal(slot.getItem(worldStateKey('joao')),null);
});

test('read-only or newer storage still permits a session while preserving the disk copy',()=>{
  for(const future of [false,true]){
    const slot=memory(),key=worldStateKey('ana'),text=future?'{"v":9}':null;
    if(text)slot.setItem(key,text);
    else slot.setItem=()=>{throw Error('unavailable');};
    const store=new WorldStateStore(slot);
    const current=store.load('ana','cafarnaum-r15',10);
    const next=recordStage(current,BASKET_ID,useBasket(null,'basket:help',beside(2))!.stage,11);
    assert.equal(store.write(next),false);
    assert.equal(store.status,future?'newer':'unavailable');
    assert.equal(slot.getItem(key),text);
    assert.equal(view(savedStage(next,BASKET_ID),near(1.2))?.id,'basket:pick');
  }
});

test('moving gunwale remains eligible with the handle past the bench, without granting a reach from a dock or a previous boat',()=>{
  const actual={aboard:true,pos:{x:-16.7348577367,z:387.8716824341},owner:null,basket:{x:-15.92200115058,z:390.51039522291},
    deck:{x:-16.8302863962,z:388.234762217,yaw:Math.PI/2+2.87715204,scale:.94}};
  assert.equal(useBasket('accepted','basket:pick',actual)?.stage,'returned');
  assert.equal(view('accepted',{...actual,aboard:false}),null);
  assert.equal(view('accepted',{...actual,deck:undefined}),null);
  for(const yaw of [0,.3,1,Math.PI,Math.PI*1.3]){
    const c=Math.cos(yaw),s=Math.sin(yaw);
    const ctx=(u:number,v:number)=>({pos:{x:0,z:0},aboard:true,owner:null,deck:{x:0,z:0,yaw,scale:.94},
      basket:{x:c*u+s*v,z:-s*u+c*v}});
    for(const sign of [-1,1]){
      assert.ok(view('accepted',ctx(2.34,2.21*sign)));
      assert.equal(view('accepted',ctx(2.34,2.6*sign)),null);
      assert.equal(view('accepted',ctx(5*sign,.5)),null);
      assert.equal(view('accepted',{...ctx(2.34,2.21*sign),pos:{x:-56,z:26}}),null);
    }
  }
});

test('a late touch cannot launch a swim, auto-return or dock when a passing handle leaves the screen',()=>{
  const buffer=new WaterActionBuffer(),actions=new ContextAction();
  const pick={to:'target',id:'basket:pick',label:'Recolher cesto'} as const;
  buffer.painted(pick,12);actions.present(pick);
  for(const id of ['shore:off-1','shore:off--1','shore:return','ride:return']){
    const swap={to:'target',id,label:'Sair'} as const;
    for(const t of [12,12.02,12.42,12.84,12.99]){
      const safe=buffer.filter(swap,t,null);assert.deepEqual(safe,{to:'none'});
      actions.present(safe);
      assert.deepEqual(actions.take(true,safe),{to:'none'});
      assert.equal(buffer.filter(swap,t,id),swap);
    }
    assert.equal(buffer.filter(swap,13.01,null),swap);
  }
  const again=buffer.filter(pick,12.42,null);
  assert.equal(again,pick);actions.present(again);
  assert.equal(actions.take(true,again).to,'target');
  buffer.reset();
  const back={to:'target',id:'shore:return',label:'Nadar de volta'} as const;
  assert.equal(buffer.filter(back,12.6,null),back);
});
