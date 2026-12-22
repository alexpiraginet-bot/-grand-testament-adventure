import assert from 'node:assert/strict';
import {test} from 'node:test';
import {ContextAction} from '../src/context-action.ts';
import {receiver,switchFocus,type Target} from '../src/interactions.ts';
import {FISHER_BOATS,FisherLoan,coastIntoLoan,isFisherBoat,loanHint,type LoanContext} from '../src/fisher-loan.ts';
import {WATCH} from '../src/harbor-ride-crew.ts';
import {boatPose,BOATS,SKIFF} from '../src/harbor-fleet.ts';
import {PILOT_BOATS} from '../src/free-boat-water.ts';
import {BASKET_OWNER,basketTarget,useBasket,type BasketStage} from '../src/lake-basket.ts';

const pos={x:0,z:0};
const owner=(id:number):Target=>({id:'crew:'+id,kind:'talk',label:'Cumprimentar',
  anchor:{x:1.6,z:.4},height:.17,available:true});
const context=(id:number,basket:BasketStage='completed'):LoanContext=>({pos,owner:owner(id),basket});
const ok=()=>true;

test('only a present fisher can lend a crewed boat, with explicit focus and fresh consent',()=>{
  assert.deepEqual(FISHER_BOATS,WATCH.map(w=>w[0]));
  const loan=new FisherLoan(),button=new ContextAction(),c=context(7);
  for(const id of [-1,SKIFF,...PILOT_BOATS,41,42,43,44,88,Infinity,NaN]){
    assert.ok(!isFisherBoat(id)&&!loan.permits(id));assert.equal(loan.target(context(id)),null);
  }
  for(const id of FISHER_BOATS){
    const list=[owner(id),loan.target(context(id))!];
    const choose=(chosen:string|null)=>receiver({ongoing:null,candidates:list,chosen,mission:null});
    const hello=choose(null);
    assert.ok(hello.to==='target'&&hello.id==='crew:'+id);
    const q=switchFocus(list,hello.id),action=choose(q);
    assert.ok(action.to==='target'&&action.id==='loan:ask-'+id);
    assert.equal(loan.use(hello.id,context(id),ok),null);
    button.present(action);
    assert.equal(button.take(true,hello).to,'none');
    assert.equal(loan.use(action.id,context(id),()=>false),null);
    assert.equal(loan.id,null);
    button.present(action);
    const selected=button.take(true,action);
    assert.ok(selected.to==='target');
    assert.ok(loan.use(selected.id,context(id),ok));
    assert.ok(loan.permits(id));
    assert.equal(loan.use(selected.id,context(id),ok),null);
    assert.equal(loan.target(context(id===7?9:7)),null);
    assert.equal(loan.use('loan:return-'+id,context(id),()=>false),null);
    assert.ok(loan.permits(id));
    const give=loan.target(context(id))!;
    assert.equal(give.id,'loan:return-'+id);
    assert.ok(loan.use(give.id,context(id),ok));
    assert.equal(loan.id,null);
  }
  const missing=[null,{...c,owner:null},{...c,owner:{...owner(7),available:false}},
    {...c,owner:{...owner(7),height:NaN}},{...c,pos:{x:8,z:5}},{...c,pos:{x:NaN,z:5}}];
  for(const current of missing)assert.equal(loan.use('loan:ask-7',current,ok),null);
  assert.equal(loan.use('loan:ask-7',context(8),ok),null);
  assert.ok(loan.use('loan:ask-7',c,ok));loan.reset();
  assert.equal(loan.id,null);
});

test('touch and keyboard name the visible action before confirmation',()=>{
  const loan=new FisherLoan(),offer=loan.target(context(7))!;
  assert.equal(loanHint(null,null,false),null);
  assert.match(loanHint(offer,'crew:7',true)!,/Trocar ação.*Pedir o leme/);
  assert.match(loanHint(offer,'crew:7',false)!,/Q.*Pedir o leme/);
  assert.match(loanHint(offer,offer.id,true)!,/Toque em “Pedir o leme”/);
  assert.match(loanHint(offer,offer.id,false)!,/Confirme.*com E/);
});

test('the anchored owner finishes the creel exchange before lending his own helm',()=>{
  const loan=new FisherLoan(),hands={pos,owner:owner(BASKET_OWNER),basket:pos,aboard:false};
  let stage:BasketStage=null;
  for(const name of ['help','pick','give']){
    assert.equal(loan.target(context(BASKET_OWNER,stage)),null);
    assert.equal(loan.use('loan:ask-5',context(BASKET_OWNER,stage),ok),null);
    const choice:Target=basketTarget(stage,hands)!;
    assert.equal(choice.id,'basket:'+name);
    stage=useBasket(stage,choice.id,hands)!.stage;
  }
  assert.equal(stage,'completed');assert.equal(basketTarget(stage,hands),null);
  assert.equal(loan.target(context(5,stage))!.label,'Pedir o leme');
});

test('initial coasting velocity is continuous with the six drifting paths and the moored hull',()=>{
  for(const id of FISHER_BOATS)for(let t=1;t<135;t+=.7){
    const b=BOATS[id],f=(t:number)=>boatPose(b,t,id,()=>0),p=f(t);
    const {speed,sway}=coastIntoLoan(id,t,b,p.yaw);
    const c=Math.cos(p.yaw),s=Math.sin(p.yaw),a=f(t-.001),z=f(t+.001);
    assert.ok(Math.abs((z.x-a.x)/.002-(c*speed+s*sway))<1e-7);
    assert.ok(Math.abs((z.z-a.z)/.002-(-s*speed+c*sway))<1e-7);
    if(id===5)assert.equal(Math.abs(speed)+Math.abs(sway),0);
  }
});
