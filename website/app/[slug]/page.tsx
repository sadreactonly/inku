import { Symbols } from "@/components/symbols";
import { WidgetPreview } from "@/components/widget-preview";
import { InkuTips } from "@/components/landscape";
import { Chapters } from "@/components/chapters";
import { GuideText } from "@/components/markdown";
import { pages, bySlug, anchor } from "@/lib/guides";
import Link from "next/link";
import Image from "next/image";
import { notFound } from "next/navigation";
import { ArrowLeft, ArrowRight, ArrowUpRight } from "lucide-react";
import { Demo, Snippet } from "@/components/demo";
export const dynamicParams = false;
export function generateStaticParams() {
  return pages.map(({ slug }) => ({ slug }));
}
type Props = { params: Promise<{ slug: string }> };
export async function generateMetadata({ params }: Props) {
  const page = bySlug.get((await params).slug);
  return { title: page?.title, description: page?.intro };
}
export default async function Page({ params }: Props) {
  const { slug } = await params;
  const p = bySlug.get(slug);
  if (!p) notFound();
  const index = pages.indexOf(p);
  const next = pages[index + 1],
    previous = pages[index - 1];
  const directory = ["packages", "tools", "docs"].includes(slug);
  const cards = p.links && (
    <div className={directory ? "directory" : "related"}>
      {!directory && (
        <h2>{slug === "api" ? "Public names by package" : "Related guides"}</h2>
      )}
      {p.links.map((key) => {
        const target = bySlug.get(key);
        if (!target) throw Error("Missing page " + key);
        return (
          <Link
            key={key}
            href={"/" + key + (slug === "api" ? "#public-names" : "")}
          >
            <span>
              <strong>{target.name}</strong>
              {target.version && (
                <span className="version">v{target.version}</span>
              )}
              {directory && <small>{target.intro}</small>}
            </span>
            <ArrowUpRight size={18} />
          </Link>
        );
      })}
    </div>
  );
  return (
    <main className="docs">
      <Chapters
        key={slug}
        current={slug}
        items={pages.map(({ slug, name, group }) => ({ slug, name, group }))}
      />
      <article>
        <div className="crumb">
          <span>
            <Link href="/docs">Docs</Link> /{" "}
            {["Packages", "Tools"].includes(p.group) && !directory ? (
              <Link href={"/" + p.group.toLowerCase()}>{p.group}</Link>
            ) : (
              p.group
            )}
          </span>
          <InkuTips />
        </div>
        <h1>
          {p.title}
          {p.version && <span className="version">v{p.version}</span>}
        </h1>
        <p>{p.intro}</p>
        {slug === "docs" && (
          <Image
            src="/lake.png"
            loading="eager"
            alt="Inku at a mountain lake"
            width={2172}
            height={724}
            sizes="(max-width: 740px) 92vw, 60vw"
          />
        )}
        {(directory || slug === "api") && cards}
        {p.sections.length > 2 && (
          <details className="mobile-outline">
            <summary>On this page</summary>
            {p.sections.map((s, i) => (
              <a key={i} href={"#" + anchor(s, i)}>
                {s.title}
              </a>
            ))}
          </details>
        )}
        {p.sections.map((s, i) => (
          <section key={anchor(s, i)} id={anchor(s, i)}>
            <h2>
              <a href={"#" + anchor(s, i)}>{s.title}</a>
            </h2>
            {p.source || p.group === "Get started" ? (
              <GuideText
                source={p.source ?? "website/lib/content.ts"}
                text={s.text}
              />
            ) : (
              <p>{s.text}</p>
            )}
            {slug === "widgets" && <WidgetPreview name={s.title} />}
            {slug === "examples" && i === 0 && <Demo />}
            {s.names && <Symbols names={s.names} />}
            {s.code && (
              <Snippet
                language={
                  s.id === "dependency"
                    ? "pubspec.yaml"
                    : s.code.startsWith("import ") ||
                        slug === "api" ||
                        slug === "widgets"
                      ? "dart"
                      : "sh"
                }
                code={s.code}
              />
            )}
          </section>
        ))}
        {!directory && slug !== "api" && cards}
        <div className="turn">
          {previous && (
            <Link href={"/" + previous.slug}>
              <ArrowLeft size={16} />
              {previous.name}
            </Link>
          )}
          {next && (
            <Link href={"/" + next.slug}>
              {next.name}
              <ArrowRight size={16} />
            </Link>
          )}
        </div>
      </article>
      <aside className="page-outline">
        {p.sections.length > 0 && (
          <>
            <h3>On this page</h3>
            {p.sections.map((s, i) => (
              <a key={i} href={"#" + anchor(s, i)}>
                {s.title}
              </a>
            ))}
          </>
        )}
        {directory && slug !== "docs" && (
          <>
            <h3>Explore</h3>
            {p.links?.map((key) => (
              <Link key={key} href={"/" + key}>
                {bySlug.get(key)?.name}
              </Link>
            ))}
          </>
        )}
      </aside>
    </main>
  );
}
