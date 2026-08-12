import { renderOgImage } from "@/lib/og";

export { size, contentType, alt } from "@/lib/og";

export default function OpengraphImage() {
  return renderOgImage();
}
