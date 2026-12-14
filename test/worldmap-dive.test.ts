import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {DIVE_PIN,DIVE_TERMS,diveAt,diveStop} from '../src/worldmap-dive.ts';
import {fisherBearing,matchesPlace,projectMap,vesselView} from '../src/worldmap.ts';
import {distance} from '../src/cartography.ts';
import {fishingAt,pierAt,vesselAt} from '../src/cartography-ink.ts';
import {PIER_SITES} from '../src/harbor-pier.ts';
import {VisitCheckpoint} from '../src/visit-checkpoint.ts';

const read=(suffix='')=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+suffix+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read(),decodeHeights(read('-heights')));
const pier=PIER_SITES[0],tip={x:pier.x,z:pier.z+pier.length};

test('the optional dive landmark is in deep water 40 m south of the first pier',()=>{
  assert.equal(diveStop(false,terrain,60),null);
  assert.equal(diveStop(true,terrain,terrain.size/2),null);
  assert.equal(diveStop(true,terrain,60),DIVE_PIN);
  assert.equal(DIVE_PIN.label,'Fundo de pedra');
  assert.equal(fisherBearing(tip,DIVE_PIN),'Sul');assert.equal(distance(tip,DIVE_PIN),40);
  assert.ok(Math.abs(terrain.heightAt(DIVE_PIN.x,DIVE_PIN.z)+4)<.05);
  const changed=new Terrain(terrain.meta,decodeHeights(read('-heights')));
  changed.heightAt=()=>-3.1;assert.equal(diveStop(true,changed,60),null);
  changed.heightAt=()=>-3.11;assert.equal(diveStop(true,changed,60),DIVE_PIN);
});

test('both search boxes can find the rock bottom without matching boats, docks or terraces',()=>{
  for(const q of ['mergulho','  MERGULHAR ','pedra fundo','fundo de pedra','agua livre','mergul']){
    assert.ok(matchesPlace(q,DIVE_TERMS),q);
  }
  for(const q of ['barco','cais','Zebedeu','canal','terraço','pescador','leme']){
    assert.equal(matchesPlace(q,DIVE_TERMS),false,q);
  }
});

test('a saved swimming destination stays fixed beside a passing hull, a berth and a basket',()=>{
  let raw='';
  const slot={getItem:()=>raw,setItem:(_:string,value:string)=>{raw=value;}};
  const checkpoint=new VisitCheckpoint(terrain.size,60);
  checkpoint.bind('swimmer',slot);
  assert.equal(checkpoint.save({pos:tip,heading:0,yaw:0,pitch:0,port:null,mark:DIVE_PIN},false),true);
  checkpoint.bind('swimmer',slot);
  const mark=checkpoint.current!.mark!;
  assert.notEqual(mark,DIVE_PIN);assert.equal(diveAt(mark),DIVE_PIN);
  assert.equal(diveAt(null),null);assert.equal(diveAt({...mark,x:mark.x+.1}),null);
  const boat={...mark,label:'Veleiro Garça'};
  assert.equal(diveAt(boat),null);assert.equal(vesselAt(mark,[boat]),null);
  assert.equal(pierAt(mark,[{...mark,label:'Embarque · Garça',id:2,kind:'board'}]),null);
  assert.equal(fishingAt(mark,{...mark,label:'Cesto de junco',stage:'accepted',objective:'',guidance:''}),null);
});

test('the two ends of the swim bearing fit a compact screen',()=>{
  for(const size of [3072,30720])for(const [width,height] of [[268,204],[320,257],[390,380],[800,520]]){
    const frame=vesselView({size,width,height,center:tip,zoom:1,village:true},tip,DIVE_PIN);
    for(const p of [tip,DIVE_PIN]){
      const {x,y}=projectMap(frame).screen(p);
      assert.ok(x>=86&&x<=width-86&&y>=65&&y<=height-65);
    }
  }
});
