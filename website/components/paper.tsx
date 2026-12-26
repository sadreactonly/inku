"use client";
import { createContext, useContext, useEffect, useState } from "react";
import { Contrast } from "lucide-react";

const modes = ["Grayscale", "1-bit", "Inverted"];
const Display = createContext({
  mode: modes[0],
  select: (_value: string) => {},
});
export function Paper({ children }: { children: React.ReactNode }) {
  const [mode, set] = useState(modes[0]);
  function select(value: string) {
    set(value);
    document.documentElement.dataset.paper = value;
    try {
      localStorage.setItem("inku-paper", value);
    } catch {
      /* Private browsing may block storage. */
    }
  }
  useEffect(() => {
    try {
      const saved = localStorage.getItem("inku-paper");
      if (saved && modes.includes(saved)) select(saved);
    } catch {
      /* Use the default paper. */
    }
  }, []);
  return (
    <Display.Provider value={{ mode, select }}>
      <svg width="0" height="0" aria-hidden="true">
        <defs>
          <filter id="threshold" colorInterpolationFilters="sRGB">
            <feColorMatrix type="saturate" values="0" />
            <feComponentTransfer>
              <feFuncR type="discrete" tableValues="0 1" />
              <feFuncG type="discrete" tableValues="0 1" />
              <feFuncB type="discrete" tableValues="0 1" />
            </feComponentTransfer>
          </filter>
        </defs>
      </svg>
      {children}
    </Display.Provider>
  );
}
export function PaperSwitch() {
  const { mode, select } = useContext(Display);

  return (
    <label className="paper-switch" title="Display mode">
      <Contrast size={21} />
      <select
        aria-label="Display mode"
        value={mode}
        onChange={(e) => select(e.target.value)}
      >
        {modes.map((m) => (
          <option key={m}>{m}</option>
        ))}
      </select>
    </label>
  );
}
