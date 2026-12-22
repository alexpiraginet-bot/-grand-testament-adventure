import { test } from "node:test";
import assert from "node:assert/strict";
import { followsHere, returnMode, returnReading, tripInTab, type Trip } from "../src/return-trip.ts";

function fakeTab() {
  const fields = new Map<string,string>();
  return {
    getItem: (k:string) => fields.get(k) ?? null,
    setItem: (k:string, v:string) => { fields.set(k,v); },
    removeItem: (k:string) => { fields.delete(k); },
  };
}
const visit:Trip={profile:"a",mode:"exploration"},story:Trip={profile:"a",mode:"story"};

test("the east gate leads back to the original activity once, even with two resumable saves",()=>{
  for (const trip of [visit,story]) {
    const tab=fakeTab(), page=()=>tripInTab("/jogo/",()=>tab);
    assert.equal(page().arrive("galileia"),null);
    page().depart("templo",trip);
    const there=page().arrive("templo");
    assert.deepEqual(there,trip);
    page().depart("galileia",there!);
    const back=page().arrive("galileia");
    assert.equal(returnMode(back,"a",true,true),trip.mode);
    assert.equal(page().arrive("galileia"),null);
  }
});

test("the journey keeps a passage opened before departure only for the same mission",()=>{
  for(const step of [0,1,2]) {
    const tab=fakeTab(),flow=tripInTab("/jogo/",()=>tab);
    flow.depart("templo",{...story,readStep:step});
    flow.depart("galileia",flow.arrive("templo")!);
    const back=flow.arrive("galileia")!;
    assert.equal(returnReading(back,step),step);
    assert.equal(returnReading(back,step+1),-1);
    assert.equal(returnReading(back,step-1),-1);
    assert.equal(flow.arrive("galileia"),null);
  }
});

test("an unread step, free exploration or bad reading data never opens a mission",()=>{
  const tab=fakeTab(),flow=tripInTab("/",()=>tab);
  for(const trip of [story,{...visit,readStep:0},{...story,readStep:-1},{...story,readStep:.5}]) {
    flow.depart("templo",trip);
    const got=flow.arrive("templo")!;
    assert.equal(got.readStep,undefined);
    assert.equal(returnReading(got,0),-1);
  }
});

test("no auto-resume for the episode list, a different profile or a missing checkpoint",()=>{
  assert.equal(returnMode(null,"a",true,true),null);
  assert.equal(returnMode(visit,"b",true,true),null);
  assert.equal(returnMode(story,"b",true,true),null);
  assert.equal(returnMode(visit,"a",false,true),null);
  assert.equal(returnMode(story,"a",true,false),null);
  const tab=fakeTab(),flow=tripInTab("/",()=>tab);
  flow.depart("templo",visit);
  assert.deepEqual(flow.arrive("templo"),visit);
  assert.equal(flow.arrive("galileia"),null);
});

test("interrupted journeys, other installs and other tabs cannot claim a return",()=>{
  const tab=fakeTab(),here=tripInTab("/jogar/a/",()=>tab);
  here.depart("templo",story);
  assert.equal(tripInTab("/jogar/b/",()=>tab).arrive("templo"),null);
  assert.equal(tripInTab("/jogar/a/",fakeTab).arrive("templo"),null);
  assert.equal(here.arrive("galileia"),null);
  assert.equal(here.arrive("templo"),null);
});

test("the ordinary menu remains available with blocked, damaged or unknown tab data",()=>{
  const blocked=tripInTab("/",()=>{throw new Error("storage blocked")});
  assert.doesNotThrow(()=>blocked.depart("templo",visit));
  assert.equal(blocked.arrive("templo"),null);
  for(const value of ["{","null","[]",'{"to":"templo","profile":"a","mode":"restart"}',
    '{"to":"templo","profile":7,"mode":"story"}','{"to":"templo","profile":"","mode":"story"}']) {
    const tab=fakeTab(),flow=tripInTab("/",()=>({...tab,getItem:()=>value}));
    assert.equal(flow.arrive("templo"),null);
  }
});

test("a plain tap, click or controller activation travels in this tab, modified clicks do not",()=>{
  const click={button:0,defaultPrevented:false,ctrlKey:false,metaKey:false,shiftKey:false,altKey:false};
  assert.equal(followsHere(click),true);
  for(const key of ["ctrlKey","metaKey","shiftKey","altKey","defaultPrevented"]) {
    assert.equal(followsHere({...click,[key]:true}),false);
  }
  for(const button of [1,2,3]) assert.equal(followsHere({...click,button}),false);
})
