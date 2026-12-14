import {parseDensity,type Density} from './simulation-settings.ts';

export const QUALITY=['auto','low','high','ultra'] as const;
export const SCALE=['auto','75','100','125','150','200'] as const;
export const WORLD_MODE=['auto','town','galilee'] as const;
export const WINDOWS_HEIGHT=['720','1080','1440'] as const;
const POST=['off','alto','master'] as const;
export type Preferences={region:typeof WORLD_MODE[number];windowHeight:typeof WINDOWS_HEIGHT[number];density:Density;clayContacts:boolean;quality:typeof QUALITY[number];scale:typeof SCALE[number];fx:typeof POST[number];
  voices:number;sensitivity:number;compact:boolean;fps:boolean;autoCamera:boolean;shake:boolean;subtitles:number};
export const defaults:Preferences={region:'auto',windowHeight:'1440',density:'auto',clayContacts:true,quality:'auto',scale:'auto',fx:'off',voices:75,sensitivity:100,compact:false,fps:false,autoCamera:true,shake:true,subtitles:100};
const KEY='gta:preferences-v1';

function bound(n:unknown,lo:number,hi:number){
  return typeof n==='number'&&Number.isFinite(n)?Math.min(hi,Math.max(lo,Math.round(n))):100;
}
export function sanitisePreferences(input:unknown):Preferences{
  if(!input||typeof input!=='object')return {...defaults};
  const v=input as Preferences;
  return {
    region:WORLD_MODE.includes(v.region)?v.region:'auto',
    windowHeight:WINDOWS_HEIGHT.includes(v.windowHeight)?v.windowHeight:defaults.windowHeight,
    density:parseDensity(v.density),clayContacts:v.clayContacts!==false,
    quality:QUALITY.includes(v.quality)?v.quality:'auto',
    scale:SCALE.includes(v.scale)?v.scale:'auto',
    fx:POST.includes(v.fx)?v.fx:'off',
    voices:typeof v.voices==='number'&&Number.isFinite(v.voices)?bound(v.voices,0,100):defaults.voices,
    sensitivity:bound(v.sensitivity,35,200),compact:v.compact===true,fps:v.fps===true,
    autoCamera:v.autoCamera!==false,shake:v.shake!==false,subtitles:bound(v.subtitles,85,150),
  };
}
export function readPreferences(){
  try{return sanitisePreferences(JSON.parse(localStorage.getItem(KEY)??'null'));}catch{return {...defaults};}
}
export function storePreferences(p:Preferences){
  try{localStorage.setItem(KEY,JSON.stringify(sanitisePreferences(p)));return true;}catch{return false;}
}
export function renderRatio(scale:Preferences['scale'],mobile:boolean,quality:string,dpr:number,w:number,h:number){
  const preferred=scale==='auto'?Math.min(dpr,mobile?1.25:quality==='low'?1.5:2):Number(scale)/100;
  const max=mobile?2850000:10368000;
  return Math.min(preferred,Math.sqrt(max/(Math.max(1,w)*Math.max(1,h))),8192/Math.max(w,h,1));
}
