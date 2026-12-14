import * as THREE from 'three/webgpu';
import {ResidentActor} from './resident-actor.ts';
import type {Density} from './simulation-settings.ts';
import {Portage} from './portage.ts';
import {PortraitActor} from './portrait-actor.ts';
import {PortraitLibrary} from './portrait-geometry.ts';
import {ResidentLibrary} from './resident-models.ts';
import {StreetCrowd,type StreetPlan} from './residents.ts';
import type {Vec2} from './missions.ts';
import type {VillagePhysics} from './village-physics.ts';

// Aligned with resident-assets.json and its fallback wardrobe. All levels
// of detail on one resident use the same silhouette, face and dye.
export const STREET_PORTRAITS=['pescador','padeira','oleiro','feirante','cordoeiro',
  'tecela','escriba','viajante','hortela','anciao'] as const;

type Actor=ResidentActor|PortraitActor;
type Entry={actor:Actor;visible:boolean;next:number};

// Three updates descendants' world matrices even under invisible groups.
// Only street actors have an independent line-of-sight test before rendering.
// Leave the harbour crew, cargo and any visible actor on Three's normal path.
class StreetRoot extends THREE.Group {
  override updateMatrixWorld(force?:boolean){
    if(!this.visible){
      this.matrixWorldNeedsUpdate=true;
      return;
    }
    super.updateMatrixWorld(force);
  }
}

export class CrowdScene {
  root=new THREE.Group();
  library=new ResidentLibrary();
  crowd:StreetCrowd|null=null;
  status='pending';
  portraits=new PortraitLibrary();
  private active=new Map<number,Entry>();
  private lastEye=new THREE.Vector3(Infinity,Infinity,Infinity);
  private pool:Actor[]=[];
  private time=0;
  private controller=new AbortController();

  private portage=new Portage();
  private activity:Density='auto';
  setDensity(level:Density){
    this.activity=level;
    this.crowd?.setDensity(level);
  }
  constructor(){this.root.add(this.portage.root);}

  async load(plan:StreetPlan,mobile:boolean,compatible:boolean,signal:AbortSignal,ultra=false,onRoster?:()=>void){
    const group=AbortSignal.any([this.controller.signal,signal]);
    try{
      const detail=this.portraits.load(compatible?'light':ultra?'ultra':'high',group);
      await this.library.load(mobile,group);
      if(group.aborted)return;
      this.status=this.library.models.size?'ready':'unavailable';
      const specs=[...this.library.models.values()].map(m=>m.spec).sort((a,b)=>a.id-b.id);
      if(specs.length)this.crowd=new StreetCrowd(plan,specs,compatible,ultra);
      this.crowd?.setDensity(this.activity);
      onRoster?.();
      await detail;
    }catch(error){
      if(!group.aborted){
        if(!this.crowd){this.status='unavailable';onRoster?.();}
        console.warn('Moradores indisponíveis',error);
      }
    }
  }
  update(p:Vec2,eye:THREE.Vector3,world:VillagePhysics,dt:number,companions:readonly (Vec2&{radius?:number})[],inLane=true){
    const crowd=this.crowd;
    if(!crowd)return;
    this.time+=dt;
    // A camera cut (also possible while paused in photo mode) invalidates
    // occlusion immediately. Previously, a wall left behind could keep
    // actors hidden until simulation time advanced again.
    const cut=this.lastEye.distanceToSquared(eye)>(dt===0?.03**2:1);
    this.lastEye.copy(eye);
    crowd.update(p,dt,companions,eye,inLane);
    const wanted=new Set(crowd.near.map(r=>r.id));
    for(const [id,e] of this.active){
      if(wanted.has(id))continue;
      e.actor.root.removeFromParent();
      if(this.pool.length<22)this.pool.push(e.actor);else e.actor.dispose();
      this.active.delete(id);
    }
    for(const r of crowd.near){
      let e=this.active.get(r.id);
      const key=STREET_PORTRAITS[r.model];
      const hd=this.portraits.models.get(key);
      const model=hd??this.library.models.get(r.model)!;
      if(e&&e.actor.model!==model){e.actor.dispose();this.active.delete(r.id);e=undefined;}
      if(!e){
        const palette=r.station?.id===0?0:r.palette;
        const i=this.pool.findIndex(actor=>actor.model===model&&actor.palette===palette);
        const actor=i>=0?this.pool.splice(i,1)[0]:hd?new PortraitActor(hd,palette,new StreetRoot()):
          new ResidentActor(this.library.models.get(r.model)!,palette,new StreetRoot());
        this.root.add(actor.root);
        e={actor,visible:true,next:0};this.active.set(r.id,e);
      }
      const close=(r.x-p.x)**2+(r.z-p.z)**2<8**2;
      if(close)e.visible=true;
      else if(cut||this.time>=e.next){
        // Two sight probes remove distant actors hidden behind walls. Nearby
        // people always render and may never become invisible colliders.
        e.next=this.time+.13+(r.id%7)*.027;
        e.visible=world.ray(eye,{x:r.x,y:r.y+r.height,z:r.z},.015)===1||
          world.ray(eye,{x:r.x,y:r.y+.79,z:r.z},.015)===1;
      }
      e.actor.root.visible=e.visible;
      if(e.visible)e.actor.update(r,dt,Math.hypot(r.x-eye.x,r.z-eye.z));
    }
    this.portage.update(crowd,this.active);
  }
  hasPortrait(id:number){return this.active.get(id)?.actor instanceof PortraitActor;}
  diagnostics(){
    const agents=this.crowd?.near.map(r=>({id:r.id,x:r.x,z:r.z,y:r.y,speed:r.speed,heading:r.heading,model:r.model,
      lod:r.lod,job:this.crowd!.label(r),station:r.station?.id??null,visible:!!this.active.get(r.id)?.visible,
      portrait:this.active.get(r.id)?.actor.root.name||null,gesture:r.gesture,greeted:r.greeted,partner:r.partner,purpose:r.purpose,
      reaction:r.reaction?{...r.reaction}:null,
      travelling:!!r.loop,travellingWith:r.travellingWith??null}))??[];
    return {contact:this.crowd?.contact.diagnostics()??null,cargo:this.portage.counts(),portraits:[...this.portraits.models.keys()],tier:this.portraits.tier,portraitFailures:this.portraits.failures,status:this.status,models:this.library.models.size,failed:this.library.failures,total:this.crowd?.people.length??0,
      residents:this.crowd?.caravans?.first??this.crowd?.people.length??0,
      travellers:this.crowd?.caravans?.travelling??0,passing:agents.filter(a=>a.travelling).length,
      radius:this.crowd?.range,limit:this.crowd?.limit,active:agents.length,
      moving:this.crowd?.moving??0,visible:agents.filter(a=>a.visible).length,agents};
  }
  dispose(){
    this.portage.dispose();
    this.controller.abort();this.root.removeFromParent();this.status='disposed';
    for(const e of this.active.values())e.actor.dispose();
    for(const actor of this.pool)actor.dispose();
    this.active.clear();this.pool=[];this.crowd=null;this.library.dispose();this.portraits.dispose();
  }
}
