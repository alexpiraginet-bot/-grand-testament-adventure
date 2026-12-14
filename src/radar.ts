import type {ScreenPoint} from './cartography.ts';

type Disc=ScreenPoint&{r:number};
type Plate=ScreenPoint&{w:number;h:number};
type PlaceMark=ScreenPoint&{name:string;source:boolean};
const inside=(c:number,x:number,y:number,r:number)=>(x-c)**2+(y-c)**2<=(c-r)**2;
const touches=(a:Disc,b:Disc)=>(a.x-b.x)**2+(a.y-b.y)**2<(a.r+b.r)**2;
const tau=2*Math.PI;

// The north badge lives in CSS pixels. Observe its backing canvas once,
// without a layout read after each HUD update. A hidden HUD has no width.
const widths=new WeakMap<HTMLCanvasElement,number>();
let observer:ResizeObserver|undefined;
function displayWidth(canvas:HTMLCanvasElement){
  let width=widths.get(canvas);
  if(!width){
    width=canvas.clientWidth||70;
    widths.set(canvas,width);
    if(typeof ResizeObserver!=='undefined'){
      observer??=new ResizeObserver(entries=>{
        for(const e of entries)if(e.contentRect.width>0)widths.set(e.target as HTMLCanvasElement,e.contentRect.width);
      });
      observer.observe(canvas);
    }
  }
  return width;
}

/** Keep the target on its true bearing. At the top of the disc the ray
 * meets the 18 px north badge (3 px from the top) before it meets the rim.
 * Approach a tangent continuously, so a turn never flips the target. */
export function radarFrame(side:number,width:number,target:ScreenPoint|null){
  const c=side/2,scale=side/Math.max(70,width);
  const north={x:c,y:12*scale,r:9*scale+2},player={x:c,y:c,r:26};
  if(!target)return {c,north,player,goal:null};
  const x=target.x-c,y=target.y-c,length=Math.hypot(x,y),bearing=Math.atan2(y,x);
  // At the player's feet a bearing arc is legible even under the arrow.
  if(length<40)return {c,north,player,goal:{x:c,y:c,r:36,near:true,bearing:length<1?null:bearing}};
  const d=c-north.y,offset=d*Math.abs(x)/length,clearance=north.r+18;
  let end=Math.min(length,c-21);
  if(y<0){
    const limit=offset<clearance
      ? -d*y/length-Math.sqrt(clearance**2-offset**2)
      : Math.sqrt(d*d-clearance**2)+2*(offset-clearance);
    end=Math.min(end,limit);
  }
  return {c,north,player,goal:{x:c+x*end/length,y:c+y*end/length,r:Math.min(18,end-27),near:false,bearing}};
}

/** Advance by path length, including invisible sections and bends. The
 * projection limits work to one diameter even on a kilometre-long leg. */
export function routeDots(c:number,path:readonly ScreenPoint[],reserved:readonly Disc[]){
  const dots:Disc[]=[];
  let travelled=0;
  for(let i=1;i<path.length;i++){
    const a=path[i-1],b=path[i],dx=b.x-a.x,dy=b.y-a.y,length=Math.hypot(dx,dy);
    if(length<1e-6)continue;
    const projection=((c-a.x)*dx+(c-a.y)*dy)/length;
    const start=Math.max(0,projection-c),end=Math.min(length,projection+c);
    for(let at=Math.ceil((travelled+start)/13)*13-travelled;at<end;at+=13){
      const x=a.x+at*dx/length,y=a.y+at*dy/length;
      if(!inside(c,x,y,6))continue;
      const dot={x,y,r:5};
      if(!reserved.some(p=>touches(p,dot)))dots.push(dot);
    }
    travelled+=length;
  }
  return dots;
}

/** A rectangular canvas contains a circular map. All four corners must
 * clear the rim and the label must leave navigation marks unobstructed. */
export function radarCaption(c:number,p:ScreenPoint,w:number,h:number,points:readonly Disc[],plates:readonly Plate[]){
  const dx=w/2+13,dy=h/2+13;
  // A wide name at a diagonal can flicker for just a step as its outer
  // corner brushes the rim. Prefer a stable centred line for those names.
  const slots=w>c*.8?[[0,dy],[0,-dy],[dx,0],[-dx,0]]:
    [[dx,0],[-dx,0],[0,dy],[0,-dy],[dx,h/2],[-dx,h/2],[dx,-h/2],[-dx,-h/2]];
  for(const [ox,oy] of slots){
    const x=p.x+ox,y=p.y+oy;
    if((Math.abs(x-c)+w/2)**2+(Math.abs(y-c)+h/2)**2>(c-5)**2)continue;
    if(points.some(q=>Math.max(0,Math.abs(x-q.x)-w/2)**2+Math.max(0,Math.abs(y-q.y)-h/2)**2<(q.r+2)**2))continue;
    if(plates.some(q=>Math.abs(q.x-x)<(q.w+w)/2+4&&Math.abs(q.y-y)<(q.h+h)/2+4))continue;
    return {x,y,w,h};
  }
  return null;
}

export function drawRadarMarks(ctx:CanvasRenderingContext2D,places:PlaceMark[],followers:ScreenPoint[],
  path:ScreenPoint[],target:ScreenPoint|null,pinned:boolean,pulse:number){
  const width=displayWidth(ctx.canvas),side=ctx.canvas.width;
  const {c,north,player,goal}=radarFrame(side,width,target);
  const accent=pinned?'#89f9e2':'#ffcf73',ink='#14202e',paper='#fff1cf';
  const reserved:Disc[]=[north,player];
  if(goal)reserved.push(goal);
  ctx.save();
  ctx.lineJoin='round';
  const circle=(p:ScreenPoint,r:number,color:string)=>{
    ctx.beginPath();ctx.arc(p.x,p.y,r,0,tau);ctx.fillStyle=color;ctx.fill();
  };
  // Followers retain their real positions. Short ticks around the player
  // indicate companions so close their dots would fall under the arrow.
  for(const p of followers){
    const dot={...p,r:8};
    if(!inside(c,p.x,p.y,9)||touches(north,dot))continue;
    if(touches(player,dot)){
      const angle=Math.atan2(p.y-c,p.x-c),radius=goal?.near?42:30;
      const tick={x:c+radius*Math.cos(angle),y:c+radius*Math.sin(angle),r:7};
      if(goal&&!goal.near&&touches(goal,tick))continue;
      reserved.push(tick);
      ctx.beginPath();ctx.arc(c,c,radius,angle-.14,angle+.14);
      ctx.lineWidth=7;ctx.strokeStyle=ink;ctx.stroke();ctx.lineWidth=4;ctx.strokeStyle='#84c4ff';ctx.stroke();
    }else if(!goal||!touches(goal,dot)){
      reserved.push(dot);circle(p,8,ink);circle(p,5.5,'#84c4ff');
    }
  }
  if(goal){
    if(goal.near){
      const angle=goal.bearing??0,sweep=goal.bearing===null?Math.PI:.47;
      ctx.beginPath();ctx.arc(c,c,32,angle-sweep,angle+sweep);
      ctx.lineWidth=8;ctx.strokeStyle=ink;ctx.stroke();ctx.lineWidth=5;ctx.strokeStyle=accent;ctx.stroke();
    }else{
      circle(goal,goal.r-1,ink);
      circle(goal,goal.r-3,accent);
      if(width>=100){
        circle(goal,goal.r-6,ink);
        circle(goal,goal.r-9+pulse*1.5,accent);
      }
      circle(goal,3,ink);
    }
    const dots=routeDots(c,path,reserved);
    if(dots.length){
      ctx.beginPath();
      for(const d of dots){ctx.moveTo(d.x+3.5,d.y);ctx.arc(d.x,d.y,3.5,0,tau);reserved.push(d);}
      ctx.fillStyle=accent;ctx.fill();ctx.lineWidth=1.5;ctx.strokeStyle=ink;ctx.stroke();
    }
  }
  const shown:PlaceMark[]=[];
  for(const p of places){
    const icon={x:p.x,y:p.y,r:9};
    if(!inside(c,p.x,p.y,12)||reserved.some(q=>touches(icon,q)))continue;
    reserved.push(icon);shown.push(p);
    ctx.beginPath();
    if(p.source)ctx.rect(p.x-4.5,p.y-4.5,9,9);
    else{ctx.moveTo(p.x,p.y-7);ctx.lineTo(p.x+7,p.y);ctx.lineTo(p.x,p.y+7);ctx.lineTo(p.x-7,p.y);ctx.closePath();}
    ctx.strokeStyle=ink;ctx.lineWidth=4;ctx.stroke();
    if(p.source){ctx.fillStyle=paper;ctx.fill();}
    else{ctx.strokeStyle=paper;ctx.lineWidth=2.5;ctx.stroke();}
  }
  // Tiny touch radars show symbols. The local map always has the full
  // text. Only editorial descriptions can use a short form here.
  if(width>=100&&shown.length){
    const plates:Plate[]=[],font=Math.ceil(10*side/width);
    ctx.textAlign='center';ctx.textBaseline='middle';
    for(const p of shown){
      ctx.font=(p.source?'italic ':'')+'650 '+font+'px Inter, sans-serif';
      const names=p.source||!p.name.includes(' ')?[p.name]:[p.name,p.name.split(' ')[0]];
      for(const name of names){
        const label=radarCaption(c,p,Math.ceil(ctx.measureText(name).width)+19,font+10,reserved,plates);
        if(!label)continue;
        plates.push(label);
        const {x,y,w,h}=label;
        ctx.beginPath();ctx.roundRect(x-w/2,y-h/2,w,h,h/2);
        ctx.fillStyle='#14202ef0';ctx.fill();ctx.strokeStyle='#ffffff55';ctx.lineWidth=1.3;ctx.stroke();
        ctx.fillStyle=p.source?paper:'#fff';ctx.fillText(name,x,y+1);
        break;
      }
    }
  }
  ctx.restore();
}
