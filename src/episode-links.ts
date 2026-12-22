// Each region has its own render loop. Only pass presentation options and the
// known installed transport, never credentials, remote URLs or a local token.
export type Chapter = "templo" | "galileia" | "episodios";
type Origin = Pick<Location, "search" | "hostname" | "hash">;

export function chapterHref(destination: Chapter, from: Origin = location): string {
  const query = new URLSearchParams(from.search), keep = new URLSearchParams();
  for (const key of ["gl", "q", "fx", "region", "tone", "tm", "ao", "shadow", "atmo", "exp"]) {
    const value = query.get(key);
    if (value && /^[a-z0-9.-]{1,18}$/i.test(value)) keep.set(key, value);
  }
  if (query.has("debug")) keep.set("debug", "");
  const installed = from.hostname === "cafarnaum.example";
  if (installed && query.has("probe") && query.has("debug")) keep.set("probe", "");
  if (destination === "episodios") keep.set("episodios", "1");
  const mode = installed && ["#nr=auto.shared", "#nr=1080.shared", "#view=auto.native"].includes(from.hash)
    ? from.hash : "";
  return (destination === "templo" ? "./templo.html" : "./index.html")
    + (keep.size ? "?" + keep.toString() : "") + mode;
}
