import {distance,type MapPin} from './cartography.ts';
import type {Vec2} from './missions.ts';
import type {RoofLadder} from './roof-access.ts';
import {roofCrossings} from './roof-crossings.ts';
import {GALILEE_SITES} from './galilee-sites.ts';

// All six groups are kilometres apart. Verify the nearest square against
// every declared home in the region test, without depending on ID ranges.
export function roofTownAt(p:Vec2){
  let name='Cafarnaum',best=p.x*p.x+p.z*p.z;
  for(const town of GALILEE_SITES){
    const d=(town.square.x-p.x)**2+(town.square.z-p.z)**2;
    if(d<best){name=town.name;best=d;}
  }
  return name;
}

// Referências da rua, por id da casa. A numeração visível segue doorPin.
// O mesmo catálogo de vãos testados alimenta a ação e o mapa.
const places:Record<number,[near:string,aliases?:string]>={
  46:['Padaria','Rua do lago Mesa do pão Oficina de cerâmica'],
  7:['Padaria','Rua do lago Mesa do pão'],
  11:['Pátio de Ensino','Rua do lago'],
  136:['Mercado das oliveiras'],
  97:['Pátio dos oleiros','Oficina de cerâmica'],
  236:['Praça do poço'],
  337:['Alto'],338:['Alto'],
  64:['Rua do lago','Caminho do lago'],
  33:['Caminho do lago'],73:['Caminho do lago'],
  396:['Planície'],397:['Planície'],
  40:['Praia','Rua do lago Margem do lago'],
  433:['Feira dos pescadores','Margem do lago'],
};

type Street={
  inside:(x:number,z:number)=>boolean;
  blocked?:(x:number,z:number)=>boolean;
  heightAt?:(x:number,z:number)=>number;
};

/** Só a aproximação pelo chão entra no guia de caminhada. A subida e
 * qualquer salto continuam sob controle de quem joga. */
export function terraceStops(ladders:readonly RoofLadder[]|undefined,from:Vec2,street:Street){
  const available=(ladders??[]).filter(({start:{x,y,z}})=>
    Number.isFinite(x)&&Number.isFinite(y)&&Number.isFinite(z)&&y>.1&&
    street.inside(x,z)&&!street.blocked?.(x,z)&&
    (!street.heightAt||Math.abs(street.heightAt(x,z)-y)<.05));
  const crossings=roofCrossings(available);
  return available.sort((a,b)=>distance(from,a.start)-distance(from,b.start)).map(({home,start,count})=>{
    const town=roofTownAt(start),across=crossings.get(home);
    const [near,aliases='']=places[home]??[town];
    const pin:MapPin={x:start.x,z:start.z,label:'Terraço · Casa '+(home+1)};
    const pair=across!==undefined;
    const note=near+' · '+(pair?'Salto até a Casa '+(across+1):count+' degraus');
    const terms=[pin.label,town,'terraços escadas telhados lajes',near,aliases,
      pair?'duplas salto saltar pulo pular':''].join(' ');
    return {home,pin,note,terms,pair,town,across};
  });
}
