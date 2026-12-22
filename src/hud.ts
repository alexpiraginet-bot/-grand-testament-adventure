// The HUD in the DOM: mission line, counter, key prompt, subtitle, radar, progress bar, place plate, cards.
import type {Dwelling} from './dwelling-plan.ts';
import type {Station} from './market-layout.ts';
import {trailPrefix,type GalileeAtlas} from './galilee-atlas.ts';
import {drawVillage} from './cartography.ts';
import {drawRadarMarks} from './radar.ts';
import type { EpisodeData, Fala, State, Vec2 } from "./missions.ts";
import { counterTotal, readingTime } from "./missions.ts";
import type { WorldMeta } from "./terrain.ts";
import { SECTIONS, SHORT } from "./credits.ts";
import { buildJourneyHint, journeyNarrative, journeyRoute, sceneDevelopmentNotice, SCENE_DEVELOPMENT_NOTICE } from './journey.ts';
import type { Segment } from './world-layout.ts';
import { ORIGIN_LABEL, PLACE_NOTICE, placeNoticeOpacity, type Place } from "./places.ts";
import type {TeachingView} from './teaching-journey.ts';

const $ = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;

/** Compact touch layouts hide the guidance paragraph. Let the player see
 * the next choice before tapping, without turning a greeting into consent. */
export function previewNextAction(button:HTMLButtonElement,next?:{id:string;label:string}){
  const id=next?.id;
  const hint=id==='basket:help'?'Ajudar':id?.startsWith('loan:ask-')?'Pedir o leme':
    id?.startsWith('loan:return-')?'Devolver':id?.startsWith('passage:')?'Passagem':
    id==='well:follow'?'Acompanhar':id==='well:stop'?'Dispensar':id==='well:manual'?'Sozinho':
    id?.startsWith('bond:pat:')?'Carinho':id?.startsWith('bond:call:')?'Assobiar':id==='bond:stop'?'Parar':
    id==='well:thanks'?'Agradecer':id?.startsWith('well:')?'Poço':
    id?.startsWith('gift:')?'Dar figos':id?.startsWith('roof:run:')?'Cruzar o vão':
    id?.startsWith('roof:up:')?'Subir':id==='shore:return'?'Voltar':
    id==='anchor:look'?'Âncora':id==='anchor:ask'?'Corda':id==='anchor:tell'?'Avisar':
    id==='anchor:tie'?'Boia':id==='shore:rise'?'Subir':id==='shore:dive'?'Mergulhar':undefined;
  if(hint&&next){
    // Two neighbours can offer the same short action. Update the spoken
    // name even when the compact hint stays the same.
    const label='Trocar ação para '+next.label+'. Confirme no botão de ação.';
    if(hint!==button.dataset.preview)button.dataset.preview=hint;
    if(button.getAttribute('aria-label')!==label)button.setAttribute('aria-label',label);
  }else if(button.hasAttribute('data-preview')){
    delete button.dataset.preview;
    button.setAttribute('aria-label','Trocar alvo da ação');
  }
}

export type RadarMark = { pos: Vec2; kind: "follower" };

/** The next step has not been read in the Bible yet (bible.ts): the mission line asks for it, with the reference. */
export type Sealed = { ref: string };
const SEALED_OBJECTIVE = "Abra a Bíblia";
const sealedGuidance = (touch: boolean) => touch
  ? "Toque em “Abra a Bíblia” para ler o próximo passo."
  : "Aperte B, ou clique em “Abra a Bíblia”, para ler o próximo passo.";

/** What the HUD shows while the player explores after the episode (freeroam.ts). */
export type RoamView = {
  kind: "return" | "line" | "free";
  activity?: string;
  objective: string;              // the mission line's text
  dist: number | null;            // metres to the way back's end, when there is one
  line: Fala | null;              // the clause on screen
  narrative: string;              // the game's own words when this stage begins ("Narrativa do jogo")
  guidance: string;               // after them, plain guidance ("Orientação")
  routes: readonly Segment[];     // the walkable way to the goal, for the radar's dots
};

export class Hud {
  private radar: HTMLCanvasElement;
  private ctx: CanvasRenderingContext2D;
  private map: HTMLImageElement;
  private lastMission = -1;
  private lastDone = -1;
  private doneFlash = 0;
  private bars: HTMLElement[] = [];
  private ep: EpisodeData;
  private meta: WorldMeta;
  private journey: HTMLParagraphElement;
  private journeyBody: HTMLSpanElement;
  private journeyLabel: HTMLSpanElement;
  private sceneNotice: HTMLParagraphElement;
  private actionAnnouncement: HTMLParagraphElement;
  private teachingPhase = '';
  private routes: readonly Segment[];
  private journeyMission = -1;
  private narrativeLeft = 0;
  private roamKind = "";
  private foundOnRadar: readonly Place[] = [];
  private placeLeft = 0;                 // game seconds the place notice still has on screen
  private reducedMotion = matchMedia("(prefers-reduced-motion: reduce)").matches;
  readonly radiusM = 58;
  private homes:readonly Dwelling[]=[];
  private stalls:readonly Station[]=[];
  route:readonly Vec2[]=[];
  private pin:()=>Vec2|null=()=>null;
  private atlas?:GalileeAtlas|null;
  setVillage(homes:readonly Dwelling[],stalls:readonly Station[],pin:()=>Vec2|null,atlas?:GalileeAtlas|null){
    this.atlas=atlas;
    this.homes=homes;this.stalls=stalls;this.pin=pin;
  }

  constructor(ep: EpisodeData, meta: WorldMeta, map: HTMLImageElement, touch: boolean, routes:readonly Segment[] = []) {
    this.ep = ep; this.meta = meta; this.map = map;
    this.routes=routes;
    this.radar = $("radar") as HTMLCanvasElement;
    this.ctx = this.radar.getContext("2d")!;
    this.journey=document.createElement('p');this.journey.id='journey';this.journey.className='journey';this.journey.hidden=true;
    this.journeyLabel=document.createElement('span');this.journeyLabel.className='journey-label';this.journeyLabel.textContent='Narrativa do jogo';
    this.journeyBody=document.createElement('span');this.journeyBody.className='journey-body';
    this.journey.append(this.journeyLabel,this.journeyBody);$('counter').after(this.journey);
    this.sceneNotice=document.createElement('p');this.sceneNotice.id='scene-development';this.sceneNotice.className='journey';
    this.sceneNotice.hidden=true;this.sceneNotice.setAttribute('role','status');this.journey.after(this.sceneNotice);
    this.actionAnnouncement=document.createElement('p');this.actionAnnouncement.className='action-announcement';
    this.actionAnnouncement.setAttribute('role','status');this.actionAnnouncement.setAttribute('aria-live','polite');
    this.actionAnnouncement.setAttribute('aria-atomic','true');$('hud').append(this.actionAnnouncement);
    $("title").textContent = ep.titulo;
    $("ref").textContent = ep.ref_pt;
    $("how").classList.toggle('on-touch',touch);
    const bar = $("bar");
    bar.innerHTML = ep.missoes.map(() => "<i><b></b></i>").join("");
    this.bars = Array.from(bar.querySelectorAll("b"));
    const g = meta.center;
    const lat = Math.abs(g.lat).toFixed(2).replace(".", ","), lon = Math.abs(g.lon).toFixed(2).replace(".", ",");
    $("plate").innerHTML = `<div class="l"></div><div class="c">${lat}° N · ${lon}° L</div><div class="r"></div>`;
    $("plate").querySelector(".l")!.textContent = ep.lugar;
    $("plate").querySelector(".r")!.textContent = ep.ref_pt;
    $("endt").textContent = ep.titulo;
    $("endr").textContent = `Recriação · ${ep.ref_pt}`;
    $("endcred").innerHTML = SHORT.map((l) => `<li>${l}</li>`).join("");
    $("credbody").innerHTML = SECTIONS.map((s) => `<h4>${s.h}</h4>${s.quote ? `<blockquote>${s.quote}</blockquote>` : ""}${s.p.map((p) => `<p>${p}</p>`).join("")}`).join("");
    let returnCreditFocus:HTMLElement|null=null;
    const open = (e: Event) => {
      e.preventDefault();
      returnCreditFocus=$('start').hidden?$('pausebtn'):$('credlink');
      $('credits').hidden=false;
      $('credits').scrollTop=$('credbody').scrollTop=0;
      $('credclose').focus({preventScroll:true});
    };
    $("credbtn").addEventListener("click", open);
    $("credlink").addEventListener("click", open);
    $("credclose").addEventListener("click", () => {
      $("credits").hidden = true; returnCreditFocus?.focus({preventScroll:true});
    });
    // Credits and the cross-device save predate native dialog. Keep escape
    // and the tab sequence here so they never reach the game underneath.
    window.addEventListener('keydown',e=>{
      const panel=!$('credits').hidden?$('credits'):!$('nuvem').hidden?$('nuvem'):null;
      if(!panel||document.querySelector('dialog[open]'))return;
      if(e.key==='Escape'){
        e.preventDefault();e.stopImmediatePropagation();
        $(panel.id==='credits'?'credclose':'nclose').click();return;
      }
      if(e.key!=='Tab')return;
      const stops=[...panel.querySelectorAll<HTMLElement>('button:not(:disabled),a[href],input:not(:disabled),[tabindex="0"]')]
        .filter(el=>el.getClientRects().length);
      if(!stops.length)return;
      const i=stops.indexOf(document.activeElement as HTMLElement);
      if(i<0||(e.shiftKey?i===0:i===stops.length-1)){
        e.preventDefault();stops[e.shiftKey?stops.length-1:0].focus();
      }
    },true);
    if (touch) { $("key").hidden = true; }
  }

  show() {
    const active=document.activeElement;
    if(active instanceof HTMLElement&&$('start').contains(active))active.blur();
    this.journeyMission=-1;this.narrativeLeft=0;$("hud").hidden = false; $("start").hidden = true;
  }

  /** Called after the mission/roam draw. The same receiver is used by main's dispatcher. */
  contextAction(label:string|null,touch:boolean){
    $('prompt').hidden=!label||touch;
    $('promptt').textContent=label??'';
    const button=$('act') as HTMLButtonElement;
    button.hidden=!label;button.disabled=!label;
    button.setAttribute('aria-label',label??'Ação');
    $('actt').textContent=touch&&label?.startsWith('Pedir passagem · ')?'Pedir passagem':label??'';
  }
  conversation(text:string|null,speaker?:string){
    const spoken=text?`${speaker??'Simão'}. Narrativa do jogo. ${text}`:'';
    if(this.actionAnnouncement.textContent!==spoken)this.actionAnnouncement.textContent=spoken;
    if(!text)return;
    $('sub').hidden=false;
    if($('subt').textContent!==text)$('subt').textContent=text;
    const who=(speaker??'Simão').toLocaleUpperCase('pt-BR');
    const title=who.includes('NARRATIVA DO JOGO')?who:who+' · NARRATIVA DO JOGO';
    if($('subr').textContent!==title)$('subr').textContent=title;
  }

  teaching(v:TeachingView,s:State,pos:Vec2,heading:number,followers:RadarMark[],dt:number,touch:boolean,announce:boolean,storageNotice:string,notice:string|null=null,regional=''){
    if(this.teachingPhase!==v.phase){this.teachingPhase=v.phase;this.narrativeLeft=7;}
    const routes=v.route.slice(1).map((point,i)=>({ax:v.route[i].x,az:v.route[i].z,bx:point.x,bz:point.z,r:1.5}));
    this.roam({kind:v.line?'line':'free',objective:v.objective,dist:v.dist,line:v.line??(announce?v.announce:null),
      narrative:v.narrative,guidance:[regional||v.guidance,storageNotice].filter(Boolean).join(' '),routes},s,pos,heading,v.goal,followers,notice,dt,touch);
    $('mk').textContent='CAFARNAUM · ENSINAMENTOS';
    $('ref').textContent=v.ref;
    const plateReference=$('plate').querySelector('.r');
    if(plateReference&&plateReference.textContent!==v.ref)plateReference.textContent=v.ref;
    this.sceneNotice.hidden=!v.scene;
    if(this.sceneNotice.textContent!==v.scene)this.sceneNotice.textContent=v.scene;
  }

  /** The start card's buttons and the line about saving. */
  startCard(o: { primary: string; secondary?: string; note: string }) {
    const go = $("go") as HTMLButtonElement, novo = $("novo") as HTMLButtonElement, note = $("savenote");
    go.disabled = false; go.textContent = o.primary;
    novo.hidden = !o.secondary; if (o.secondary) novo.textContent = o.secondary;
    note.hidden = !o.note; note.textContent = o.note;
  }

  /** The "Progresso salvo" pill, for a moment. */
  flashSaved() {
    const el = $("saved");
    el.hidden = true; void el.offsetWidth; el.hidden = false;     // restart the fade
    clearTimeout(this.savedTimer);
    this.savedTimer = setTimeout(() => { el.hidden = true; }, 2300);
  }
  private savedTimer: ReturnType<typeof setTimeout> | undefined;

  /** The places already found that are not sourced places (those are always on the radar): drawn with another mark. */
  setFoundPlaces(places: readonly Place[]) { this.foundOnRadar = places.filter((p) => p.origem !== "fonte"); }

  /** The mission line's words; `sealed` when they ask for the Bible. Its name for assistive technology says what a
   * press does. */
  private setObjective(text: string, sealed: boolean) {
    const obj = $("obj");
    if ($("objt").textContent !== text) { $("objt").textContent = text; obj.setAttribute("aria-label", sealed ? "Abrir a Bíblia para ler o próximo passo" : `${text}. Abrir a Bíblia`); }
    obj.classList.toggle("sealed", sealed);
  }

  /** The counter's label and marks (as many as the passage names), `filled` of them on. */
  private drawCounter(filled: number) {
    const total = counterTotal(this.ep);
    const c = $("counter");
    if (c.childElementCount !== total + 1) c.innerHTML = `<span>${this.ep.contador.rotulo.toUpperCase()}</span>` + "<i></i>".repeat(total);
    c.querySelectorAll("i").forEach((el, i) => el.classList.toggle("on", i < filled));
  }

  /** A place of the region was just found (places.ts): its name, what kind of fact it is, and the count, for a moment. */
  placeFound(place: Place, found: number, total: number) {
    const el = $("placefound");
    $("placecount").textContent = `Lugar encontrado · ${found} de ${total}`;
    $("placename").textContent = place.nome;
    $("placenote").textContent = `${place.ref ? `${place.ref} · ` : ""}${ORIGIN_LABEL[place.origem]}`;
    this.placeLeft = PLACE_NOTICE.stay;
    el.style.opacity = String(placeNoticeOpacity(this.placeLeft, this.reducedMotion));
    el.hidden = false;
  }

  /** The place notice lives in game time (places.ts placeNoticeOpacity), as update() and roam() receive it each frame. */
  private tickPlace(dt: number) {
    if (this.placeLeft <= 0) return;
    this.placeLeft -= dt;
    const el = $("placefound");
    if (this.placeLeft <= 0) { el.hidden = true; return; }
    el.style.opacity = String(placeNoticeOpacity(this.placeLeft, this.reducedMotion));
  }

  /** Exploring after the episode: the same panels, fed by freeroam.ts instead of the mission. */
  roam(v: RoamView, s: State, pos: Vec2, heading: number, goal: Vec2 | null, followers: RadarMark[], notice: string | null, dt: number,
    touch = false, sealed: Sealed | null = null, castComplete=false) {
    this.tickPlace(dt);
    const mk = v.activity??(v.kind === "free" ? "EXPLORAÇÃO LIVRE" : "EPÍLOGO");
    if ($("mk").textContent !== mk) $("mk").textContent = mk;
    const closed = sealed && v.kind === "return";
    this.setObjective(closed ? SEALED_OBJECTIVE : v.objective, !!closed);
    $("obj").classList.remove("done");
    this.lastMission = -2;                                          // update() rewrites these if it ever runs again
    $("dist").textContent = closed ? sealed.ref : v.dist===null ? "" : v.dist>=1000 ?
      (Math.round(v.dist/100)/10).toFixed(1).replace('.',',')+' km' : `${Math.round(v.dist)} m`;
    this.drawCounter(s.filled);                                     // built here too: exploring may start without a mission
    if (v.kind !== this.roamKind) { this.roamKind = v.kind; this.narrativeLeft = 7; }
    this.narrativeLeft = Math.max(0, this.narrativeLeft - dt);
    const narrated = this.narrativeLeft > 0 && !notice && v.kind !== "line";
    const text = v.kind === "line" ? "" : notice ?? (narrated ? v.narrative : closed ? sealedGuidance(touch) : v.guidance);
    this.journey.classList.toggle('boundary',!!notice);
    this.journey.classList.toggle('opening',false);
    this.journey.hidden = !text;
    const label = narrated ? "Narrativa do jogo" : "Orientação";
    if (this.journeyLabel.textContent !== label) this.journeyLabel.textContent = label;
    if (this.journeyBody.textContent !== text) this.journeyBody.textContent = text;
    // the way back and its verse tell of those who followed him; none is drawn yet, and the HUD says so (R9)
    const scene = v.kind === "free" || castComplete ? "" : SCENE_DEVELOPMENT_NOTICE;
    this.sceneNotice.hidden = !scene;
    if (this.sceneNotice.textContent !== scene) this.sceneNotice.textContent = scene;
    $("prompt").hidden = true; $("act").hidden = true;
    const sub = $("sub");
    sub.hidden = !v.line;
    if (v.line) {
      $("subt").textContent = `“${v.line.texto}”`;
      $("subr").textContent = `BÍBLIA LIVRE · ${v.line.ref.toUpperCase()}`;
    }
    this.bars.forEach((b) => { b.style.width = "calc(100% - 2px)"; });
    this.drawRadar(pos, heading, goal, followers, s.time, v.routes);
  }

  update(s: State, pos: Vec2, heading: number, goal: Vec2 | null, dist: number | null, followers: RadarMark[], touch: boolean, dt: number,
    notice: string | null = null, sealed: Sealed | null = null, castComplete=false) {
    this.tickPlace(dt);
    const ep = this.ep, n = ep.missoes.length;
    const k = Math.min(s.mission, n - 1);
    const m = ep.missoes[k];
    // a mission just ticked: hold its line with the check for a moment before the next one comes in
    const lastDone = s.completedAt.length - 1;
    if (lastDone !== this.lastDone) { this.lastDone = lastDone; this.doneFlash = lastDone >= 0 ? 1.4 : 0; }
    this.doneFlash = Math.max(0, this.doneFlash - dt);
    const showing = this.doneFlash > 0 ? lastDone : k;
    const done = this.doneFlash > 0 || s.phase === "done";
    if (showing !== this.lastMission || done !== $("obj").classList.contains("done")) {
      this.lastMission = showing;
      $("mk").textContent = `MISSÃO ${showing + 1} DE ${n}`;
      $("obj").classList.toggle("done", done);
    }
    // until the Bible is opened for this step, the line asks for it and carries the verse's reference (bible.ts)
    const closed = sealed !== null && !done && s.phase === "play";
    this.setObjective(closed ? SEALED_OBJECTIVE : ep.missoes[showing].objetivo, closed);
    $("dist").textContent = closed ? sealed.ref : !done && dist !== null ? `${Math.round(dist)} m` : "";

    this.drawCounter(s.filled);

    // Give each encounter a short editorial introduction, then switch to contextual help.
    // Do not compete with scripture, completion cards or the previous mission's tick animation.
    if(s.phase==='play'&&this.doneFlash===0&&s.mission!==this.journeyMission){
      this.journeyMission=s.mission;this.narrativeLeft=7;
    }
    this.narrativeLeft=Math.max(0,this.narrativeLeft-dt);
    const guidance=closed?sealedGuidance(touch):buildJourneyHint(s,dist,touch);
    const narrated=this.narrativeLeft>0&&!s.promptVisible;
    // a notice from the game (the edge of the region) takes the place of the guidance, never of a line or a tick
    const journeyText=s.phase==='play'&&this.doneFlash===0
      ?(notice??(narrated?journeyNarrative(s.mission):guidance)):'';
    this.journey.classList.toggle('boundary',!!notice);
    this.journey.classList.toggle('opening',!!journeyText&&narrated&&!notice);
    this.journey.hidden=!journeyText;
    const journeyLabel=narrated&&!notice?'Narrativa do jogo':'Orientação';
    if(this.journeyLabel.textContent!==journeyLabel)this.journeyLabel.textContent=journeyLabel;
    if(this.journeyBody.textContent!==journeyText)this.journeyBody.textContent=journeyText;
    const scene=sceneDevelopmentNotice(s,dist,castComplete);                    // `notice` is this branch's edge-of-region notice
    this.sceneNotice.hidden=!scene;
    if(this.sceneNotice.textContent!==scene)this.sceneNotice.textContent=scene;

    const pr = $("prompt"), act = $("act");
    const label = m.acao ?? "";
    pr.hidden = !(s.promptVisible && s.phase === "play") || touch;     // on a phone the round button is the prompt
    $("promptt").textContent = label;
    act.hidden = !touch || !(s.promptVisible && s.phase === "play");
    if (!act.hidden) $("actt").textContent = label;           // the hand stays; only its word changes

    const sub = $("sub");
    sub.hidden = !s.line;
    if (s.line) {
      $("subt").textContent = `“${s.line.texto}”`;
      $("subr").textContent = `BÍBLIA LIVRE · ${s.line.ref.toUpperCase()}`;
    }

    // progress: done segments full; the current one fills with the reading of its line, or with the walk to the goal
    this.bars.forEach((b, i) => {
      let f = i < s.completedAt.length ? 1 : 0;
      if (i === s.completedAt.length && s.phase === "line" && s.line) f = 1 - s.lineLeft / readingTime(s.line.texto);
      b.style.width = `calc(${Math.max(0, Math.min(1, f)) * 100}% - 2px)`;
    });

    this.drawRadar(pos, heading, goal, followers, s.time);
  }

  private drawRadar(pos: Vec2, heading: number, goal: Vec2 | null, followers: RadarMark[], t: number, routes: readonly Segment[] = this.routes) {
    const ctx = this.ctx, S = this.radar.width, c = S / 2, meta = this.meta;
    const ppm = c / this.radiusM;                                  // canvas px per metre
    ctx.save();
    ctx.fillStyle = "#e2cda4"; ctx.fillRect(0, 0, S, S);
    // the map image covers the world square, north up; the radar stays north up, as in the reels
    const iw = this.map.width, k = iw / meta.size;                 // image px per metre
    const sw = (2 * this.radiusM) * k;
    const sx = (pos.x + meta.size / 2) * k - sw / 2, sy = (pos.z + meta.size / 2) * k - sw / 2;
    ctx.imageSmoothingEnabled = true;
    const toR = (p: Vec2) => ({ x: c + (p.x - pos.x) * ppm, y: c + (p.z - pos.z) * ppm });

    if(this.atlas&&Math.max(Math.abs(pos.x),Math.abs(pos.z))+this.radiusM>=meta.size/2)
      this.atlas.relief(ctx,toR,ppm,S,S);
    else ctx.drawImage(this.map,sx,sy,sw,sw,0,0,S,S);
    this.atlas?.paths(ctx,toR,ppm,S,S);
    drawVillage(ctx,toR,ppm,S,S,this.homes,this.stalls);
    const mark=this.pin();
    if(mark){goal=mark;routes=[];}
    const path=goal?(mark&&this.route.length?this.route:journeyRoute(routes,pos,goal)):[];
    const places=[
      ...meta.places.map(p=>({...toR(p),name:p.nome,source:true})),
      ...this.foundOnRadar.map(p=>({...toR(p),name:p.nome,source:false})),
    ];
    drawRadarMarks(ctx,places,followers.map(f=>toR(f.pos)),trailPrefix(path,pos,this.radiusM*1.5).map(toR),goal?toR(goal):null,!!mark,
      this.reducedMotion?0:(Math.sin(t*4)+1)/2);
    // the player's arrow
    ctx.translate(c, c); ctx.rotate(heading);
    ctx.lineJoin='round';
    ctx.beginPath(); ctx.moveTo(0, -24); ctx.lineTo(16, 17); ctx.lineTo(0, 9); ctx.lineTo(-16, 17); ctx.closePath();
    ctx.fillStyle = "#fff"; ctx.fill(); ctx.lineWidth = 3.5; ctx.strokeStyle = "#14202e"; ctx.stroke();
    ctx.restore();
  }

  end(filled: number) {
    $("endc").textContent = `${filled} ${this.ep.contador.rotulo}`;
    $("end").hidden = false;
  }
}
