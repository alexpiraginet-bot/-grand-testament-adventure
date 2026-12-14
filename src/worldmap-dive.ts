import {distance} from './cartography.ts';
import type {Vec2} from './missions.ts';
import type {Terrain} from './terrain.ts';

// A direction to swim, not a gate for the dive action. The compass and
// visit checkpoint persist only a label and a pair of world coordinates.
export const DIVE_PIN=Object.freeze({x:-3.65,z:400.5,label:'Fundo de pedra'});
export const DIVE_TERMS=DIVE_PIN.label+' mergulho mergulhar mergulhos águas livres profundidade âncora anil boia corda';
export const DIVE_HINT='Use Mergulhar em qualquer trecho de água livre com mais de 3,1 m de profundidade.';
export const DIVE_GLYPH='M0 -8V0 M-3 -3L0 0L3 -3 M-8 3Q-6 1 -4 3T0 3T4 3T8 3 M-8 7Q-6 5 -4 7T0 7T4 7T8 7';

export function diveStop(free:boolean,terrain:Terrain,margin:number){
  const {x,z}=DIVE_PIN;
  return free&&terrain.meta.id==='cafarnaum'&&terrain.inside(x,z,margin)&&terrain.heightAt(x,z)<-3.1?DIVE_PIN:null;
}

export function diveAt(p:(Vec2&{label?:string})|null){
  return p?.label===DIVE_PIN.label&&distance(p,DIVE_PIN)<.01?DIVE_PIN:null;
}
