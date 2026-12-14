import type {Vec2} from './missions.ts';
import type {Traversal} from './traversal.ts';

const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const copy=(a:Vec2)=>({x:a.x,z:a.z});
const LIMIT=8192;

/** The wake doubles as a reversible route. Never teleport across a bank or
 * steer towards a straight-line compass marker through another vessel. */
export class WaterPath {
  private points:Vec2[]=[];
  private shore:Vec2|null=null;
  private fromBoat=false;
  private fromPier=false;
  private meters=0;
  private stalled=0;
  private last:Vec2|null=null;
  private following=false;
  get active(){return this.following;}
  get start(){return this.points[0]??null;}
  get available(){return this.points.length>0&&(this.remaining>(this.fromBoat?2.38:4)||this.following);}
  get prioritizeReturn(){return this.available && this.fromBoat;}
  get label(){return this.active?'Parar retorno':this.fromBoat?'Voltar ao barco':this.fromPier?'Voltar ao cais':'Nadar de volta';}
  get remaining(){return Math.max(0,this.meters)+(this.goal&&this.last?distance(this.last,this.goal):0);}
  get keepingShore(){return this.shore;}
  get goal(){return this.points.at(-1)??null;}
  get channel(){return this.fromBoat?'boat':this.fromPier?'pier':'shore';}
  diagnostics(){return {active:this.active,mode:this.channel,available:this.available,samples:this.points.length,meters:this.remaining,goal:this.goal};}
  clear(){
    this.stalled=this.meters=0;
    this.following=this.fromBoat=this.fromPier=false;
    this.points.length=0;this.last=this.shore=null;
  }
  cancel(){this.following=false;this.stalled=0;}
  toggle(){
    if(this.following)this.cancel();
    else if(this.available)this.following=true;
    return this.following;
  }
  beginBoat(seat:Vec2){
    this.clear();this.fromBoat=true;this.points.push(copy(seat));
  }
  /** A recently released boat can coast for a metre or two. Only the
   * first span is attached to the boat. All other swim marks stay fixed. */
  moveAnchor(seat:Vec2){
    if(!this.fromBoat||!this.start)return;
    const old=this.start,next=this.points[1];
    if(next)this.meters+=distance(seat,next)-distance(old,next);
    old.x=seat.x;old.z=seat.z;
  }
  /** Update after movement. The last dry anchor stays protected while
   * airborne, being pulled onto a pier or swimming away from a vessel. */
  track(p:Vec2,m:Traversal,onDeck:boolean,dt:number){
    if(!(dt>0))return '';
    const previous=this.last;
    if(previous&&distance(previous,p)>7)this.clear();
    this.last=copy(p);
    if(m.climbing||m.airborne){this.cancel();return '';}
    const home=this.following;
    if(m.standing&&m.depth<.46){
      this.clear();
      this.fromPier=onDeck;this.shore=copy(p);this.last=this.shore;
      return home?'Você já pode caminhar daqui.':'';
    }
    if(!this.goal)this.points.push(copy(this.shore??p));
    if(!home){
      this.record(p);
      return '';
    }
    if(m.button==='climb'&&this.remaining<4.6){
      this.cancel();return this.fromBoat?'Chegou ao barco. Suba pela lateral.':'Você pode subir pela beirada.';
    }
    const gap=previous?distance(previous,p):0;
    this.stalled=gap<dt*.085?this.stalled+dt:0;
    if(this.stalled>1.45){
      this.cancel();
      return 'Há algo no caminho. Contorne e continue a nado.';
    }
    while(this.goal&&distance(p,this.goal)<.47){
      const reached=this.points.pop()!;
      if(this.goal)this.meters=Math.max(0,this.meters-distance(reached,this.goal));
    }
    if(!this.goal){
      this.meters=0;this.cancel();
      return 'Você voltou ao início do nado.';
    }
    return '';
  }
  private record(p:Vec2){
    const v=this.points;
    const end=v.at(-1)!;
    const d=distance(p,end);
    if(d<.64)return;
    const before=v.at(-2);
    if(before){
      const span=distance(before,p),len=distance(before,end);
      // Erase a turn-around, and coalesce straight reaches up to ~24 m
      // while preserving bends around a piling to within five centimetres.
      if(span<.48){
        this.meters-=len;v.pop();return;
      }
      const cross=Math.abs((end.x-before.x)*(p.z-before.z)-(end.z-before.z)*(p.x-before.x));
      if(span<24&&span>len&&cross<.05*span){
        this.meters+=span-len;v[v.length-1]=copy(p);return;
      }
    }
    // Bound even a day-long zigzag. Keep both endpoints when simplifying.
    if(v.length>=LIMIT){
      this.points=v.filter((_,i)=>i%2===0||i===v.length-1);
      this.meters=this.points.slice(1).reduce((d,q,i)=>d+distance(q,this.points[i]),0);
    }
    this.points.push(copy(p));this.meters+=d;
  }
  direction(p:Vec2):Vec2|null{
    if(!this.active)return null;
    // Skip the most recent breadcrumb before asking for thrust. The player
    // may be exactly on top of it on the frame the button is pressed.
    const q=this.goal&&distance(this.goal,p)<.43?this.points.at(-2):this.goal;
    if(!q)return null;
    const d=distance(p,q)||1;
    return {x:(q.x-p.x)/d,z:(q.z-p.z)/d};
  }
}
