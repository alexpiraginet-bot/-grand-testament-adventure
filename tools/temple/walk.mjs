// No writes to position, clock, view, door, Rapier, mission state or inventory.
// Use the current footprint only as a navigator. The driver steers through the look
// control and uses W, Shift, E, S and the real menu.
export async function walkEpisode(temple, input, capture, log=console.log) {
  const g=temple.game, h=g.hero, cam=temple.cam, s=g.state, l=g.layout;
  const {move,look,frame,act,resume}=input;
  let metres=0, frames=0, opened=0;
  const tick=async()=>{
    const x=h.x,z=h.z;
    await frame();
    const d=Math.hypot(h.x-x,h.z-z);
    if(d>1.2)throw Error('unexpected displacement '+d);
    metres+=d;frames++;
    if(temple.entry)opened=Math.max(opened,temple.entry().open);
  };
  const pause=async seconds=>{const until=s.time+seconds;let i=0;while(s.time<until&&s.phase!=='done'){await tick();if(++i>5000)throw Error('paused');}};
  const when=async(fn,cap=6)=>{let time=s.time,i=0;while(!fn()){await tick();if(s.time-time>cap||++i>2200)throw Error('timeout '+g.mission.id+' '+s.phase+' '+s.target)}};
  const angle=t=>Math.atan2(Math.sin(t),Math.cos(t));
  const snap=async(name)=>{
    const out={name,x:+h.x.toFixed(3),z:+h.z.toFixed(3),yaw:+cam.yaw.toFixed(2),t:+s.time.toFixed(2),metres:+metres.toFixed(2),action:s.target,phase:s.phase,mission:g.mission.id,done:s.turned.length,opened};
    log('STEP',out);await capture(name,out);
  };
  const distance=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);
  const aim=async(yaw,pitch=.2)=>{
    let i=0;
    while((Math.abs(angle(yaw-cam.yaw))>.009||Math.abs(cam.pitch-pitch)>.012)&&i++<24){
      look(Math.max(-.42,Math.min(.42,angle(yaw-cam.yaw))),pitch-cam.pitch);await tick();
    }
    if(Math.abs(angle(yaw-cam.yaw))>.04)throw Error('view did not turn '+cam.yaw+' '+yaw);
  };
  // Rasterize a fresh 20 cm walk grid. Discs grow by the avatar radius.
  function path(goal,radius,margin){
    const C=241,H=206,L=C*H,xof=k=>(k%C-110)*.2,zof=k=>((k/C|0)-75)*.2,cell=(x,z)=>Math.round(x*5)+110+C*(Math.round(z*5)+75);
    const parent=new Int32Array(L),q=new Int32Array(L);
    const obstacles=[...g.physics.obstacles(),...g.people.bodies(),...l.columns.map(c=>({x:c.x,z:c.z,r:.60}))];
    for(const obj of obstacles){
      const rad=obj.r+.32+margin;
      for(let j=Math.max(0,Math.floor(75+5*(obj.z-rad)));j<=Math.min(H-1,75+5*(obj.z+rad));j++)
        for(let i=Math.max(0,Math.floor(110+5*(obj.x-rad)));i<=Math.min(C-1,110+5*(obj.x+rad));i++)
          if(((i-110)*.2-obj.x)**2+((j-75)*.2-obj.z)**2<rad**2)parent[j*C+i]=-1;
    }
    const from=cell(h.x,h.z);q[0]=from;parent[from]=-2;
    let n=1,j=0,best=Infinity,chosen=from;
    while(n>j){
      const k=q[j++],x=xof(k),z=zof(k),d=Math.hypot(x-goal.x,z-goal.z);
      if(d<best){best=d;chosen=k;}
      if(d<=radius)break;
      for(const stride of [1,-1,C,-C,C-1,C+1,-C+1,-C-1]){
        const a=k+stride;
        if(parent[a]!==0)continue;
        const ax=xof(a),az=zof(a);
        if(Math.abs(ax)>21.56||Math.abs(az)>14.56){
          if(!(az>14.4&&az<=24.5&&Math.abs(ax)<=2.19||ax>21.4&&ax<=24.68&&Math.abs(az+2)<=1.99))continue;
        }
        parent[a]=k;q[n++]=a;
      }
    }
    const steps=[];
    for(let k=chosen;k!==from&&k>0;k=parent[k])steps.push({x:xof(k),z:zof(k)});
    return {steps:steps.reverse(),best};
  }
  const go=async(goal,radius=.38,stop=()=>false)=>{
    const here=s.time;let last=s.time,anchor={x:h.x,z:h.z},small=false;
    try{
      while(!stop()&&distance(h,goal)>radius){
        if(s.time-here>28)throw Error('journey timeout '+JSON.stringify([h,goal]));
        const remaining=distance(h,goal);
        let result=path(goal,Math.max(.12,radius-.2),small ? .005 : .092);
        if(!result.steps.length||result.best>radius+.18)result=path(goal,radius-.22,.006);
        if(distance(anchor,h)>.16){anchor={x:h.x,z:h.z};last=s.time;small=false;}
        if(s.time-last>.47)small=true;
        const stuck=s.time-last;
        if(stuck>4)throw Error('blocked '+JSON.stringify([h,goal,result.best,s.target]));
        const pt=result.steps[Math.min(3,result.steps.length-1)]??goal;
        const a=Math.atan2(pt.x-h.x,h.z-pt.z)+(stuck>.8?(Math.floor(stuck*2)%2 ? .78 : -.92):0);
        const d=angle(a-cam.yaw);
        look(d,.20-cam.pitch);
        move('W',remaining-radius>1.7);
        const until=s.time+(remaining-radius<.6 ? .017 : .066);
        do{await tick();}while(s.time<until&&!stop()&&distance(h,goal)>radius);
      }
    }finally{move('');}
    await tick();
  };
  await pause(.27);await snap('01-entrada');
  move('S',true);await when(()=>h.z>=24.32,2);move('');await pause(.18);
  if(!g.atLookout||h.z>24.501)throw Error('south');
  await act();await when(()=>Math.cos(cam.yaw)<-.999,3);await pause(.78);await snap('02-jerusalem');
  await act();await when(()=>Math.cos(cam.yaw)>.999,3);await pause(.6);
  move('W',true);await when(()=>g.inside,5);move('');await pause(.25);await snap('03-patio');
  await when(()=>g.mission.id==='mesas');
  for(const id of ['mesa1','mesa2','mesa5','mesa4','mesa3','cadeira1','cadeira2','cadeira3','cadeira4']){
    const obj=g.targets().find(t=>t.id===id);
    const ready=()=>s.target===id&&s.promptVisible;
    if(id==='mesa2'||id==='mesa4') {
      const piece=l.tables.find(o=>o.id===id);
      const side=Math.sign((h.z-piece.z)*Math.cos(piece.yaw)-(h.x-piece.x)*Math.sin(piece.yaw))||1;
      await go({x:piece.x-Math.sin(piece.yaw)*side*1.14,z:piece.z+Math.cos(piece.yaw)*side*1.14},.185);
    } else await go(obj.pos, obj.reach-.23,ready);
    await when(ready,6);
    await aim(Math.atan2(obj.pos.x-h.x,h.z-obj.pos.z),obj.kind==='mesa' ? .335 : .41);
    await pause(.25);
    if(id==='mesa1'||id==='cadeira1')await snap(id==='mesa1'?'04-mesa':'09-cadeira');
    if(!ready())throw Error('action not ready: '+id);
    await act();await when(()=>s.phase==='windup'||s.turned.includes(id),1.5);
    if(id==='mesa1'){await pause(.36);await snap('05-maos');}
    await when(()=>s.turned.includes(id));
    await pause(.33);
    if(id==='mesa1')await snap('06-moedas');
    if(id==='mesa5'){
      await go({x:19,z:-2},.44);
      await aim(Math.PI/2,.12);
      move('W',true);await when(()=>h.x>24.54,7);move('');await pause(.2);
      if(!g.atExit||h.x>24.681)throw Error('east');
      await snap('07-portao');await act();await resume();
      await go({x:15.8,z:-2},.55);
    }
    if(id==='mesa3'){await when(()=>g.mission.id==='cadeiras');await snap('08-mesas');}
  }
  await when(()=>g.mission.id==='palavra');
  await go({x:0,z:2},1);
  await aim(Math.PI-.2,.11);await snap('10-atrio');
  await act();await when(()=>s.phase==='line');
  await pause(.32);await snap('11-palavra');
  await when(()=>s.phase==='done',18);
  if(s.turned.length!==9||metres<72)throw Error('episode incomplete');
  const result={turned:s.turned,frames,seconds:s.time,metres,opened,tilts:l.tables.map(p=>+g.physics.tilt(p.id).toFixed(2))};
  log('WALKED',result);return result;
}
