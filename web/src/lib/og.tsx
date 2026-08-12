import fs from "node:fs";
import path from "node:path";
import { ImageResponse } from "next/og";

/**
 * Shared social-card renderer for `opengraph-image` and `twitter-image`.
 *
 * Both route files re-export from here so the card is defined once. Fonts and
 * the app icon are read off disk at build time (these routes prerender), which
 * keeps the card self-contained — no network fetch, nothing to 404.
 */

export const size = { width: 1200, height: 630 };
export const contentType = "image/png";
export const alt = "Deploymentbar — All your deployments. One glance away.";

const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p));

const FONT_DIR = "node_modules/geist/dist/fonts";
const geistMedium = read(`${FONT_DIR}/geist-sans/Geist-Medium.ttf`);
const geistRegular = read(`${FONT_DIR}/geist-sans/Geist-Regular.ttf`);
const geistMono = read(`${FONT_DIR}/geist-mono/GeistMono-Regular.ttf`);
const appIcon = `data:image/png;base64,${read("public/app-icon.png").toString("base64")}`;

// Mirrors globals.css — Satori has no CSS-variable support, so these are literal.
const BACKGROUND = "#08090a";
const TEXT_PRIMARY = "#ededed";
const TEXT_SECONDARY = "#8b9099";
const TEXT_DIM = "#585c63";
const HAIRLINE = "#232427";
const STATUS_READY = "#00c853";

export function renderOgImage() {
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          background: BACKGROUND,
          padding: "72px",
          fontFamily: "Geist",
        }}
      >
        {/* brand — the mark is pure black on transparent, so it sits on a light
            chip here exactly as it does in the product mockup. */}
        <div style={{ display: "flex", alignItems: "center", gap: "16px" }}>
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              width: "52px",
              height: "52px",
              borderRadius: "12px",
              background: TEXT_PRIMARY,
            }}
          >
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={appIcon} width={30} height={30} alt="" />
          </div>
          <span style={{ fontSize: "30px", fontWeight: 500, color: TEXT_PRIMARY, letterSpacing: "-0.02em" }}>
            Deploymentbar
          </span>
        </div>

        {/* headline — tonal drop between lines, same as the hero h1 */}
        <div style={{ display: "flex", flexDirection: "column", letterSpacing: "-0.03em" }}>
          <span style={{ fontSize: "82px", fontWeight: 500, color: TEXT_PRIMARY, lineHeight: 1.05 }}>
            All your deployments,
          </span>
          <span style={{ fontSize: "82px", fontWeight: 500, color: TEXT_SECONDARY, lineHeight: 1.05 }}>
            one glance away.
          </span>
        </div>

        {/* footer rail — hairline over status line, the page's one saturated point */}
        <div style={{ display: "flex", flexDirection: "column" }}>
          <div style={{ display: "flex", width: "100%", height: "1px", background: HAIRLINE, marginBottom: "28px" }} />
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", width: "100%" }}>
            <span style={{ fontSize: "24px", color: TEXT_SECONDARY }}>
              A native macOS menu bar app for Vercel deployments
            </span>
            <div style={{ display: "flex", alignItems: "center", gap: "12px" }}>
              <div style={{ display: "flex", width: "12px", height: "12px", borderRadius: "50%", background: STATUS_READY }} />
              <span style={{ fontFamily: "Geist Mono", fontSize: "22px", color: TEXT_DIM }}>
                Live · CI passed
              </span>
            </div>
          </div>
        </div>
      </div>
    ),
    {
      ...size,
      fonts: [
        { name: "Geist", data: geistMedium, weight: 500, style: "normal" },
        { name: "Geist", data: geistRegular, weight: 400, style: "normal" },
        { name: "Geist Mono", data: geistMono, weight: 400, style: "normal" },
      ],
    },
  );
}
