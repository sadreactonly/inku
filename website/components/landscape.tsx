"use client";
import Image from "next/image";
import Link from "next/link";
import { useRef, useState } from "react";
import { X, ArrowRight } from "lucide-react";

const tips = [
  {
    title: "Watch a single tap",
    body: "Try the counter with Show refresh on. Only the number needs fresh ink when you tap +.",
    link: "Try the counter",
    href: "/examples#part-0",
    art: "refresh",
  },
  {
    title: "Give text some room",
    body: "Use a Column with spacing between your title and author. You get a clear reading order without another shade of gray.",
    link: "Explore Column",
    href: "/widgets#part-2",
    art: "widgets",
  },
  {
    title: "Check the real pixels",
    body: "In the macOS simulator, turn on Show refresh to inspect the exact rectangle your app asks the display to update.",
    link: "Open the simulator guide",
    href: "/simulator",
    art: "tools",
  },
];
export function InkuTips({ lake = false }: { lake?: boolean }) {
  const ref = useRef<HTMLDialogElement>(null);
  const [index, set] = useState(0);
  const tip = tips[index];
  return (
    <>
      <button
        className={lake ? "hotspot" : "ask"}
        aria-label="Ask Inku for an E Ink tip"
        aria-haspopup="dialog"
        onClick={() => ref.current?.showModal()}
      >
        {lake ? (
          <span>Tap me!</span>
        ) : (
          <>
            <Image src="/icon.svg" width={20} height={26} alt="" />
            Ask Inku
          </>
        )}
      </button>
      <dialog
        ref={ref}
        className="tips"
        aria-label="Inku’s E Ink tips"
        onClick={(e) => {
          if (e.target === ref.current) ref.current.close();
        }}
      >
        <div>
          <div className="tip-head">
            <span>
              Inku’s notes · {index + 1} / {tips.length}
            </span>
            <button
              aria-label="Close tips"
              onClick={() => ref.current?.close()}
            >
              <X />
            </button>
          </div>
          <div aria-live="polite">
            <Image
              width={180}
              height={120}
              src={"/" + tip.art + ".png"}
              alt=""
            />
            <h2>{tip.title}</h2>
            <p>{tip.body}</p>
            <Link href={tip.href} onClick={() => ref.current?.close()}>
              {tip.link} <ArrowRight size={16} />
            </Link>
          </div>
          <button
            className="next-tip"
            onClick={() => set((index + 1) % tips.length)}
          >
            Next tip →
          </button>
        </div>
      </dialog>
    </>
  );
}
export function Landscape() {
  return (
    <figure className="landscape">
      <div className="scene">
        <Image
          src="/lake.png"
          width={2172}
          height={724}
          preload
          alt="Inku perched on a lakeside rock beneath the mountains"
          sizes="(max-width: 640px) 181vw, 100vw"
        />
        <InkuTips lake />
      </div>
    </figure>
  );
}
