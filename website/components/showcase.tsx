"use client";
import { useState } from "react";
import { AlignLeft, AlignCenter, AlignRight } from "lucide-react";
import { Demo, Snippet } from "./demo";

const alignmentIcons = {
  left: AlignLeft,
  center: AlignCenter,
  right: AlignRight,
} as const;
type Alignment = keyof typeof alignmentIcons;

export default function Showcase() {
  const [reader, setReader] = useState(true);
  const [size, setSize] = useState(48);
  const [align, setAlign] = useState<Alignment>("left");
  const position = {
    left: "centerLeft",
    center: "center",
    right: "centerRight",
  }[align];
  return (
    <>
      <div className="picker" role="group" aria-label="Choose example">
        <button aria-pressed={reader} onClick={() => setReader(true)}>
          Reader
        </button>
        <button aria-pressed={!reader} onClick={() => setReader(false)}>
          Counter
        </button>
      </div>
      {reader ? (
        <div className="reader">
          <div className="sample">
            <div
              className="reading"
              style={{ textAlign: align, fontSize: size / 2 }}
            >
              Once upon a time
            </div>
            <div className="settings">
              <label>
                Text size <strong>{size}</strong>
                <input
                  aria-label="Text size"
                  type="range"
                  min={32}
                  max={72}
                  step={4}
                  value={size}
                  onChange={(e) => setSize(e.target.valueAsNumber)}
                />
              </label>
              <div role="group" aria-label="Text alignment">
                {(Object.keys(alignmentIcons) as Alignment[]).map((a) => {
                  const Icon = alignmentIcons[a];
                  return (
                    <button
                      key={a}
                      aria-pressed={align === a}
                      aria-label={"Align " + a}
                      onClick={() => setAlign(a)}
                    >
                      <Icon size={19} />
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
          <div className="source">
            <span>selection.dart</span>
            <Snippet
              code={`Align(
  alignment: Alignment.${position},
  child: Text(
    'Once upon a time',
    fontSize: ${size},
  ),
)`}
            />
          </div>
        </div>
      ) : (
        <Demo />
      )}
    </>
  );
}
