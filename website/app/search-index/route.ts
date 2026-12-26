import { entries } from "@/lib/guides";
export const dynamic = "force-static";
export function GET() {
  return Response.json(entries);
}
