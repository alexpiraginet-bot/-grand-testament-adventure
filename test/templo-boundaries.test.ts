import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { COURT, temploLayout, walkable } from "../src/templo/layout.ts";
import { courtOrbit } from "../src/templo/camera.ts";
import { TemploGame } from "../src/templo/game.ts";
import { TemplePeople } from "../src/templo/people.ts";
import type { TemploData } from "../src/templo/missions.ts";

const ep = JSON.parse(readFileSync(new URL("../src/data/templo.json", import.meta.url), "utf8")) as TemploData;
const layout = temploLayout(ep.nivel);
test("the empty south plain is unreachable. Each accessible corridor ends at visible masonry or a working door", async()=>{
  const g = await TemploGame.create(ep);
  try {
    g.begin();
    for(const hz of [12,30,60,120]){
      for(let i=0;i<32;i++){
        const yaw=i*Math.PI/16;
        Object.assign(g.hero, COURT.start);
        for(let n=0;n<hz*4;n++){
          g.walk(Math.sin(yaw)*4.4,Math.cos(yaw)*4.4,1/hz);
          assert.ok(walkable(layout,g.hero));
          if(g.hero.z>14.68) assert.ok(Math.abs(g.hero.x)<=2.28+1e-6);
          if(g.hero.x>21.68) assert.ok(Math.abs(g.hero.z+2)<=2.08+1e-6);
          assert.ok(g.hero.z<=24.5 && g.hero.x<=24.68);
        }
        if(i===0) assert.ok(g.atLookout && g.hero.z>24.32);
      }
    }
    Object.assign(g.hero,{x:19,z:-2});
    for(let i=0;i<70;i++)g.walk(4.4,0,1/30);
    assert.ok(g.atExit && g.hero.x>=24.55 && g.hero.x<=24.68);
    assert.ok(g.hero.speed < .01, "standing still against the closed door");
    assert.equal(g.offerJourney(2, 0),false);
    assert.equal(g.offerJourney(-2, 1),false);
    assert.equal(g.offerJourney(2, 1),true);
    g.declineJourney();
    assert.equal(g.offerJourney(2, 1),false, "do not insist if the player stays");
    for(let i=0;i<15;i++)g.walk(3,2,1/30);
    assert.ok(Math.abs(g.hero.speed - 2)<.02 && Math.cos(g.hero.heading)<-.99, "slide at walking pace along the door");
    for(let i=0;i<30;i++)g.walk(-4.4,0,1/30);
    assert.ok(!g.atExit && g.hero.x<21,"can return to the court without leaving the region");
    g.offerJourney(0, 0);
    for(let i=0;i<55;i++)g.walk(4.4,0,1/30);
    assert.ok(g.offerJourney(1,1), "returning to the gate is a new choice");
  } finally {g.dispose();}
});
test("the camera boom respects both doorways, the walls and the colonnade, including a sudden half-turn",()=>{
  const samples=[{x:0,z:21.5},{x:2.28,z:16.4},{x:-2.28,z:15.2},{x:2.31,z:14.68},{x:21.68,z:-5},
    {x:24.66,z:-2},{x:22.9,z:-3.98},{x:21.68,z:-14.68},{x:-21.68,z:8},{x:16.51,z:-10.5},{x:-18.5,z:0}];
  for(const p of samples)for(let i=0;i<144;i++){
    assert.ok(walkable(layout,p));
    const yaw=i*Math.PI/72;
    const view=courtOrbit(layout,p,yaw,.2,4.5,4.5,1/15);
    assert.ok(view.reach>=0&&view.reach<=4.5);
    for(let k=1;k<=20;k++){
      const x=p.x+(view.x-p.x)*k/20,z=p.z+(view.z-p.z)*k/20;
      assert.ok(x>-22&&z>-15);
      assert.ok(!(z>=15&&z<=16.15&&Math.abs(x)>2.6));
      assert.ok(!(x>=22&&x<=23&&Math.abs(z+2)>2.4));
      for(const c of layout.columns)assert.ok((c.x-x)**2+(c.z-z)**2>.49**2);
    }
  }
});
test("a player watching the gate does not jam the procession",()=>{
  for(const x of [21.65,23.5,24.68])for(const z of [-4,-3,-2,-1,0]){
    const people=new TemplePeople(layout);
    const hero={x,z};
    people.finale(hero);
    for(let i=0;i<45*20;i++)people.update(.05,hero,[]);
    assert.equal(people.remaining(["cambista","vendedor","comprador"]),0);
  }
});
