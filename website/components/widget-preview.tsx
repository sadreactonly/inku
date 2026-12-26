"use client";
import { useState } from "react";
import { Button } from "./ui/button";

export function WidgetPreview({ name }: { name: string }) {
  const [count, setCount] = useState(0);
  const previews: Record<string, React.ReactNode> = {
    Scaffold: (
      <div className="mini-screen">
        <strong>Library</strong>Books
      </div>
    ),
    Center: "Hello",
    Column: (
      <div className="flex flex-col gap-3">
        <span>Title</span>
        <span>Author</span>
      </div>
    ),
    Row: (
      <div className="flex gap-4">
        <span>A</span>
        <span>B</span>
      </div>
    ),
    Text: <span className="text-3xl">Chapter one</span>,
    Button: (
      <div className="flex items-center gap-5">
        <span aria-live="polite">{count}</span>
        <Button
          variant="outline"
          size="icon-lg"
          aria-label="Increment example"
          onClick={() => setCount(count + 1)}
        >
          +
        </Button>
      </div>
    ),
  };
  if (!previews[name]) return null;
  return (
    <div className="specimen">
      <span>Browser preview</span>
      {previews[name]}
    </div>
  );
}
