import type {Kind} from './props.ts';

/** Design values in kg and kg/m³ (effective density includes trapped air).
 * Static shop/house stock stays anchored. A tray and its contents travel
 * as one article, independently of the merchant's trade ledger. */
type Material={name:string;mass:number;friction:number;bounce:number;density:number;push:number};
export const GOODS:Record<Kind,Material>={
  basket: {name:'cesto',mass:1.25,friction:.61,bounce:.19,density:190,push:.95},
  coil:   {name:'rolo de corda',mass:2.35,friction:.73,bounce:.13,density:760,push:.72},
  jar:    {name:'jarro',mass:4.1,friction:.48,bounce:.24,density:1680,push:.69},
  pitcher:{name:'jarro de barro',mass:2.7,friction:.54,bounce:.22,density:1550,push:.72},
  bread:  {name:'cesto de pães',mass:1.8,friction:.62,bounce:.12,density:360,push:.86},
  fruit:  {name:'cesto de frutas',mass:4.9,friction:.59,bounce:.1,density:730,push:.58},
  grain:  {name:'cesto de grãos',mass:4.7,friction:.64,bounce:.1,density:810,push:.58},
  fish:   {name:'bandeja de peixe',mass:3.2,friction:.47,bounce:.13,density:880,push:.76},
  bench:  {name:'banco',mass:14,friction:.52,bounce:.12,density:690,push:.46},
  stall:  {name:'banca',mass:94,friction:.8,bounce:.11,density:720,push:.23},
  amphora:{name:'ânfora cheia',mass:32,friction:.7,bounce:.17,density:1260,push:.31},
  stone:  {name:'pedra',mass:.26,friction:.51,bounce:.35,density:2660,push:1.08},
};
export const CARRY_KG=5;
export const SOLID=1,LOOSE=2,PERSON=4,HULL=8;
export const mask=(a:number,b:number)=>(a<<16)|b;
export const wallMask=mask(SOLID,LOOSE);
export const freeMask=mask(LOOSE,SOLID|LOOSE|PERSON|HULL);
