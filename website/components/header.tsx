"use client";
import { PaperSwitch } from "./paper";
import Link from "next/link";
import Image from "next/image";
import { usePathname } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { Search, X, Menu } from "lucide-react";
import { nav } from "@/lib/content";
import { Button } from "./ui/button";
import type { entries as index } from "@/lib/guides";
export default function Header({ groups }: { groups: Record<string, string> }) {
  const [entries, setEntries] = useState<typeof index>();
  const [failed, setFailed] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null);
  const [open, toggle] = useState(false);
  const [query, setQuery] = useState("");
  const path = usePathname();
  const active = groups[path];
  const root =
    active === "Reference"
      ? path.slice(1)
      : active === "Packages"
        ? "packages"
        : ["Tools", "Benchmarks"].includes(active ?? "")
          ? "tools"
          : "docs";
  const term = query.trim().toLowerCase();
  const results = !entries
    ? []
    : term
      ? entries
          .filter((e) =>
            term
              .split(/\s+/)
              .every((token) =>
                (e.label + " " + e.keywords).toLowerCase().includes(token),
              ),
          )
          .sort(
            (a, b) =>
              Number(b.label.toLowerCase().includes(term)) -
              Number(a.label.toLowerCase().includes(term)),
          )
      : entries.filter((e) => !e.href.includes("#"));

  async function loadIndex() {
    setFailed(false);
    try {
      const response = await fetch("/search-index");
      if (!response.ok) throw Error("Search unavailable");
      setEntries(await response.json());
    } catch {
      setFailed(true);
    }
  }
  function search() {
    toggle(false);
    setQuery("");
    if (!entries) void loadIndex();
    dialog.current?.showModal();
    dialog.current?.querySelector("input")?.focus();
  }
  useEffect(() => {
    function keys(e: KeyboardEvent) {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        search();
      }
      if (e.key === "Escape") toggle(false);
    }
    window.addEventListener("keydown", keys);
    return () => window.removeEventListener("keydown", keys);
  }, [entries]);
  return (
    <header>
      <Link href="/" className="brand" onClick={() => toggle(false)}>
        <Image src="/icon.svg" alt="" width={34} height={44} />
        Inku
      </Link>
      <nav className={open ? "expanded" : ""}>
        {Object.entries(nav).map(([slug, name]) => (
          <Link
            key={slug}
            href={"/" + slug}
            onClick={() => toggle(false)}
            className={active && root === slug ? "current" : ""}
          >
            {name}
          </Link>
        ))}
      </nav>
      <PaperSwitch />
      <button
        className="search"
        aria-label="Search documentation"
        onClick={search}
      >
        <Search size={19} />
        <span>Search</span>
        <kbd>⌘ K</kbd>
      </button>
      <button
        className="menu"
        aria-label="Menu"
        aria-expanded={open}
        onClick={() => toggle(!open)}
      >
        {open ? <X /> : <Menu />}
      </button>
      <dialog
        ref={dialog}
        aria-label="Search documentation"
        onClick={(e) => {
          if (e.target === dialog.current) dialog.current.close();
        }}
      >
        <div>
          <div className="query">
            <Search />
            <input
              type="search"
              placeholder="Search packages, tools and code"
              aria-label="Search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter")
                  dialog.current?.querySelector("a")?.click();
              }}
            />
            <Button
              variant="ghost"
              size="icon"
              aria-label="Close search"
              onClick={() => dialog.current?.close()}
            >
              <X />
            </Button>
          </div>
          <div className="results" key={term}>
            {results.map((e) => (
              <Link
                prefetch={false}
                key={e.href}
                href={e.href}
                onClick={() => dialog.current?.close()}
              >
                {e.label}
              </Link>
            ))}
            {failed ? (
              <button onClick={loadIndex}>
                Couldn’t load search. Try again
              </button>
            ) : !entries ? (
              <p role="status">Loading search…</p>
            ) : (
              !results.length && <p>No matches. Try “Button” or “simulator”.</p>
            )}
          </div>
        </div>
      </dialog>
    </header>
  );
}
