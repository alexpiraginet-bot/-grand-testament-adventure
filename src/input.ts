// Controls. PC: WASD or arrows to walk, Shift to run, mouse to look (drag, or double-click the scene to lock the pointer),
// E to act, Space to jump or push off. Phone: stick on the left, drag on the right to look, thumb buttons to act.
import { JOY_CAPTURE_RATIO, JOY_RADIUS, stickOrigin, stickVector } from "./joystick.ts";

export type JumpMode = 'jump'|'swim'|'dive'|'climb'|'vault'|'brake'|'hidden';
// A HUD press names the action already shown to the player. The stick can
// return to centre (or cross to the other side) before the next game tick.
// Keyboard and gamepad poll their direction together with the jump.
type JumpRequest = { side?: number };
const jumps = {
  jump: ['Pular', 'Pular'],
  swim: ['Impulso', 'Impulso na água'],
  dive: ['Nadar', 'Saltar do barco e nadar'],
  climb: ['Subir', 'Subir da água'],
  brake: ['Frear', 'Frear o jumento'],
  vault: ['Subir', 'Subir na mureta'],
} as const;

// A second finger must work while the first is steering. Use pointerdown
// regardless of isPrimary. Keyboard and assistive technology activate once.
function press(button:HTMLElement,queue:()=>void) {
  const activate=(e:KeyboardEvent)=>e.key==='Enter'||e.key===' '||e.code==='Enter'||e.code==='NumpadEnter'||e.code==='Space';
  button.addEventListener('pointerdown',e=>{
    if(e.button!==0)return;
    e.preventDefault();queue();
  });
  button.addEventListener('keydown',e=>{
    if(!activate(e)||e.isComposing||e.ctrlKey||e.altKey||e.metaKey)return;
    e.preventDefault();if(!e.repeat)queue();
  });
  button.addEventListener('keyup',e=>{if(activate(e))e.preventDefault();});
  button.addEventListener('click',e=>{if(e.detail===0)queue();});
}

export class Input {
  move = { x: 0, y: 0 };          // x right, y forward, length <= 1
  run = false;
  look = { dx: 0, dy: 0 };        // accumulated pixels since the last read
  private actionQueued = false;
  private actionFinger:number|null=null;
  get actionHeld(){return this.actionFinger!==null||this.keys.has('KeyE')||this.keys.has('Enter');}
  private jumpQueued:JumpRequest|null = null;
  private displayedSide = 0;
  private jumpMode:JumpMode = 'hidden';
  private readonly jumpButton:HTMLButtonElement|null;
  private focusQueued = false;
  readonly touch: boolean;
  private keys = new Set<string>();
  private joyId: number | null = null;
  private joyOrigin = { x: 0, y: 0 };
  private joyRadius = JOY_RADIUS;
  private lookId: number | null = null;
  private lookLast = { x: 0, y: 0 };
  private dragging = false;
  private suspended = false;
  private resetControls: () => void;

  constructor(canvas: HTMLCanvasElement, joy: HTMLElement, knob: HTMLElement, actionBtn: HTMLElement,
    jumpBtn=document.querySelector<HTMLButtonElement>('#jump')) {
    this.jumpButton=jumpBtn;
    this.touch = matchMedia("(pointer: coarse)").matches || "ontouchstart" in window;
    joy.classList.toggle("rest", this.touch);           // on a phone the stick stays in view, waiting for the thumb
    const releaseStick = () => {
      this.joyId = null; this.move = { x: 0, y: 0 }; this.run = false;
      knob.style.transform = ""; joy.style.transform = ""; joy.classList.remove("on");
    };
    this.resetControls = () => {
      this.keys.clear(); this.actionFinger=null; this.actionQueued = false; this.focusQueued = false; this.jumpQueued = null; this.dragging = false;
      this.lookId = null; this.look = { dx: 0, dy: 0 }; releaseStick();
    };
    addEventListener("keydown", (e) => {
      if (this.suspended || e.defaultPrevented || e.isComposing || e.altKey || e.ctrlKey || e.metaKey || (e.target instanceof Element && e.target.closest("input, textarea, select, [contenteditable]"))) return;
      if (e.code==='Space'||e.key===' ') {
        if(this.jumpMode==='hidden'||(e.target instanceof Element && e.target.closest('button,a,summary,dialog,[role="button"],[role="dialog"]')))return;
        e.preventDefault();if(!e.repeat)this.queueJump();
        return;
      }
      if(e.repeat)return;
      // Closing a panel restores its HUD button for keyboard users. Once
      // movement or a game action resumes, Space belongs to the character.
      // Keep native activation while tabbing between controls. E and Q
      // also work before moving, e.g. to set off from the berth.
      if(/^(Key[WASDEQ]|Arrow(Up|Down|Left|Right))$/.test(e.code)){
        const focused=document.activeElement;
        if(focused instanceof HTMLButtonElement&&focused.closest('#hud')&&!focused.closest('dialog,[role="dialog"]'))focused.blur();
      }
      this.keys.add(e.code);
      if(e.code==='KeyQ')this.focusQueued=true;
      if (e.code === "KeyE" || (e.code === "Enter" && !(e.target instanceof Element && e.target.closest("button, a")))) this.actionQueued = true;
    });
    addEventListener("keyup", (e) => this.keys.delete(e.code));
    addEventListener("blur", () => this.resetControls());

    canvas.addEventListener("mousedown", (e) => { if (!this.suspended && (e.button === 0 || e.button === 2)) this.dragging = true; });
    addEventListener("mouseup", () => { this.dragging = false; });
    addEventListener("mousemove", (e) => {
      if (!this.suspended && (document.pointerLockElement === canvas || this.dragging)) {
        // Mouse reports relative pixels, often hundreds per frame on high-DPI
        // devices. Keep raw distance linear across frame and event rates.
        // Touch and right-stick controls have their own calibrated gains.
        this.look.dx += e.movementX * .5; this.look.dy += e.movementY * .5;
      }
    });
    canvas.addEventListener("dblclick", () => { if (!this.suspended && !this.touch) canvas.requestPointerLock?.(); });
    canvas.addEventListener("contextmenu", (e) => e.preventDefault());

    const t = (e: TouchEvent) => {
      if (this.suspended) return;
      for (const p of Array.from(e.changedTouches)) {
        if (e.type === "touchstart") {
          if (p.clientX < innerWidth * 0.45 && this.joyId === null) {
            // the resting centre, read from the layout (CSS places it; safe areas and rotation move it)
            const box = joy.getBoundingClientRect();
            const rest = { x: box.left + box.width / 2, y: box.top + box.height / 2 };
            const touchPt = { x: p.clientX, y: p.clientY };
            this.joyRadius = box.width / 2 || JOY_RADIUS;    // the drawn size sets how far the knob travels
            this.joyId = p.identifier; this.joyOrigin = stickOrigin(rest, touchPt, this.joyRadius * JOY_CAPTURE_RATIO);
            joy.style.transform = `translate(${this.joyOrigin.x - rest.x}px, ${this.joyOrigin.y - rest.y}px)`;
            joy.classList.add("on");
            this.steer(touchPt, knob);
          } else if (this.lookId === null) {
            this.lookId = p.identifier; this.lookLast = { x: p.clientX, y: p.clientY };
          }
        } else if (e.type === "touchmove") {
          if (p.identifier === this.joyId) {
            this.steer({ x: p.clientX, y: p.clientY }, knob);
          } else if (p.identifier === this.lookId) {
            this.look.dx += (p.clientX - this.lookLast.x) * 1.6; this.look.dy += (p.clientY - this.lookLast.y) * 1.6;
            this.lookLast = { x: p.clientX, y: p.clientY };
          }
        } else {
          if (p.identifier === this.joyId) releaseStick();
          if (p.identifier === this.lookId) this.lookId = null;
        }
      }
      if (e.cancelable) e.preventDefault();
    };
    for (const ev of ["touchstart", "touchmove", "touchend", "touchcancel"] as const) canvas.addEventListener(ev, t, { passive: false });
    actionBtn.addEventListener('pointerdown',e=>{
      if(!this.suspended&&e.button===0)this.actionFinger=e.pointerId;
    });
    const releaseAction=(e:PointerEvent)=>{if(e.pointerId===this.actionFinger)this.actionFinger=null;};
    addEventListener('pointerup',releaseAction);
    addEventListener('pointercancel',releaseAction);
    press(actionBtn,()=>this.queueAction());
    if(jumpBtn)press(jumpBtn,()=>this.queueJump(this.displayedSide));
  }

  /** The joystick writes move/run directly, and draws the knob where the thumb is (clamped to the rim). */
  private steer(touch: { x: number; y: number }, knob: HTMLElement) {
    const s = stickVector(this.joyOrigin, touch, this.joyRadius);
    knob.style.transform = `translate(${s.knob.x}px, ${s.knob.y}px)`;
    this.move = { x: s.x, y: s.y };
    this.run = s.run;
  }

  /** Reads the keyboard into move/run (the joystick writes them directly). */
  poll(pad?:{x:number;y:number;dx:number;dy:number;run:boolean}) {
    if (this.suspended) return;
    if(pad){this.look.dx+=pad.dx;this.look.dy+=pad.dy;}
    if(this.joyId!==null)return;
    const k = this.keys;
    const x = (k.has("KeyD") || k.has("ArrowRight") ? 1 : 0) - (k.has("KeyA") || k.has("ArrowLeft") ? 1 : 0);
    const y = (k.has("KeyW") || k.has("ArrowUp") ? 1 : 0) - (k.has("KeyS") || k.has("ArrowDown") ? 1 : 0);
    const l = Math.hypot(x, y) || 1;
    this.move = { x: x / l, y: y / l };
    this.run = k.has("ShiftLeft") || k.has("ShiftRight");
    if(!x&&!y&&pad){this.move={x:pad.x,y:pad.y};this.run ||= pad.run;}
  }

  takeAction(): boolean {
    const a = this.actionQueued; this.actionQueued = false; return a;
  }

  queueAction() { if (!this.suspended) this.actionQueued = true; }
  queueJump(side?:number){
    if(!this.suspended&&this.jumpMode!=='hidden')this.jumpQueued??={side};
  }
  takeJump(){const jump=this.jumpQueued;this.jumpQueued=null;return jump;}
  setJumpMode(mode:JumpMode,side=0){
    // The caption can remain “Nadar” when changing sides.
    this.displayedSide=mode==='dive'?side:0;
    if(this.jumpMode===mode)return;
    this.jumpMode=mode;
    if(mode==='hidden')this.jumpQueued=null;
    const btn=this.jumpButton;
    if(!btn)return;
    btn.hidden=this.suspended||mode==='hidden';
    if(btn.hidden&&btn===document.activeElement)btn.blur();
    if(mode==='hidden')return;
    const [word,label]=jumps[mode];
    btn.dataset.mode=mode;
    btn.setAttribute('aria-label',label);
    btn.querySelector('span')!.textContent=word;
    btn.querySelector('use')!.setAttribute('href','#i-'+(mode==='vault'?'climb':mode));
  }
  queueFocus(){if(!this.suspended)this.focusQueued=true;}
  takeFocus(){const value=this.focusQueued;this.focusQueued=false;return value;}

  setSuspended(suspended: boolean) {
    this.suspended = suspended; this.resetControls();
    if(this.jumpButton)this.jumpButton.hidden=suspended||this.jumpMode==='hidden';
  }

  takeLook() {
    const l = { ...this.look }; this.look.dx = 0; this.look.dy = 0; return l;
  }
}
