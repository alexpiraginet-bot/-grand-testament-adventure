import {test} from 'node:test';
import assert from 'node:assert/strict';
import {AnimalCare} from '../src/animal-care.ts';
import {Household} from '../src/household.ts';
import {RidingTrip} from '../src/riding-trip.ts';
import type {MountBodyQuery} from '../src/mount-controller.ts';
import {stepFauna,type FaunaAgent} from '../src/fauna-simulation.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Terrain} from '../src/terrain.ts';
import {readFileSync} from 'node:fs';

const flat=new Terrain({...JSON.parse(readFileSync(new URL('../public/world/cafarnaum.json',import.meta.url),'utf-8')),n:17,size:1024,step:64},new Int16Array(17*17).fill(250));
const stop={x:0,z:0,run:false,brake:false};
const trot={...stop,z:-1,run:true};
type Drive=typeof stop;
const turn=(u:number,v:number)=>Math.abs(Math.atan2(Math.sin(u-v),Math.cos(u-v)));
function yard(side=1,hz=30,start=1.15){
 const p={pos:{x:side*start,z:0},heading:side*Math.PI/2};
 const a:FaunaAgent={id:'test:burro',kind:'donkey',x:0,y:2.5,z:0,scale:1,heading:0,homeX:0,homeZ:0,
   radius:.90,halfHeight:.7,moving:false,speed:0,time:0,phase:1,seed:1439};
 const home=new Household(new VillagePhysics(flat,[],[])),care=new AnimalCare(home,()=>[a]);
 const street={ready:true,allowed:(_q:MountBodyQuery)=>true};
 const notices:string[]=[];
 const trip=new RidingTrip({world:{inside:()=>true,heightAt:()=>2.5,bodyClear:q=>street.allowed(q)},
   ready:()=>street.ready,nearby:point=>care.riders(point),hold:(a,on)=>care.riding(a,on),
   tell:msg=>notices.push(msg),incline:()=>{}});
 const act=(id:string)=>trip.use(id,p,2.5),board=()=>act('mount:ride:'+a.id);
 const tick=(n=1,input:Drive=stop)=>{
  for(let i=0;i<n;i++){
   trip.advance(1/hz,p,input);care.tick(1/hz,p.pos);
   const before={x:a.x,z:a.z,heading:a.heading};
   stepFauna([a],flat,()=>false,p.pos,1/hz,{ridden:trip.animal?.id});
   if(trip.active){
    assert.deepEqual({x:a.x,z:a.z,heading:a.heading},before);
    assert.ok(trip.bodies().some(d=>Math.hypot(d.x-p.pos.x,d.z-p.pos.z)<=d.radius+.02));
   }
  }
 };
 return {p,a,care,street,trip,notices,tick,act,board};
}
test('A nearby visible donkey offers both care and riding, never an unloaded or busy animal',()=>{
 const {p,a,care,street,trip,board,tick}=yard();
 assert.equal(trip.offers(p.pos,2.5).length,1);
 street.ready=false;
 assert.equal(trip.offers(p.pos,2.5).length,0);assert.equal(board(),false);
 street.ready=true;
 const lead=care.targets(p.pos).find(t=>t.label==='Conduzir jumento')!;
 assert.ok(care.use(lead.id,p.pos));assert.equal(board(),false);
 tick(48);
 assert.ok(board());assert.equal(care.walkSpeed,null);assert.equal(a.care?.leading,false);
 assert.equal(a.care?.accompanied,true);assert.equal(trip.offers(p.pos,2.5).length,0);
 trip.reset();trip.reset();assert.equal(trip.animal,null);assert.equal(trip.bodies().length,0);
});
test('A rider turning away can mount either flank without a snap, even at a very short approach',()=>{
 for(const hz of [20,30,60,120])for(const sign of [-1,1]){
  const {trip,board,tick,p}=yard(sign,hz,1.104);
  assert.ok(board());assert.equal(trip.spot?.side,sign);
  for(let n=0;n<4*hz&&!trip.seated;n++){
   const prev=p.heading;tick();
   assert.ok(turn(prev,p.heading)<=6.51/hz,'turn too fast at '+hz);
  }
  assert.ok(trip.seated);assert.deepEqual(p.pos,{x:0,z:0});
  assert.equal(trip.diagnostics().mounted,1);
 }
});
test('Riding alone owns world motion. Holding brake suppresses drive until the stick is released',()=>{
 const {p,a,trip,board,tick,act}=yard();
 assert.ok(board());tick(120);
 tick(65,trot);assert.equal(a.speed,4);assert.ok(a.z<-5);
 assert.equal(trip.controls(p.pos,trip.y)[0].label,'Parar e descer');
 tick(1,{...trot,brake:true});assert.ok(a.speed>0&&a.speed<4);
 const pos=a.z;
 tick(35,trot);assert.equal(a.speed,0);assert.ok(pos-a.z>1&&pos-a.z<1.8);
 const fixed=a.z;tick(24,trot);assert.equal(a.z,fixed);
 tick();tick(30,{...trot,z:1});assert.ok(a.z>fixed);
 assert.ok(trip.diagnostics().reversed>.5);assert.equal(trip.diagnostics().stops,1);
 assert.ok(act('mount:down'));assert.ok(act('mount:stay'));assert.equal(trip.phase,'ride');
 assert.ok(act('mount:down'));tick(140);
 assert.equal(trip.diagnostics().dismounted,1);assert.ok(!trip.active);
 assert.ok(Math.hypot(p.pos.x-a.x,p.pos.z-a.z)>.9);
 assert.equal(a.homeZ,a.z);assert.ok(a.care?.accompanied);assert.ok(!a.care?.leading);
});
test('Cancel restores the original side on foot. An interrupted descent restores the seat',()=>{
 const {p,a,trip,board,tick,act,street,notices}=yard(-1,30,1.48);
 const original={...p.pos};
 assert.ok(board());tick(39);assert.ok(trip.mount>0&&trip.mount<1);
 assert.ok(act('mount:cancel'));assert.equal(trip.controls(p.pos,trip.y).length,0);
 tick(57);assert.deepEqual(p.pos,original);assert.ok(!trip.active);
 assert.ok(board());tick(123);assert.ok(act('mount:down'));tick(32);
 assert.equal(trip.phase,'dismount');
 street.allowed=q=>q.phase!=='dismount';
 tick();assert.equal(trip.phase,'return');
 tick(60);assert.ok(trip.seated);assert.equal(trip.mount,1);assert.equal(a.x,p.pos.x);
 assert.equal(trip.diagnostics().interrupted,2);assert.equal(notices.length,1);
 assert.ok(act('mount:down'));tick(8);assert.equal(trip.phase,'ride');
 assert.ok(notices.at(-1)?.includes('Sem espaço'));
 street.allowed=()=>true;assert.ok(act('mount:down'));tick(106);assert.equal(trip.phase,'foot');
});
test('A stale offer cannot capture another animal. Pause freezes lateral transfer and the moving body',()=>{
 const {p,trip,street,board,tick}=yard();
 const offer=trip.offers(p.pos,2.5)[0];
 assert.equal(trip.use(offer.id+'0',p,2.5),false);
 street.allowed=()=>false;assert.equal(trip.use(offer.id,p,2.5),false);
 street.allowed=()=>true;assert.ok(board());
 for(const n of [23,96]){
  tick(n,trot);const previous=JSON.stringify([trip.diagnostics(),p]);
  for(let i=0;i<40;i++)trip.advance(0,p,trot);
  assert.equal(JSON.stringify([trip.diagnostics(),p]),previous);
 }
});


test('Cancel and retry by touch do not spin the whole animal towards its rider',()=>{
 const {a,trip,act,board,tick,p}=yard(-1,30,1.38);
 assert.ok(board());tick(39);assert.ok(act('mount:cancel'));tick(80);
 assert.equal(a.heading,0);assert.equal(a.speed,0);assert.deepEqual(p.pos,{x:-1.38,z:0});
 assert.ok(board());tick(120);assert.equal(trip.phase,'ride');
});
test('The map offers safe lateral stops, remembers a travelled animal and distinguishes the small map',async()=>{
 const {ridingPins,mountDestination}=await import('../src/riding-map.ts');
 const {a,trip,act,board,tick,p}=yard();
 const site={x:-2692,z:11960};
 assert.equal(ridingPins(trip,[],site,true)[0].label,'Pátio de Tibérias');
 assert.equal(ridingPins(trip,[],site,false)[0].label,'Pátio de Cafarnaum');
 const start=ridingPins(trip,[a],p.pos,true)[0];
 assert.equal(start.label,'Montar jumento');assert.ok(mountDestination(start));
 assert.ok(start.x>1&&start.x<1.8);
 assert.ok(board());tick(128);tick(45,trot);
 assert.deepEqual(ridingPins(trip,[a],p.pos,true),[]);
 assert.ok(act('mount:down'));tick(140);
 const end=ridingPins(trip,[a],p.pos,true)[0];assert.equal(end.label,'Voltar ao jumento');
 assert.ok(Math.hypot(a.x-end.x,a.z-end.z)>1);
 const [out]=ridingPins(trip,[],site,true);assert.equal(out.label,end.label);
 assert.equal(out.z,p.pos.z);assert.equal(out.x,p.pos.x);trip.reset();
 assert.notEqual(ridingPins(trip,[a],p.pos,true)[0].label,end.label);
});
test('Moving one animal does not supersede a different actor or spend water on the first input',async()=>{
 const {offerRideFirst}=await import('../src/riding-map.ts');
 const {p,care,trip}=yard();
 const mount=trip.offers(p.pos,2.5)[0];
 const bystander={...mount,id:'talk:other'};
 const others=care.targets(p.pos);
 const choices=[bystander,...others,mount];
 offerRideFirst(choices);offerRideFirst(choices);
 assert.deepEqual(choices,[bystander,mount,...others]);
});


test('Forward from a front-facing camera turns the donkey around. Pulling back behind the saddle allows a real reverse',()=>{
 const {a,trip,p,tick,board}=yard(1);
 assert.ok(board());tick(115);
 for(let i=0;i<99;i++)trip.advance(1/30,p,{...trot,z:1,allowReverse:false});
 assert.equal(trip.diagnostics().reversed,0);assert.ok(a.z>4);
 assert.ok(turn(a.heading,Math.PI)<.01);
 tick(34);
 for(let i=0;i<30;i++)trip.advance(1/30,p,{...trot,allowReverse:true});
 assert.ok(trip.diagnostics().reversed>.5);
});
