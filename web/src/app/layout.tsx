import type { Metadata } from "next";
import { GeistSans } from "geist/font/sans";
import { GeistMono } from "geist/font/mono";
import { Analytics } from "@vercel/analytics/next";
import "./globals.css";

export const metadata: Metadata = {
  metadataBase: new URL("https://deploymentbar.vercel.app"),
  title: "Deploymentbar — All your deployments. One glance away.",
  description:
    "Deploymentbar lives in your macOS menu bar. See every Vercel deployment the moment it starts. Monitor progress. Catch failures instantly.",
  // Card images come from the `opengraph-image` / `twitter-image` file
  // conventions — do not add `images` here or the tags get duplicated.
  openGraph: {
    title: "Deploymentbar — All your deployments. One glance away.",
    description:
      "A native macOS menu bar app for monitoring Vercel deployments in real-time.",
    type: "website",
    siteName: "Deploymentbar",
    url: "/",
  },
  twitter: {
    card: "summary_large_image",
    title: "Deploymentbar — All your deployments. One glance away.",
    description:
      "A native macOS menu bar app for monitoring Vercel deployments in real-time.",
  },
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" className="dark">
      <body
        className={`${GeistSans.variable} ${GeistMono.variable} antialiased`}
      >
        {children}
        <Analytics />
      </body>
    </html>
  );
}
