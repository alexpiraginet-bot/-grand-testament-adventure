import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {VISIT_BOAT_LABEL} from '../src/visit-boat.ts';
import {regionPlaces} from '../src/places.ts';
import {constrainMap,episodeShore,mapScaleBar,matchesFleet,pierView,projectMap,vesselView,zoomMap,type MapView,type PierMapTask} from '../src/worldmap.ts';
import {fishingLead} from '../src/lake-basket.ts';
import {pierPlans,pierPoint,PORT_SITES} from '../src/lake-voyage-ports.ts';
import {fishingAt,pierAt,pierPlanAt,vesselAt} from '../src/cartography-ink.ts';

const view:MapView={width:800,height:600,size:3072,zoom:1,center:{x:0,z:0}};
const close=(a:number,b:number)=>assert.ok(Math.abs(a-b)<1e-8,`${a} != ${b}`);

test('world map keeps the radar orientation, real extent and reversible metre projection',()=>{
  const p=projectMap(view);
  assert.deepEqual(p.screen({x:0,z:0}),{x:400,y:300});
  assert.ok(p.screen({x:100,z:0}).x>400);assert.ok(p.screen({x:0,z:-100}).y<300);
  for(const point of [{x:-1536,z:-1536},{x:1536,z:1536},{x:-204.5,z:433.8}]){
    const round=p.world(p.screen(point));close(round.x,point.x);close(round.z,point.z);
  }
  close(p.screen({x:1536,z:0}).x-p.screen({x:-1536,z:0}).x,552);
});

test('fit resets centre and zoomed pan cannot lose the region beyond its bounds',()=>{
  const fitted=constrainMap({...view,center:{x:99999,z:-99999},zoom:.1});
  assert.equal(fitted.zoom,1);assert.equal(Math.abs(fitted.center.x),0);assert.equal(Math.abs(fitted.center.z),0);
  const bounded=constrainMap({...view,center:{x:99999,z:-99999},zoom:99});assert.equal(bounded.zoom,8);
  const p=projectMap(bounded),topLeft=p.world({x:24,y:24}),bottomRight=p.world({x:776,y:576});
  assert.ok(topLeft.x>=-1536&&topLeft.z>=-1536);assert.ok(bottomRight.x<=1536&&bottomRight.z<=1536);
});

test('zoom preserves the cursor world point while panning and zooming remain purely view state',()=>{
  const original={...view,zoom:3,center:{x:-100,z:200}},before=JSON.stringify(original),anchor={x:430,y:250};
  const at=projectMap(original).world(anchor),next=zoomMap(original,4.5,anchor),after=projectMap(next).world(anchor);
  close(at.x,after.x);close(at.z,after.z);assert.equal(JSON.stringify(original),before);
  assert.equal(zoomMap(original,100).zoom,8);assert.equal(zoomMap(original,.1).zoom,1);
});

test('scale bar derives its metric length from the actual projection at every zoom',()=>{
  for(const zoom of [1,1.5,4,8]){
    const ppm=projectMap({...view,zoom}).pixelsPerMetre,bar=mapScaleBar(ppm);
    close(bar.pixels,bar.metres*ppm);assert.ok(bar.pixels>0&&bar.pixels<=110);assert.ok(bar.metres>0);
  }
  assert.throws(()=>mapScaleBar(0));assert.throws(()=>mapScaleBar(Number.NaN));
});

test('a saved boat marker follows its moving hull without claiming the port or a nearby activity',()=>{
  const old={x:12,z:351,label:'Veleiro Garça'};
  const current={...old,x:17,z:355},anchor={x:8,z:351,label:'Barco de pesca fundeado'};
  const fleet=[current,anchor];
  assert.equal(vesselAt(old,fleet),current);
  assert.equal(vesselAt({...old,label:anchor.label},fleet),anchor);
  assert.equal(vesselAt({...anchor,label:'Porto de Cafarnaum'},fleet),null);
  assert.equal(vesselAt({...anchor,label:'Barco de pesca'},fleet),null);
  assert.equal(vesselAt(old,[]),null);
  assert.equal(vesselAt(null,fleet),null);
});

test('the visit keeps the episode bank independent of the rowing boat and its live permission',()=>{
  const data=(file:string)=>JSON.parse(readFileSync(new URL('../'+file,import.meta.url),'utf8'));
  const ep=data('src/data/mc-pescadores.json'),meta=data('public/world/cafarnaum.json');
  const original=regionPlaces(meta,ep,()=>0,60).find(p=>p.id==='barco')!;
  const {barco_margem:bank,barco}=meta.points;
  const shore=episodeShore(true,ep.id,bank)!;
  assert.deepEqual(shore,{x:original.x,z:original.z,label:'Margem · Zebedeu'});
  assert.equal(episodeShore(false,ep.id,bank),null);
  assert.equal(episodeShore(true,'another-episode',bank),null);
  assert.equal(episodeShore(true,ep.id,undefined),null);
  assert.equal(episodeShore(true,ep.id,[NaN,1]),null);
  const hull={x:barco[0],z:barco[1],label:VISIT_BOAT_LABEL};
  assert.ok(matchesFleet('ZEBE',hull.label)&&matchesFleet('margem zeb',shore.label));
  assert.ok(matchesFleet('remo zebedeu',hull.label)&&!matchesFleet('remo zebedeu',shore.label));
  assert.ok(!matchesFleet('margem zeb',hull.label));
  assert.equal(vesselAt(shore,[hull]),null);
  assert.equal(vesselAt({...shore,label:original.nome},[hull]),null);
  assert.equal(vesselAt(hull,[]),null);
  const moved={...hull,x:hull.x+5,z:hull.z-10};
  assert.equal(vesselAt(hull,[moved]),moved);
  assert.deepEqual([shore.x,shore.z],bank);
});

test('a first-pier waypoint identifies the correct fixed berth or channel after a compass round trip',()=>{
  const posts:PierMapTask[]=[
    {id:0,kind:'board',x:-4.48,z:355.04,label:'Embarque · Poente'},
    {id:1,kind:'board',x:-2.82,z:348.52,label:'Embarque · Enseada'},
    {id:2,kind:'board',x:-2.82,z:358.77,label:'Embarque · Madrugada'},
  ];
  const gate:PierMapTask={id:2,kind:'dock',x:.69,z:366.88,label:'Canal · Madrugada'};
  for(const {x,z,label,id} of posts){
    assert.equal(pierAt({x,z,label},posts),posts[id]);
    assert.equal(pierAt({x,z,label},[gate]),null);
    assert.equal(pierAt({x,z,label:'Pesca no cais'},posts),null);
    assert.equal(pierAt({x,z,label:'Porto de Cafarnaum'},posts),null);
  }
  assert.equal(pierAt({x:.69,z:366.88,label:gate.label},[gate])?.kind,'dock');
  assert.equal(pierAt({...gate,x:8},[gate]),null);
  assert.equal(pierAt(gate,[]),null);
  assert.equal(pierAt(null,posts),null);
});

test('boarding and docking marks do not claim regional port destinations with the same name',()=>{
  for(const [i,port] of PORT_SITES.entries()){
    const name=port.label.slice('Porto de '.length);
    const board:PierMapTask={id:41+i,x:port.x,z:port.z,label:'Embarque · '+name,kind:'board',port:name,vessel:'Barca de carga'};
    const dock:PierMapTask={...board,label:'Canal · '+name,kind:'dock'};
    assert.equal(pierAt(port,[board,dock]),null);
    assert.equal(pierAt(board,[dock,board]),board);
    assert.equal(pierAt(dock,[board,dock]),dock);
  }
});

test('fleet search accepts accents, different word order and partial vessel names',()=>{
  assert.ok(matchesFleet('carga tiber','Embarque · Tibérias · Barca de carga'));
  assert.ok(matchesFleet('  CANAL   genesare ','Canal · Genesaré'));
  assert.ok(matchesFleet('GARCA','Veleiro Garça'));
  assert.ok(matchesFleet('zéfi','Veleiro de pesca Zéfiro'));
  assert.ok(matchesFleet('','Barco a remo Enseada'));
  assert.equal(matchesFleet('canal Magdala','Embarque · Magdala'),false);
  assert.equal(matchesFleet('carga Betsaida','Barca de carga · Magdala'),false);
});

test('regional pier view contains the dry entrance and chosen gate on compact and desktop maps',()=>{
  const ports=pierPlans({heightAt:(x,z)=>PORT_SITES.some(p=>p.x===x&&p.z===z)?0.3:-4},()=>false,.44);
  assert.equal(ports.length,4);
  for(const [i,plan] of ports.entries()){
    const port=plan.site.label.slice('Porto de '.length);
    for(const kind of ['board','dock'] as const){
      const at=kind==='board'?pierPoint(plan,plan.length-10.45,-.42):pierPoint(plan,plan.length+1.5,-9.5);
      const stop:PierMapTask={...at,id:41+i,kind,port,label:(kind==='board'?'Embarque · ':'Canal · ')+port};
      assert.equal(pierPlanAt(stop,ports),plan);
      assert.equal(pierPlanAt(stop,[]),undefined);
      for(const [width,height] of [[320,257],[318,208],[390,380],[650,562],[1040,735]]){
        const fitted=pierView({...view,village:true,size:30720,width,height},stop,plan);
        const {screen}=projectMap(fitted);
        for(const p of [plan.site,stop,pierPoint(plan,plan.length)]){
          const {x,y}=screen(p);
          assert.ok(x>=76&&x<=width-76&&y>=65&&y<=height-65,port+' '+kind+' '+width);
        }
      }
    }
  }
});

test('a basket bearing tolerates mooring drift and releases without claiming another fishing point',()=>{
  const basket={x:-5,z:385,label:'Cesto de junco',stage:'accepted' as const,objective:'Recolha',guidance:''};
  const fisher={x:-23.84,z:357.17,label:'Pescador',stage:'returned' as const,objective:'Devolva',guidance:''};
  assert.equal(fishingAt({...basket,x:-27},basket),basket);
  assert.equal(fishingAt({...basket,x:-60},basket),null);
  assert.equal(fishingAt(basket,fisher),null);
  assert.equal(fishingAt(fisher,fisher),fisher);
  assert.equal(fishingAt({...fisher,z:390},fisher),null);
  assert.equal(fishingAt({...fisher,label:'Porto de Cafarnaum'},fisher),null);
  const lead=fishingLead();
  assert.equal(fishingAt({...lead},lead),lead);
  assert.equal(fishingAt(lead,basket),null);
  assert.equal(fishingAt(lead,fisher),null);
  assert.equal(fishingAt(fisher,null),null);
  assert.equal(fishingAt(null,basket),null);
});

test('a direct swimming bearing fits beside the map tools on phones and desktops',()=>{
  const origin={x:-3.65,z:354};
  for(const [width,height] of [[268,204],[308,208],[390,381],[800,520],[1200,730]]){
    const base={...view,size:30720,width,height,village:true};
    for(const goal of [{x:13,z:359},{x:-108,z:359},{x:190,z:841},{x:-427,z:670}]){
      const fit=vesselView(base,origin,goal),screen=projectMap(fit).screen;
      for(const p of [screen(goal),screen(origin)]){
        assert.ok(p.x>=87&&p.x<=width-87);
        assert.ok(p.y>=65&&p.y<=height-65);
      }
      close(fit.center.x,(origin.x+goal.x)/2);
      close(fit.center.z,(origin.z+goal.z)/2);
    }
  }
});
