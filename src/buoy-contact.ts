import type {Vec2} from './missions.ts';

export type FloatContact={swimmer:Vec2|null;clear:(x:number,z:number)=>boolean};
const cap=(n:number,a:number,b:number)=>Math.max(a,Math.min(b,n));

// Offsets relative to the freely floating wave sample. The buoy carries
// no input and never blocks a swimmer. It can duck under a keel, yield
// laterally, and run out of line. The knot on the bed is immovable.
export class BuoyContact {
  x=0;z=0;sink=0;
  vx=0;vz=0;
  private lastX=NaN;
  private lastZ=NaN;
  private side=0;
  private touching=false;
  private pushes=0;
  reset(){
    this.x=this.z=this.vx=this.vz=this.sink=this.side=this.pushes=0;
    this.lastX=this.lastZ=NaN;this.touching=false;
  }
  step(pin:Vec2,x:number,z:number,dt:number,c:FloatContact){
    if(!(dt>0)||!Number.isFinite(dt))return;
    const elapsed=Math.min(.25,dt),steps=Math.ceil(elapsed*120),h=elapsed/steps;
    const b=c.swimmer;
    const near=!!b&&(b.x-x)**2+(b.z-z)**2<9;
    const bx=near?b.x:Infinity,bz=near?b.z:Infinity;
    const continuous=near&&Math.hypot(bx-this.lastX,bz-this.lastZ)<elapsed*5+.15;
    const dx=continuous?bx-this.lastX:0,dz=continuous?bz-this.lastZ:0;
    this.lastX=bx;this.lastZ=bz;
    const speed=Math.hypot(dx,dz)/elapsed;
    const ux=speed>.12?dx/(elapsed*speed):0,uz=speed>.12?dz/(elapsed*speed):0;
    const covered=!c.clear(x+this.x,z+this.z);
    for(let i=1;i<=steps;i++){
      // Damped return to the drifting position.
      this.vx-=(14*this.x+5.9*this.vx)*h;
      this.vz-=(14*this.z+5.9*this.vz)*h;
      let immersion=covered?.84:0;
      if(near){
        const px=bx-dx*(1-i/steps),pz=bz-dz*(1-i/steps);
        const rx=x+this.x-px,rz=z+this.z-pz;
        const d=Math.hypot(rx,rz),normalX=d>.0001?rx/d:-1,normalZ=d>.0001?rz/d:0;
        const ahead=ux*rx+uz*rz,across=ux*rz-uz*rx;
        // The leading wave diverts the spool before a direct approach.
        // Keep the chosen bank until the swimmer passes it.
        if(d>1.24||ahead<-.6)this.side=0;
        if(speed>.12&&ahead>0&&d<1.18&&Math.abs(across)<.72){
          if(!this.side)this.side=Math.abs(across)<.08?((pin.z-z)*ux-(pin.x-x)*uz>0?1:-1):Math.sign(across);
          const a=cap((1.18-d)*5,0,1)*cap(.72-Math.abs(across),0,.62)*35*this.side;
          this.vx-=uz*a*h;this.vz+=ux*a*h;
        }
        if(d<.675){
          const dv=Math.max(0,speed*(ux*normalX+uz*normalZ)-this.vx*normalX-this.vz*normalZ);
          const pressure=(.675-d)*89+dv*8;
          this.vx+=normalX*pressure*h;this.vz+=normalZ*pressure*h;
          if(!this.touching)this.pushes++;
          this.touching=true;
          immersion=Math.max(immersion,cap((.585-d)*1.52,0,.68));
        }else if(d>.84)this.touching=false;
      }else{this.side=0;this.touching=false;}
      const clamp=3.6/Math.max(3.6,Math.hypot(this.vx,this.vz));
      this.vx*=clamp;this.vz*=clamp;
      this.x+=this.vx*h;this.z+=this.vz*h;
      const u=x+this.x-pin.x,v=z+this.z-pin.z,r=Math.hypot(u,v);
      if(r>1.04){
        const over=(r-1.04)/r;
        this.x-=u*over;this.z-=v*over;
        const radial=Math.max(0,(this.vx*u+this.vz*v)/(r*r));
        this.vx-=u*radial;this.vz-=v*radial;
      }
      immersion=Math.max(immersion,cap((r-.79)*.38,0,.12));
      this.sink+=(immersion-this.sink)*(1-Math.exp(-h*(immersion>this.sink?21:6)));
    }
  }
  report(){return {pushes:this.pushes,touching:this.touching,offset:Math.hypot(this.x,this.z),sink:this.sink};}
}
