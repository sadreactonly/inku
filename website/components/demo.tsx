"use client";
import { useState } from "react";
import { Minus, Plus, RotateCcw, FileCode, Copy, Check } from "lucide-react";
import { Button } from "./ui/button";
export function Snippet({
  code,
  language,
}: {
  code: string;
  language?: string;
}) {
  const [status, set] = useState("");
  async function copy() {
    try {
      await navigator.clipboard.writeText(code);
      set("Copied");
    } catch {
      set("Select the text to copy");
    }
    setTimeout(() => set(""), 2000);
  }
  return (
    <div className="snippet" data-language={language}>
      <pre tabIndex={language ? 0 : undefined}>{code}</pre>
      <Button variant="ghost" size="icon" aria-label="Copy code" onClick={copy}>
        {status === "Copied" ? <Check /> : <Copy />}
      </Button>
      <span role="status">{status}</span>
    </div>
  );
}
export function Demo() {
  const [count, set] = useState(7);
  const [show, mark] = useState(true);
  return (
    <div className="demo">
      <div>
        <div className="toolbar">
          <FileCode size={18} />
          counter.dart
        </div>
        <Snippet
          code={
            "Button(\n  filled: true,\n  onPressed: () => setState(() => count++),\n  child: const Text('+'),\n)"
          }
        />
      </div>
      <div>
        <div className="toolbar">
          Preview
          <label>
            <input
              type="checkbox"
              checked={show}
              onChange={(e) => mark(e.target.checked)}
            />{" "}
            Show refresh
          </label>
          <Button
            variant="ghost"
            size="icon"
            aria-label="Reset counter"
            onClick={() => set(0)}
          >
            <RotateCcw />
          </Button>
        </div>
        <div className="counter">
          <output aria-live="polite" className={show ? "marked" : ""}>
            {count}
          </output>
          <div className="flex gap-4">
            <Button
              variant="outline"
              size="icon-lg"
              aria-label="Decrease"
              onClick={() => set((c) => c - 1)}
            >
              <Minus />
            </Button>
            <Button
              size="icon-lg"
              aria-label="Increase"
              onClick={() => set((c) => c + 1)}
            >
              <Plus />
            </Button>
          </div>
        </div>
      </div>
    </div>
  );
}
