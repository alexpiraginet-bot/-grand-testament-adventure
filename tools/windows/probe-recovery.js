// This runs only inside a dedicated, off-screen Windows --probe instance.
// Install as checks/probe.js. Optional first line: window.recoveryRound = 2;
// Pair the same round on each build. Save the log before starting another run.
(async () => {
  "use strict";
  const host = window.chrome?.webview;
  if (!host || location.host !== "cafarnaum.example" || !new URLSearchParams(location.search).has("probe")) return;
  const log = (k, v) => host.postMessage("qa:log:" + k + " " + JSON.stringify(v));
  const check = (v, msg) => { if (!v) throw Error(msg); };
  const frame = () => new Promise(requestAnimationFrame);
  const wait = async (ok, name) => {
    const deadline = performance.now() + 112000;
    while (!ok()) {
      check(performance.now() < deadline, "Timeout " + name);
      await new Promise(r => setTimeout(r, 40));
    }
  };
  const el = id => document.getElementById(id);
  const round = window.recoveryRound ?? 1;
  const toggle = () => dispatchEvent(new KeyboardEvent("keydown", {key:"F8", code:"F8", bubbles:true, cancelable:true}));
  let pin = false, initial, g;
  try {
    await wait(() => window.__gta?.actions && !el("go").disabled, "startup");
    g = window.__gta;
    const state = () => g.neural();
    const verify = active => {
      const s = state(), d = g.display();
      check(d.width === 2560 && d.height === 1440 && d.quality === "ultra" && d.fx === "master" && g.backend === "WebGPU", "render config");
      check(!s.failed && !s.split && s.enabled === active && s.verified === active, "filter state");
      if (active) check(s.capture === "gpu" && s.transport === "shared" && s.stages.dual === 1, "GPU path");
    };
    initial = state().enabled;
    log("ENV", {round, build:g.build, gpu:g.gpu, window:[innerWidth,innerHeight], display:g.display(), backend:g.backend, initial});
    check(innerWidth === 1920 && innerHeight === 1080, "window");
    if (initial) {
      document.querySelector("#start [data-tool=settings]").click();
      check(el("rtx-switch").checked, "setting");
      el("rtx-switch").click();
      document.querySelector("#journal [data-do=close]").click();
    }
    el("visit-lake").click();
    await wait(() => g.residents().portraits.length && g.fauna().status === "ready" &&
      (!g.physics || g.physics().state === "ready"), "world");
    pin = true;
    const fixed = () => { if (pin) { g.cam.idle = 0; requestAnimationFrame(fixed); } };
    fixed();
    const view = () => [...g.camera().pos, g.cam.yaw, g.cam.pitch, g.cam.dist, g.player.pos.x, g.player.pos.z];
    const warm = async n => { for (let i = 0; i < n; i++) await frame(); };
    const scenes = [["vila", -8.869977523074866, 40.65647140979355, 0, .15], ["patio", -12.78, 43.7, -2.26, .17]];
    if (round % 2 === 0) scenes.reverse();
    for (const [name,x,z,yaw,pitch] of scenes) {
      g.teleport(x,z,yaw);
      g.cam.pitch = pitch;
      await warm(90);
      g.cam.yaw = yaw; g.cam.pitch = pitch;
      await warm(72);
      verify(false);
      const start = view();
      let drift = 0;
      function pose() {
        const now = view();
        for (let i = 0; i < start.length; i++) drift = Math.max(drift, Math.abs(now[i] - start[i]));
      }
      const sample = async (mode, count) => {
        const times = [], active = mode === "filter", post = mode === "off";
        let last = state().presented, drained = -1, switchCost = null;
        const begin = performance.now();
        let prev = begin;
        if (post) {
          toggle();
          switchCost = performance.now() - begin;
          check(!state().enabled, "F8 off");
        }
        while (times.length < count) {
          await frame();
          const s = state(), at = performance.now();
          check(!s.failed && at - begin < 108000, "clock or filter failure");
          if (active && last === s.presented) continue;
          if (active) check(s.presented === last + 1, "skipped presentation");
          else check(!s.enabled && s.presented === last, "late filtered frame");
          if (drained === -1 && !s.busy) drained = at - begin;
          last = s.presented;
          times.push(+((at - prev).toFixed(3)));
          prev = at;
          pose();
        }
        verify(active);
        check(drift < .05, "camera moved " + drift);
        const result = {name,mode,start,end:view(),drift,drained,switchCost,times};
        if (g.physics) {
          const {awake,sleeping,stepMs,p95Ms} = g.physics();
          result.physics = {awake,sleeping,stepMs,p95Ms};
        }
        log("WINDOW", result);
      };
      g.physics?.(true);
      await sample("native", 300);
      toggle();
      check(state().enabled, "F8 on");
      const wanted = state().presented + 48;
      await wait(() => state().failed || state().presented >= wanted, "filter");
      verify(true);
      g.physics?.(true);
      await sample("filter", 180);
      g.physics?.(true);
      await frame();
      await sample("off", 480);
      log("SCENE", {name,round,drift});
    }
    log("PASS", {round,build:g.build});
  } catch (error) {
    log("FAIL", {message:String(error),stack:error.stack?.slice(0,420)});
  } finally {
    pin = false;
    if (initial !== undefined && g?.neural()?.enabled !== initial && !g?.neural()?.failed) toggle();
    host.postMessage("qa:exit");
  }
})();
