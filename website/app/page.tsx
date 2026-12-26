import Image from "next/image";
import Link from "next/link";
import { Landscape } from "@/components/landscape";
import { ArrowRight } from "lucide-react";
import { Button } from "@/components/ui/button";
import Showcase from "@/components/showcase";
const features = [
  {
    art: "widgets",
    action: "Browse widgets",
    title: "Start with familiar widgets.",
    text: "Arrange text and buttons with Row and Column. See each widget next to the Dart that builds it.",
    href: "/widgets",
  },
  {
    art: "refresh",
    action: "See how refresh works",
    title: "Refresh only what changes.",
    text: "Tap a button and follow the pixels that change. Learn how Inku limits each redraw on E Ink.",
    href: "/rendering",
  },
  {
    art: "tools",
    action: "Explore developer tools",
    title: "Preview on your Mac.",
    text: "Run the same widget tree in the macOS simulator. Inspect grayscale output and check repaint bounds before testing on ARM.",
    href: "/tools",
  },
];
export default function Home() {
  return (
    <main>
      <section className="hero">
        <div>
          <h1>
            Build apps <span>for E Ink.</span>
          </h1>
          <p>
            Inku brings familiar Flutter-style widgets to electronic paper with
            Dart.
          </p>
          <div className="actions">
            <Button
              asChild
              className="rounded-full h-13 has-[>svg]:px-8 text-base"
            >
              <Link href="/installation">
                Get started <ArrowRight />
              </Link>
            </Button>
            <a href="#try">
              Try it out <ArrowRight size={17} />
            </a>
          </div>
        </div>
        <Landscape />
      </section>

      <section className="play" id="try">
        <div className="intro">
          <h2>Try it in your browser.</h2>
          <p>
            Adjust the reader and watch the Dart snippet change. Or try the
            counter to see how partial refresh works.
          </p>
        </div>
        <Showcase />
        <Link href="/examples">
          Explore examples <ArrowRight size={17} />
        </Link>
      </section>
      <section className="features">
        {features.map(({ art, title, text, href, action }) => (
          <Link key={href} href={href}>
            <Image
              src={"/" + art + ".png"}
              width={600}
              height={400}
              sizes="(max-width:740px) 80vw, (max-width:1200px) 48vw, 550px"
              alt=""
            />
            <div>
              <h2>{title}</h2>
              <p>{text}</p>
              <span>
                {action} <ArrowRight size={18} />
              </span>
            </div>
          </Link>
        ))}
      </section>

      <section className="ecosystem">
        <h2>Beyond the screen.</h2>
        <p>
          Read EPUBs and PDFs, save reading positions and work with device
          controls.
        </p>
        <Link href="/packages">
          Explore packages <ArrowRight size={18} />
        </Link>
      </section>
      <section className="start">
        <h2>Build your first screen.</h2>
        <Link href="/first-app">
          Follow the tutorial <ArrowRight size={18} />
        </Link>
      </section>
    </main>
  );
}
