// Two page loads make a round trip. Only an explicit trip from *inside* the
// game may resume play on return. A direct visit or the episode list never
// chooses a save. The actual position stays in the usual save/checkpoint.
type Page = "templo" | "galileia";
export type Trip = { profile: string; mode: "exploration" | "story"; readStep?: number };
type Tab = Pick<Storage, "getItem" | "removeItem" | "setItem">;

export function tripInTab(directory: string, tab: () => Tab) {
  const key = "gta:temple-trip:" + directory;
  return {
    depart(to: Page, trip: Trip) {
      try {
        tab().setItem(key, JSON.stringify({ to, profile: trip.profile, mode: trip.mode, readStep: trip.readStep }));
      } catch { /* Storage can be disabled. The ordinary links still work. */ }
    },
    arrive(page: Page): Trip | null {
      try {
        const store = tab(), value = store.getItem(key);
        if (!value) return null;
        // Consume even bad or unexpected arrivals, before any async loading.
        store.removeItem(key);
        const next = JSON.parse(value);
        if (next?.to === page && typeof next.profile === "string" && next.profile &&
            (next.mode === "exploration" || next.mode === "story")) {
          const trip: Trip = { profile: next.profile, mode: next.mode };
          if (trip.mode === "story" && Number.isSafeInteger(next.readStep) && next.readStep >= 0) {
            trip.readStep = next.readStep;
          }
          return trip;
        }
      } catch { /* Invalid or unavailable browser storage. */ }
      return null;
    },
  };
}

export function currentTabTrip() {
  return tripInTab(new URL(".", location.href).pathname, () => sessionStorage);
}

export function followsHere(e: Pick<MouseEvent, "button" | "defaultPrevented" | "ctrlKey" | "metaKey" | "shiftKey" | "altKey">) {
  return !e.defaultPrevented && e.button === 0 && !(e.altKey || e.ctrlKey || e.metaKey || e.shiftKey);
}

export function returnMode(trip: Trip | null, profile: string, canVisit: boolean, canResume: boolean) {
  if (!trip || trip.profile !== profile) return null;
  if (trip.mode === "exploration") return canVisit ? trip.mode : null;
  return canResume ? trip.mode : null;
}

// Only the passage that was actually open for the resumed mission counts.
// A newer checkpoint from another tab must not unlock its next instruction.
export function returnReading(trip: Trip, mission: number) {
  return trip.mode === "story" && trip.readStep === mission ? mission : -1;
}
