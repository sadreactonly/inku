"use client";
import Link from "next/link";
import { useState, useRef, useEffect } from "react";
import { ChevronDown, BookOpen } from "lucide-react";

export function Chapters({
  items,
  current,
}: {
  items: { slug: string; name: string; group: string }[];
  current: string;
}) {
  const [open, setOpen] = useState(false);
  const panel = useRef<HTMLElement>(null);
  useEffect(() => {
    const el = panel.current;
    const link = el?.querySelector<HTMLElement>('[aria-current="page"]');
    if (el && link && el.scrollHeight > el.clientHeight)
      el.scrollTop = link.offsetTop - el.clientHeight / 3;
  }, [current]);
  const groups = Array.from(new Set(items.map((i) => i.group)));
  return (
    <aside ref={panel} className="chapters" aria-label="Documentation">
      <button
        aria-expanded={open}
        aria-controls="chapter-list"
        onClick={() => setOpen(!open)}
      >
        <BookOpen size={18} /> Browse documentation <ChevronDown size={17} />
      </button>
      <div id="chapter-list" className={open ? "opened" : ""}>
        {groups.map((group) => {
          const members = items.filter((item) => item.group === group);
          return (
            <details
              key={group}
              open={
                members.some((i) => i.slug === current) ||
                group === "Get started" ||
                group === "Framework" ||
                group === "Reference"
              }
            >
              <summary>{group}</summary>
              {members.map((item) => (
                <Link
                  prefetch={false}
                  key={item.slug}
                  href={"/" + item.slug}
                  onClick={() => setOpen(false)}
                  aria-current={current === item.slug ? "page" : undefined}
                >
                  {item.name === group ? "Overview" : item.name}
                </Link>
              ))}
            </details>
          );
        })}
      </div>
    </aside>
  );
}
