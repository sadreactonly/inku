import { pages } from "@/lib/guides";
import { GeistPixelSquare } from "geist/font/pixel/square";
import { Paper } from "@/components/paper";
import { GeistSans } from "geist/font/sans";
import { GeistMono } from "geist/font/mono";
import "@fontsource-variable/newsreader";
import "@fontsource-variable/newsreader/wght-italic.css";
import "./globals.css";
import Header from "@/components/header";
export const metadata = {
  title: {
    default: "Inku — Build for electronic paper",
    template: "%s · Inku",
  },
  description:
    "Build E Ink interfaces in Dart with familiar Flutter-style widgets.",
};
export default function Layout({ children }: { children: React.ReactNode }) {
  return (
    <html
      lang="en"
      className={
        GeistSans.variable +
        " " +
        GeistMono.variable +
        " " +
        GeistPixelSquare.variable
      }
    >
      <body>
        <Paper>
          <div className="wrap">
            <Header
              groups={Object.fromEntries(
                pages.map((p) => ["/" + p.slug, p.group]),
              )}
            />
            {children}
            <footer>
              Inku <span>Dart for E Ink</span>
            </footer>
          </div>
        </Paper>
      </body>
    </html>
  );
}
