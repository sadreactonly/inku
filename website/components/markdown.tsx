import Markdown from "react-markdown";
import gfm from "remark-gfm";
import Link from "next/link";
import { resolveLink } from "@/lib/guides";
import { Snippet } from "./demo";

export function GuideText({ source, text }: { source: string; text: string }) {
  return (
    <div className="prose">
      <Markdown
        remarkPlugins={[gfm]}
        skipHtml
        components={{
          pre({ node }) {
            const code = node?.children[0];
            const literal = code?.type === "element" ? code.children[0] : null;
            if (literal?.type !== "text")
              throw Error("Expected a fenced code sample in " + source);
            const language =
              code?.type === "element"
                ? String(code.properties.className ?? "").replace(
                    /^language-/,
                    "",
                  )
                : "";
            return (
              <Snippet
                language={language || "Code"}
                code={literal.value.trimEnd()}
              />
            );
          },
          table({ children }) {
            return (
              <div
                className="table-scroll"
                tabIndex={0}
                role="region"
                aria-label="Scrollable reference table"
              >
                <table>{children}</table>
              </div>
            );
          },
          a({ href, children }) {
            const { url, file } = resolveLink(source, href ?? "");
            if (!url)
              return (
                <>
                  {children} <code className="file">{file}</code>
                </>
              );
            return url.startsWith("/") ? (
              <Link href={url}>{children}</Link>
            ) : (
              <a href={url}>{children}</a>
            );
          },
        }}
      >
        {text}
      </Markdown>
    </div>
  );
}
