import "./episodes.css";
import { chapterHref } from "./episode-links.ts";
import { episodeProgress, LocalSaveStore } from "./save.ts";
import temple from "./data/templo.json" with { type: "json" };

export function setupEpisodes(galilee: { id: string; titulo: string; ref_pt: string }) {
  const dialog = document.getElementById("episodes") as HTMLDialogElement;
  const open = document.getElementById("episodes-btn")!;
  const close = document.getElementById("episodes-close")!;
  const go = document.getElementById("go") as HTMLButtonElement;
  const here = document.getElementById("episode-galilee") as HTMLButtonElement;
  const there = document.getElementById("episode-templo") as HTMLAnchorElement;
  there.href = chapterHref("templo");
  const rows = [[here, galilee], [there, temple]] as const;
  function show() {
    if (dialog.open) return;
    const save = new LocalSaveStore().load(Date.now());
    for (const [row, episode] of rows) {
      row.querySelector("strong")!.textContent = episode.titulo;
      row.querySelector(".ep-ref")!.textContent = episode.ref_pt;
      const progress = episodeProgress(save, episode.id);
      row.querySelector(".ep-state")!.textContent = progress.completions ? "Concluído" :
        save.current?.episode === episode.id ? "Continuar" : "";
    }
    dialog.showModal();
    here.focus({preventScroll:true});
  }
  open.addEventListener("click", show);
  close.addEventListener("click", () => dialog.close());
  dialog.addEventListener("click", event => {
    if (event.target === dialog) {
      const box = dialog.getBoundingClientRect();
      if (event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom) dialog.close();
    }
  });
  here.addEventListener("click", () => {
    dialog.close();
    if (!go.disabled) go.click();
    else open.focus();
  });
  // The chapter list has no dependency on a resident, WebGPU, or the Galilee
  // load. A player can enter Jerusalem while the lake is still preparing.
  const url = new URL(location.href);
  if (url.searchParams.get("episodios") === "1") {
    url.searchParams.delete("episodios");
    history.replaceState(history.state, "", url);
    show();
  }
}
