import { PAD, PadReader, Repeat, direction, faces, gameAxes, hasInput } from "../gamepad-input.ts";
import { controls, clearFocus } from "../gamepad-focus.ts";

type Commands = { pause:()=>void; act:()=>void; face:()=>void; key:HTMLElement };

/** Reuse the Galilee dead zones, layout and neutral-on-connect rule. Only
 * hand input to the current surface. A held stick cannot move both menus
 * and the player when resuming. */
export function templePad(commands:Commands) {
  const reader = new PadReader(), repeat = new Repeat();
  const start = document.getElementById("start")!, end = document.getElementById("end")!;
  const menu = document.getElementById("travel") as HTMLDialogElement;
  let neutral = true, previous = "", connected = typeof navigator.getGamepads === "function";
  const reset = () => { reader.clear(); repeat.clear(); neutral = true; };
  const keyboard = () => { clearFocus(); commands.key.textContent = "E"; };
  window.addEventListener("blur",reset);
  window.addEventListener("keydown",keyboard);
  window.addEventListener("pointerdown",keyboard);
  return (now:number,dt:number) => {
    if (!connected || document.hidden || !document.hasFocus()) return;
    let p;
    try { p = reader.sample(navigator.getGamepads()); } catch { connected = false; return; }
    if (!p) { if (commands.key.textContent !== "E") keyboard(); return; }
    const surface = menu.open ? menu : !end.hidden ? end : !start.hidden ? start : null;
    const mode = surface?.id ?? "play";
    if (mode !== previous) { previous=mode; neutral=true; repeat.clear(); }
    if (neutral && !p.x && !p.y && !p.rx && !p.ry) neutral=false;
    if (hasInput(p)) commands.key.textContent=faces[p.style].a;
    if (surface) {
      if (surface === menu && p.pressed & (PAD.east|PAD.menu)) { menu.close(); return; }
      const dir=repeat.tick(neutral ? 0 : direction(p), now);
      if (dir || p.pressed & PAD.south) {
        controls(surface,dir,!!(p.pressed & PAD.south),surface === menu ? "#resume" : surface === start ? "#go" : "#again");
      }
      return;
    }
    if (p.pressed & PAD.menu) { commands.pause(); return; }
    if (p.pressed & PAD.south) commands.act();
    if (p.pressed & PAD.r3) commands.face();
    return neutral ? undefined : gameAxes(p,dt);
  };
}
