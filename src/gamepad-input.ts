/** DOM-free sampler. Gamepad objects are mutable snapshots, so retain only
 * masks, never button references. The W3C standard mapping is positional. */
export const PAD={
  south:1<<0,east:1<<1,west:1<<2,north:1<<3,
  lb:1<<4,rb:1<<5,lt:1<<6,rt:1<<7,view:1<<8,menu:1<<9,l3:1<<10,r3:1<<11,
  up:1<<12,down:1<<13,left:1<<14,right:1<<15,
} as const;
export type PadStyle='xbox'|'playstation'|'switch';
export const faces={
  xbox:{a:'A',b:'B',x:'X',y:'Y',lb:'LB',rb:'RB',lt:'LT',rt:'RT',view:'View',menu:'Menu'},
  playstation:{a:'×',b:'○',x:'□',y:'△',lb:'L1',rb:'R1',lt:'L2',rt:'R2',view:'Criar',menu:'Options'},
  switch:{a:'B',b:'A',x:'Y',y:'X',lb:'L',rb:'R',lt:'ZL',rt:'ZR',view:'−',menu:'+'},
} as const;
export const padStyle=(id:string):PadStyle=>
  /playstation|dualshock|dualsense|vendor:\s*054c|sony/i.test(id)?'playstation':
  /nintendo|joy.con|switch pro|vendor:\s*057e/i.test(id)?'switch':'xbox';
export type PadDevice=Pick<Gamepad,'index'|'id'|'connected'|'axes'|'mapping'>&{
  readonly buttons:readonly Pick<GamepadButton,'value'|'pressed'>[];
};
export type Sticks={x:number;y:number;rx:number;ry:number};
export type PadSample=Sticks&{
  index:number;style:PadStyle;buttons:number;pressed:number;released:number;
};
export type PadAxes={x:number;y:number;dx:number;dy:number;run:boolean};
const finite=(v:number)=>Number.isFinite(v)?Math.max(-1,Math.min(1,v)):0;

/** Rescale the annulus outside a circular deadzone; cutting each axis
 * independently would make moving diagonally faster and bias fine aiming. */
export function stick(x:number,y:number,zone=.17){
  x=finite(x);y=finite(y);
  const r=Math.hypot(x,y);
  if(r<=zone||r===0)return {x:0,y:0};
  const m=(Math.min(1,r)-zone)/((1-zone)*r);
  return {x:x*m,y:y*m};
}
export function gameAxes(p:PadSample|null,dt:number):PadAxes{
  if(!p)return {x:0,y:0,dx:0,dy:0,run:false};
  // Camera speed in mouse-pixel equivalents per second. Slow down around
  // centre for framing and clamp long gaps after task switching.
  const t=Number.isFinite(dt)?Math.min(.125,Math.max(0,dt)):0;
  const gain=.35+.65*Math.hypot(p.rx,p.ry);
  return {x:p.x,y:p.y,dx:p.rx*gain*690*t,dy:p.ry*gain*474*t,run:!!(p.buttons&(PAD.rb|PAD.l3))};
}

type History={name:string;mask:number;wait:number;rest:boolean};
export class PadReader {
  private previous=new Map<number,History>();
  private index=-1;
  clear(){this.previous.clear();this.index=-1;}
  sample(pads:readonly (PadDevice|null)[]):PadSample|null{
    let selected:PadSample|null=null,rank=0;
    for(const p of pads){
      if(!p?.connected||p.mapping!=='standard'||p.buttons.length<4)continue;
      const id=p.index;
      let prior=this.previous.get(id);
      if(prior?.name!==p.id)prior=undefined;
      let mask=0;
      for(let i=0;i<Math.min(p.buttons.length,16);i++){
        const b=p.buttons[i],bit=1<<i;
        const threshold=((prior?.mask??0)&bit) ? .36 : .57;
        if(b&&(b.pressed||b.value>threshold))mask|=bit;
      }
      const l=stick(p.axes[0],p.axes[1]),r=stick(p.axes[2],p.axes[3],.19);
      // Quarantine buttons already held when connected, focused or resumed.
      // No accidental confirmations or held-stick walking on reconnection.
      const wait=prior?prior.wait&mask:mask;
      const rest=(prior?.rest??true)&&!!(l.x||l.y||r.x||r.y);
      const buttons=mask&~wait,last=prior?(prior.mask&~prior.wait):0;
      const pressed=buttons&~last,released=last&~buttons;
      this.previous.set(id,{name:p.id,mask,wait,rest});
      const value=(pressed?8:0)+(buttons?4:0)+(!rest&&(l.x||l.y||r.x||r.y)?2:0)+(id===this.index?1:0);
      if(selected&&value<=rank)continue;
      rank=value;
      selected={index:id,style:padStyle(p.id),buttons,pressed,released,
        x:rest?0:l.x,y:rest||!l.y?0:-l.y,rx:rest?0:r.x,ry:rest?0:r.y};
    }
    for(const id of this.previous.keys()){
      if(!pads.some(p=>p?.index===id&&p.connected&&p.mapping==='standard'))this.previous.delete(id);
    }
    this.index=selected?.index??-1;
    return selected;
  }
}

/** Only continuous menu controls repeat, never confirm, act, swap or pause. */
export class Repeat {
  private prior=0;
  private next=0;
  clear(){this.prior=0;this.next=0;}
  tick(mask:number,ms:number){
    if(!mask){this.clear();return 0;}
    if(mask!==this.prior){this.prior=mask;this.next=ms+365;return mask;}
    if(ms<this.next)return 0;
    this.next=ms+116;return mask;
  }
}
/** Whole slider steps with fractional carry. A short squeeze always moves
 * one notch, while holding for a second travels equally at 30 and 144 Hz. */
export class SliderSteps {
  private carry=0;
  private last=0;
  clear(){this.carry=0;this.last=0;}
  tick(sign:number,dt:number){
    if(!sign){this.clear();return 0;}
    const first=this.last!==sign;
    if(first){this.last=sign;this.carry=0;}
    this.carry+=(Number.isFinite(dt)?Math.min(.1,Math.max(0,dt)):0)*70;
    const steps=Math.max(first?1:0,Math.floor(this.carry+1e-9));
    this.carry-=steps;
    return sign*steps;
  }
}
export const hasInput=(p:PadSample)=>!!(p.buttons||p.x||p.y||p.rx||p.ry);
export const direction=(p:PadSample,analog=true)=>{
  const d=p.buttons&(PAD.up|PAD.down|PAD.left|PAD.right);
  if(d||!analog)return d;
  if(Math.abs(p.x)>Math.abs(p.y))return p.x>.53?PAD.right:p.x<-.53?PAD.left:0;
  return p.y>.53?PAD.up:p.y<-.53?PAD.down:0;
};
