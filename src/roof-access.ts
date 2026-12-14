import {solid,type Dwelling} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import {roofLayout} from './roof-life-layout.ts';
import {buildingPoint,type Obstacle} from './world-layout.ts';
import type {VillagePhysics} from './village-physics.ts';

// Metros no mundo. A base é o ponto médio entre os pés de madeira.
// (dx,dz) aponta para a parede lateral. A esquerda de quem sobe é (dz,-dx).
// home é o id da casa. rise mede a subida até o piso acabado do terraço.
// run vai da base até o eixo do último degrau, na projeção horizontal.
export type RoofPoint={x:number;y:number;z:number};
export type RoofLadder=RoofPoint&{
  id:number;home:number;dx:number;dz:number;
  rise:number;run:number;count:number;step:number;
  start:RoofPoint;end:RoofPoint;
};
export const RAIL_HALF=.385; // centro de cada montante (±), vão livre de 68 cm
export const RAIL_RADIUS=.045;
export const LEAN=.28; // avanço horizontal por metro vertical
export const RAIL_BURY=.09;
export const RUNG_HALF=RAIL_HALF+.072; // extremidades de madeira
export const BRACE_HALF=RUNG_HALF+.012;
export const RUNG_RADIUS=.033;
export const PARAPET=.238; // cota superior das pedras acima do piso acabado
export const WALL_GAP=.14; // último degrau fica 14 cm antes da face lateral da casa
export const HAND_POST=.96; // prolongamento vertical acima do eixo do último degrau
export const START_BACK=.47; // centro na rua, antes da base, y = terreno real no ponto
export const END_FORWARD=.83; // centro no terraço, depois do último degrau, y = y+rise

/** Centro da travessa horizontal i, de 1 até count. A mão pega pelo eixo.
 * A sola apoia um raio acima dele. No último degrau, a sola já está na cota
 * da pedra. O parapeito ocupa de run + 13,5 cm até run + 37,5 cm. O apoio
 * transversal atrás dos montantes fica 12 cm abaixo do último eixo. */
export function rung(l:RoofLadder,i:number):RoofPoint{
  const d=l.run*i/l.count;
  return {x:l.x+l.dx*d,y:l.y+l.step*i,z:l.z+l.dz*d};
}

// Casa e sinal de X local, sempre no eixo da laje principal. São escolhas
// de desenho da vila. Os pares têm as escadas para fora, livres para saltar.
const sites=[
  [46,1],[7,-1],[11,1],                    // praça do pão e rua do ensino
  [136,-1],[97,1],[236,1],                 // oliveiras, oleiros, poço
  [337,1],[338,-1],                        // dupla do alto
  [64,-1],[33,1],[73,-1],                  // caminho do lago
  [396,1],[397,-1],                        // dupla da planície
  [40,-1],[433,-1],                        // praia e feira dos pescadores
] as const;

export function roofLadders(homes:readonly Dwelling[],physics:VillagePhysics):RoofLadder[]{
  const out:RoofLadder[]=[];
  for(const [id,[home,side]] of sites.entries()){
    const h=homes.find(h=>h.id===home);
    if(!h?.roofs.length||roofLayout([h]).length)continue;
    const b=h.plan,r=h.roofs[0],roof=b.y+r.top;
    const dx=-side*Math.cos(b.rot),dz=side*Math.sin(b.rot);
    const at=(d:number)=>buildingPoint(b,side*(b.w/2+WALL_GAP-d),r.z);
    const height=({x,z}:Vec2)=>physics.ground(x,z);
    // O terreno sob a base varia com o avanço. Resolver o ponto fixo
    // preserva a inclinação e assenta a madeira na malha de terreno real.
    const cap=roof+PARAPET-RUNG_RADIUS;
    let run=1;
    for(let i=0;i<9;i++)run=LEAN*(cap-height(at(-run)));
    const base=at(-run),y=height(base),start=at(-run-START_BACK);
    // Ajustar o espaçamento nominal de 29,7 cm para fechar na cota da pedra.
    const count=Math.round((cap-y)/.297),startY=height(start);
    if(!(y>.1&&count>=10&&count<=15&&Math.abs(startY-y)<.06))continue;
    const foot=(s:number)=>physics.ground(base.x+s*dz*RAIL_HALF,base.z-s*dx*RAIL_HALF);
    if(Math.max(Math.abs(foot(1)-y),Math.abs(foot(-1)-y))>RAIL_BURY-.02)continue;
    if(physics.at(start.x,start.z)||physics.blocked(start.x,start.z,.40))continue;
    out.push({id,home,...base,y,dx,dz,rise:roof-y,run,count,step:(cap-y)/count,
      start:{...start,y:startY},end:{...at(END_FORWARD),y:roof}});
  }
  return out;
}

// Reserva em planta para pedestres, animais e vegetação. A projeção inclui
// a cunha estreita entre parede e escada, até a face externa dos pés. Não
// registrar a reserva inteira na física 3D, pois há ar livre sobre a base.
export function roofFootprint(l:RoofLadder):Obstacle{
  const rot=Math.atan2(l.dx,l.dz),hz=(l.run+WALL_GAP+RAIL_RADIUS)/2;
  return {...buildingPoint({...l,rot},0,hz-RAIL_RADIUS),rot,hx:BRACE_HALF,hz,
    bottom:l.y-RAIL_BURY,top:l.end.y+PARAPET-RUNG_RADIUS+HAND_POST};
}

export function registerRoofAccess(physics:VillagePhysics,ladders:readonly RoofLadder[]){
  for(const l of ladders){
    const h=physics.at(l.end.x,l.end.z);
    if(h?.id!==l.home)continue;
    const b=h.plan,r=h.roofs[0],frame={...l,rot:Math.atan2(l.dx,l.dz)};
    const head=rung(l,l.count);
    // A base cobre os quatro degraus inferiores (1,17 m ou mais).
    // Uma caixa por degrau ali deixaria subir com pulos repetidos sem
    // agarrar a escada. Acima, a cada dois degraus o volume recua
    // cerca de 17 cm, deixando livre o ar sobre os pés de madeira.
    const stride=l.run/l.count;
    for(let i=0;i<l.count;){
      const j=Math.min(i+(i?2:4),l.count);
      physics.addStationary({...buildingPoint(frame,0,(i+j)*stride/2),rot:frame.rot,
        hx:j===l.count?BRACE_HALF:RUNG_HALF,hz:(j-i)*stride/2+RAIL_RADIUS,
        bottom:i?l.y+i*l.step+RUNG_RADIUS:l.y-RAIL_BURY,top:l.y+j*l.step+RUNG_RADIUS});
      i=j;
    }
    // Três bordas como em quarter-house. O degrau de 23,8 cm cabe no
    // passo de 26 cm do corpo. Manter a abertura para o pátio e a sala
    // inferior livres. VillagePhysics já registra a laje original.
    const curb=(x:number,z:number,w:number,d:number)=>physics.addBody(solid(b,
      {x,z,w,d,bottom:r.top-.002,top:r.top+PARAPET}));
    curb(0,-b.d/2+.132,b.w-.46,.24);
    for(const side of [-1,1]){
      curb(side*(b.w/2-.115),r.z,.24,r.d-.13);
      physics.addStationary({...buildingPoint(frame,side*RAIL_HALF,l.run),rot:frame.rot,
        hx:RAIL_RADIUS,hz:RAIL_RADIUS,bottom:head.y,top:head.y+HAND_POST});
    }
  }
}
