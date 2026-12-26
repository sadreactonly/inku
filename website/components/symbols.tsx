"use client";
import { useState } from "react";
export function Symbols({ names }: { names: string[] }) {
  const [query, set] = useState("");
  const matches = names.filter((n) =>
    n.toLowerCase().includes(query.trim().toLowerCase()),
  );
  return (
    <div className="symbols">
      {names.length > 12 && (
        <label>
          Filter {names.length} names
          <input
            type="search"
            value={query}
            onChange={(e) => set(e.target.value)}
            placeholder="Find a type or export"
          />
        </label>
      )}
      <ul>
        {matches.map((n) => (
          <li key={n}>{n}</li>
        ))}
      </ul>
      {!matches.length && <p role="status">No names match this filter.</p>}
    </div>
  );
}
