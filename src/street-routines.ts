import type {Vec2} from './missions.ts';
import {buildingPoint,rng,type Segment} from './world-layout.ts';
import {districtStreets,yards} from './districts.ts';
import type {Station} from './market-layout.ts';
import type {Resident,StreetPlan,Wardrobe} from './residents.ts';
import {headingTo} from './interactions.ts';
import {PEDESTRIAN_RADIUS,StreetSpace,squared,segmentDistance2} from './street-space.ts';
import {StreetNeighbours} from './street-neighbours.ts';
import {npcCrossesBox} from './npc-navigation.ts';

type Purpose=Resident['purpose'];
type Job={
  purpose:Purpose;vendor?:Station;watch?:Vec2;occupation?:number;wait?:number;
  route?:Vec2[];deck?:boolean;preferred?:number;
};
const tau=2*Math.PI;
const move=(a:Vec2,d:number,heading:number):Vec2=>({x:a.x+d*Math.sin(heading),z:a.z-d*Math.cos(heading)});
const place=(a:Vec2)=>({x:a.x,z:a.z});

// These are jobs in the settlement, not named figures in the episode.
// Pick distinct people and tunic dyes for the same trading group. Unavailable
// assets are omitted at source rather than replaced with unapproved geometry.
const vendors={bakery:1,fish:0,potter:2,fruit:3,grains:4,seat:-1,well:-1};
function wardrobe(models:readonly Wardrobe[],nearby:Resident[],p:Vec2,job:Job,random:()=>number){
  const fixed=job.vendor&&models.find(m=>m.id===vendors[job.vendor!.kind]);
  let model=fixed??models[0],best=-Infinity;
  const dyes=new Float32Array(8);
  for(const other of nearby)if(squared(other,p)<12**2)dyes[other.palette]+=24/(1+squared(other,p));
  if(!fixed)for(const m of models){
    let score=random()+(job.preferred===m.id?2:0);
    for(const r of nearby)if(r.model===m.id&&squared(r,p)<12**2)score-=44/(.3+squared(r,p));
    if(score>best){best=score;model=m;}
  }
  // Neighbours on opposite ends of a street can meet after the first
  // few steps. Include their stops before choosing a colour for this trip.
  for(const r of nearby)if(r.model===model.id){
    let closest=squared(r,p);
    for(const a of job.route??[p])for(const b of r.route)closest=Math.min(closest,squared(a,b));
    if(closest<12**2)dyes[r.palette]+=500/(1+closest);
  }
  let palette=0;
  best=-Infinity;
  for(let i=0;i<dyes.length;i++){
    const score=random()-dyes[i];
    if(score>best){best=score;palette=i;}
  }
  return {model,palette:job.vendor?.id===0?0:palette};
}

/**
 * Authored activities around the actual stops, with deterministic placement
 * on measured terrain. The sequence is the same at every graphics setting.
 * Movement is submitted as checked links between the stops, never as a
 * per-frame random walk. StreetSpace protects doors and the interaction side.
 */
export function planRoutines(plan:StreetPlan,models:readonly Wardrobe[],space:StreetSpace,bodies:StreetNeighbours){
  const people:Resident[]=[];
  if(!models.length)return people;
  const {homes,market,routes,harbor}=plan;
  const random=rng(14325),styles=rng(93487),nearby:Resident[]=[];
  const free=(p:Vec2,d=1.19)=>!bodies.blocked(p.x,p.z,d-PEDESTRIAN_RADIUS)&&space.clear(p,p);
  // Subject to space, a walk has one or two bends. At least the same
  // clearance is checked for the optional legs as for the first one.
  function walk(p:Vec2,direction:number,aim?:Vec2,short=false){
    const path=[place(p)];
    if(aim&&squared(p,aim)>1.7**2&&space.clear(p,aim))path.push(place(aim));
    for(let j=0;j<12&&path.length===1;j++){
      const a=direction+Math.PI*(j%2)+(random()-.5)*(j<5?.46:2.88);
      const len=2.3+random()*(j<8&&!short?12:4.4);
      const q=move(p,len,a);
      if(space.clear(p,q))path.push(q);
    }
    if(path.length>1&&random()<(short?.22:.78)){
      let heading=headingTo(p,path[1]);
      const bends=random()<.67?1:2;
      for(let i=0;i<bends;i++){
        const last=path[path.length-1],side=random()<.5?1:-1;
        for(let j=0;j<5;j++){
          const a=heading+side*(j%2?-1:1)*(.28+random()*(j<2?1.17:1.49));
          const q=move(last,1.65+random()*(short?2:4.4),a);
          if(squared(q,p)>2**2&&space.clear(last,q)){path.push(q);heading=a;break;}
        }
      }
    }
    return path;
  }
  function add(p:Vec2,heading:number,job:Job){
    const {model,palette}=wardrobe(models,bodies.collect(p,25,nearby),p,job,styles);
    const route=job.route??[place(p)],walk=route.length>1;
    const wait=job.wait??(walk&&random()<.31?random()*3.5:0);
    const y=job.deck?harbor!.deckHeight(p.x,p.z)!:space.height(p);
    const r:Resident={
      id:people.length,x:p.x,z:p.z,y,model:model.id,palette,occupation:job.occupation??Math.floor(styles()*8),
      heading:walk&&!wait?headingTo(p,route[1]):heading,height:(model.female?1.54:1.635)+styles()*.196,
      build:.87+styles()*.23,stride:styles()*tau,speed:0,look:0,gesture:'idle',
      time:0,phase:styles()*tau,lod:2,route,next:walk?1:0,station:job.vendor??null,
      wait,attention:0,greeted:false,stuck:0,pace:(model.senior?.67:.87)+styles()*.35,
      purpose:job.purpose,partner:null,watch:job.watch?place(job.watch):null,deck:!!job.deck,
      direction:1,detour:null,retry:0,
    };
    bodies.add(r);people.push(r);return r;
  }
  function pair(p:Vec2,q:Vec2,heading:number,occupation?:number,stay=false,preferred?:number){
    // Confirm that partners can turn to each other without a wall or a
    // counter between them. One visits the next lane before returning.
    if(squared(p,q)<1.22**2||!free(p,1.45)||!free(q,1.45)||!space.clear(p,q))return false;
    const purpose='conversation';
    const host=add(p,headingTo(p,q),{purpose,watch:q,occupation,preferred});
    const visitor=add(q,headingTo(q,p),{purpose,watch:p,route:stay?undefined:walk(q,heading,undefined,true),wait:5.5+random()*8});
    host.partner=visitor.id;visitor.partner=host.id;
    return true;
  }
  for(const s of market)if(s.merchant&&!bodies.blocked(s.merchant.x,s.merchant.z,.86)&&space.clear(s.merchant,s.merchant,true)){
    add(s.merchant,Math.PI-s.rot,{purpose:'vendor',vendor:s,watch:s.approach});
  }
  const bakery=market[0];
  if(bakery?.kind==='bakery'){
    const on=(x:number,z:number)=>buildingPoint(bakery,x,z);
    // Side queues, a visit at the corner and a crossing behind the stall.
    // The central aisle is reserved for the player and the arrival camera.
    pair(on(-3.24,-3.43),on(-1.81,-3.13),.65,0,true,2);
    pair(on(5.88,5.85),on(6.72,7.15),Math.PI,2,true);
    for(const side of [-1,1]){
      const p=on(side*2.07,side<0?1.94:1.69);
      if(!free(p))continue;
      const aim=on(side*3.81,1.92);
      const route=walk(p,headingTo(p,aim),aim,true);
      const bench=on(-3.18,.02);
      if(side<0&&route.length===1&&space.clear(p,bench))route.push(bench);
      add(p,headingTo(p,bakery),{purpose:'shopper',watch:bakery,route,
        wait:side<0?7.6:3.1,preferred:side<0?0:3});
    }
    const a=on(5.3,-7.72),b=on(-4.77,-7.72);
    if(free(a))add(a,headingTo(a,b),{purpose:'traveller',route:walk(a,headingTo(a,b),b),wait:0});
  }

  // Shoppers stop to examine a display from the side. In a busy yard the
  // centre of the well and all stall approach points are kept usable.
  for(const s of market){
    if(s===bakery||s.kind==='seat')continue;
    const yard=yards.some(y=>squared(y,s)<(y.radius+1)**2);
    if(!yard&&random()<.39)continue;
    const side=random()<.5?1:-1;
    for(let i=0;i<7;i++){
      const sign=i%2?-side:side;
      const p=buildingPoint(s,sign*(1.84+random()*.7),.91+random()*1.3);
      if(!free(p,1.4))continue;
      const a=Math.PI/2-s.rot+(sign<0?Math.PI:0);
      add(p,headingTo(p,s),{purpose:'shopper',watch:s,route:walk(p,a,undefined,true),wait:2.2+random()*8});
      break;
    }
  }
  for(const y of yards){
    const start=random()*tau;
    // People approaching the back of the stalls and waiting in the shade
    // occupy the open edge of the square. Groups do not fill the centre.
    for(let i=0;i<9;i++){
      const a=start+tau*(i+random()*.45)/9;
      for(let j=0;j<4;j++){
        const p=move(y,7.8+random()*5,a+.06*j);
        const q=move(p,1.32+random()*.39,a+(random()<.5?1:-1)*1.3);
        if(pair(p,q,a))break;
      }
    }
    for(let i=0;i<13;i++){
      const a=start+tau*(i+random()*.6)/13;
      for(let j=0;j<3;j++){
        const p=move(y,6.94+random()*9,a+.18*j);
        if(!free(p,1.92))continue;
        const d=a+(i%2===1?1:-1)*(Math.PI*.65+random()*.3);
        add(p,d,{purpose:'traveller',route:walk(p,d),wait:0});break;
      }
    }
  }

  // Work along the dry bank, centred on the measured landing approaches.
  // Sparse footprints keep the entire fishing apron and boat route clear.
  if(harbor){
    for(const [i,pier] of harbor.piers.entries()){
      const wait=()=>2+random()*4.2;
      for(const side of [-1,1]){
        for(let j=0;j<4;j++){
          const p={x:pier.x+side*(3.6+random()*3),z:pier.z-1.35-random()*2.6};
          const q=move(p,1.33+random()*.33,side*1.24);
          if(pair(p,q,side*Math.PI*.5,6))break;
        }
      }
      for(let j=0;j<(i===0?10:6);j++){
        const p={x:pier.x+(j%2?1:-1)*(1.6+random()*11),z:pier.z-1.2-random()*8};
        if(!free(p,1.88))continue;
        const d=(j%2?1:-1)*Math.PI*.47;
        add(p,headingTo(p,pier),{purpose:'shore',watch:pier,route:walk(p,d),occupation:j%2===0?6:3,wait:j%3?0:wait()});
      }
      // Leave the narrower pier, the central 1.1 metres and the last
      // 5.5 metres of each pier clear. This is real deck height, not DEM.
      if(pier.half<1.45)continue;
      const at=(side:number,d:number)=>({x:pier.x+side*(pier.half-.55),z:pier.z+d});
      const clear=(p:Vec2,q:Vec2)=>!harbor.barriers.some(b=>npcCrossesBox(p,q,b,PEDESTRIAN_RADIUS))&&
        !harbor.lamps.some(l=>Math.abs(l.x-p.x)<.66&&l.z>Math.min(p.z,q.z)-.6&&l.z<Math.max(p.z,q.z)+.6);
      for(let j=0;j<3;j++){
        const side=(j+i)%2===0?1:-1;
        for(const drift of [0,-.78,-1.68,-2.48]){
          const d=pier.length-5.9-j*7.1+drift;
          if(d<4.6)continue;
          const p=at(side,d);
          if(!clear(p,p)||harbor.deckHeight(p.x,p.z)==null||bodies.blocked(p.x,p.z,1.4))continue;
          const end=at(side,d-2.65),watch={x:p.x+side*2.5,z:p.z+.9};
          const route=j>0&&clear(p,end)?[p,end]:[p];
          add(p,headingTo(p,watch),{purpose:'shore',deck:true,occupation:6,watch,route,wait:wait(),preferred:j===0?0:undefined});
          break;
        }
      }
    }
  }

  // Alternate sides of the main route and let people continue into
  // the district lanes instead of moving on a single straight line.
  function lane(s:Segment,travel:boolean,errands=false){
    const dx=s.bx-s.ax,dz=s.bz-s.az,length=Math.hypot(dx,dz);
    if(length<3)return;
    const way=(at:number,off:number)=>({x:s.ax+(dx*at+dz*off)/length,z:s.az+(dz*at-dx*off)/length});
    const busy=errands&&travel;
    let n=0;
    for(let d=errands?2.3:4.2;d<length-1;d+=busy?2.6+random()*3.1:3.6+random()*4.3){
      const first=n++%2?-1:1;
      for(let attempt=0;attempt<(busy?5:errands?3:1);attempt++){
        const sign=attempt%2?-first:first,offset=sign*(1.06+random()*(errands?1.42:.59));
        const p=way(d,offset),end=d+sign*(busy?3.8+random()*4.6:5+random()*8);
        if(!free(p,busy?1.7:errands?2.05:1.85))continue;
        const angle=Math.atan2(dx,-dz)+(sign<0?Math.PI:0);
        const aim=way(Math.max(.8,Math.min(length-.8,end)),offset);
        if(errands){
          // Keep a through path on the same side of the street. Some
          // callers break their walk for a stall they can actually see.
          if(squared(p,aim)<3.5**2||!space.clear(p,aim))continue;
          const stall=market.find(m=>m.merchant&&squared(m.approach,p)<4.2**2&&!space.blocked(p,m.approach,true));
          const route=[place(p),aim];
          if(stall)add(p,headingTo(p,stall),{purpose:'shopper',watch:stall,route,wait:1.5+random()*4.3});
          else add(p,angle,{purpose:'traveller',route,wait:0});
        }else{
          const route=walk(p,angle,aim);
          if(route.length>1)add(p,angle,{purpose:'traveller',route,occupation:travel?5:undefined});
        }
        break;
      }
    }
  }
  for(const s of routes)lane(s,true);
  for(const s of districtStreets)lane(s,false);

  for(const h of homes){
    const b=h.plan,count=random()<.48?2:1;
    for(let k=0;k<count;k++)for(let j=0;j<9;j++){
      const x=(j%2?-1:1)*(1.1+random()*b.w*.31),z=b.d/2+1.08+random()*3.11;
      const p=buildingPoint(b,x,z),a=-b.rot+Math.PI/2;
      if(!free(p,1.41))continue;
      if(count===2&&k===0&&random()<.24&&pair(p,move(p,1.53,a),a,7)){k++;break;}
      const route=walk(p,a);
      // A failed route must never leave someone staring at the wall.
      add(p,route.length>1?headingTo(p,route[1]):Math.PI-b.rot,{purpose:'neighbour',route});
      break;
    }
  }
  // Fill only the remaining gaps on the village roads. The lakeside
  // mission beyond the beach keeps its quieter character.
  for(const s of districtStreets)lane(s,false,true);
  const [bx,bz]=plan.terrain.meta.points.beach;
  for(const s of routes){
    lane(s,true,true);
    if(s.bx===bx&&s.bz===bz)break;
  }
  // Add local errands last. Existing walks, vendor identities and family
  // meetings elsewhere remain stable when a street or jetty is rebuilt.
  function errand(route:Vec2[],job:Job){
    const p=route[0];
    if(!free(p,1.15))return;
    for(let i=1;i<route.length;i++)if(!space.clear(route[i-1],route[i]))return;
    const gaze=job.watch??route[1];
    if(gaze)add(p,headingTo(p,gaze),{...job,route});
  }
  if(bakery?.kind==='bakery'){
    // Gaps on both sides of the counter. The porter can pass down the
    // short lane behind the awning without crossing the bread exchange.
    const on=(x:number,z:number)=>buildingPoint(bakery,x,z);
    errand([on(-3.65,1.03)],{purpose:'shopper',watch:bakery,preferred:8});
    errand([on(-1.76,.32)],{purpose:'shopper',watch:bakery,preferred:6});
    errand([on(1.81,.42),on(1.74,-4.35),on(2.63,-5.96)],
      {purpose:'shopper',watch:bakery,occupation:3,preferred:7,wait:.28});
    errand([on(1.82,5.47),on(3.93,5.30)],{purpose:'shopper',watch:bakery,occupation:0,preferred:5,wait:2.37});

    // Two neighbours in the shade across the road. People coming from
    // the northern courtyards pause behind the potter's table.
    const {start}=plan.terrain.meta.points;
    const at=(x:number,z:number)=>({x:start[0]+x,z:start[1]+z});
    pair(at(-2.14,3.58),at(-3.57,3.61),-Math.PI/2,7,true);
    pair(at(-3.58,-6.65),at(-2.23,-6.28),0,3);
    errand([at(-.6,-6.55),at(.1,-8.91),at(2.5,-9.49),at(4.55,-9.9)],
      {purpose:'traveller',occupation:5,wait:0});
    errand([at(-1.11,-10.36),at(-.25,-8.06),at(3.67,-8.45)],
      {purpose:'traveller',occupation:1,wait:1.94});
  }
  // On the water side, basket carriers wait next to their work. Feet
  // stay on the raised walkway, outside both the gangway and end stop.
  if(harbor){
    for(const [i,pier] of harbor.piers.entries()){
      const land=(x:number,d:number)=>({x:pier.x+x,z:pier.z-d});
      pair(land(4.63,1.17),land(6.01,.83),Math.PI/2,6);
      errand([land(-2.49,.91),land(-6.68,1.35),land(-9.47,2.52)],
        {purpose:'shore',watch:pier,occupation:6,wait:i?1.5:0});
      if(pier.half<1.45)continue;
      const deck=(side:number,d:number)=>({x:pier.x+side*(pier.half-.55),z:pier.z+d});
      const stops=i===0?[[-1,22.68,19.27],[-1,6.06,10.67]]:[[1,20.66,17.52],[-1,12.87,16.84]];
      for(const [side,d,end] of stops){
        const p=deck(side,d),q=deck(side,end);
        if(Math.max(d,end)>pier.length-5.5||harbor.deckHeight(p.x,p.z)==null||
           harbor.deckHeight(q.x,q.z)==null||harbor.barriers.some(b=>npcCrossesBox(p,q,b,PEDESTRIAN_RADIUS))||
           harbor.lamps.some(l=>segmentDistance2(l,p,q)<.66**2)||bodies.blocked(p.x,p.z,1.37))continue;
        const watch={x:p.x+side*2.2,z:p.z+1.39};
        add(p,headingTo(p,watch),{purpose:'shore',deck:true,occupation:6,watch,route:[p,q],wait:2.8+i*.57});
      }
    }
  }
  // Additional errands are appended after the original cast. A new stall
  // visit must not change an established vendor, neighbour or saved greeting.
  if(plan.towns?.length){
    // Stay beside the counter. StreetSpace reserves the merchant, exchange
    // approach, doorway, and the path of the reverse angle camera.
    function visit(s:Station){
      for(const side of [-1,1]){
        for(let i=0;i<7;i++){
          const p=buildingPoint(s,side*(1.82+random()*.76),.91+random()*1.47);
          if(!free(p,1.27))continue;
          let end:Vec2|undefined;
          for(let j=0;j<8;j++){
            const q=buildingPoint(s,side*(1.14+random()*4.58),4.9+random()*5.8);
            if(squared(p,q)>3**2&&space.clear(p,q)){end=q;break;}
          }
          if(!end)continue;
          add(p,headingTo(p,s),{purpose:'shopper',watch:s,route:[place(p),end],
            occupation:s.kind==='bakery'?3:s.kind==='fruit'?0:Math.floor(random()*8),wait:1.2+random()*6});
          break;
        }
      }
    }
    function gathering(center:Vec2,groups:number,arrivals:number){
      const turn=random()*tau;
      for(let i=0;i<groups;i++){
        const a=turn+i*2.4;
        for(let j=0;j<9;j++){
          const bearing=a+j*.24;
          const p=move(center,4.1+random()*(j>4?8.1:5.5),bearing);
          const q=move(p,1.29+random()*.32,bearing+1.29);
          if(pair(p,q,bearing,undefined,i%3===1))break;
        }
      }
      for(let i=0;i<arrivals;i++){
        const angle=turn+i*2.4;
        for(let j=0;j<9;j++){
          const a=angle+(random()-.5)*1.86;
          const p=move(center,3.3+random()*(i%3?10:15),a);
          if(!free(p,1.54))continue;
          const q=move(p,3.58+random()*7.6,a+(random()<.5?1:-1)*(1.13+random()*1.59));
          // Keep a gap at the arrival point. The other walkers can cross
          // the open edges of the square in both directions.
          if(segmentDistance2(center,p,q)<2**2||!space.clear(p,q))continue;
          const stall=market.find(s=>s.merchant&&squared(s,p)<4**2&&!space.blocked(p,s.approach,true));
          add(p,stall?headingTo(p,stall):headingTo(p,q),stall?
            {purpose:'shopper',watch:stall,route:[place(p),q],wait:random()*5.2}:
            {purpose:'traveller',route:[place(p),q],wait:0});
          break;
        }
      }
    }
    if(bakery?.kind==='bakery'){
      visit(bakery);
      gathering(buildingPoint(bakery,0,4.12),4,11);
      for(const court of yards)gathering(court,2,6);
    }
    for(const {center,streets} of plan.towns){
      for(const station of market)if(station.kind!=='seat'&&squared(station,center)<11**2)visit(station);
      gathering(center,6,22);
      // Walk along the axis of the inhabited part of a lane. The worn
      // centre remains free for the hero and the doors stay available.
      for(const {points} of streets){
        const first=random()<.5?0:1;
        for(let i=first;i<points.length-1;i+=2){
          const a=points[i],b=points[i+1],d=Math.sqrt(squared(a,b));
          if(d<6)continue;
          const same=random()<.5;
          const u=same?a:b,v=same?b:a,bearing=headingTo(u,v);
          const offset=.92+random()*.32;
          const p=move(move(u,1.5,bearing),offset,bearing+Math.PI/2);
          const q=move(move(v,-1.5,bearing),offset,bearing+Math.PI/2);
          if(free(p,1.72)&&space.clear(p,q))
            add(p,bearing,{purpose:'traveller',route:[place(p),q],wait:random()<.2?random()*3:0});
        }
      }
    }
  }
  return people;
}
