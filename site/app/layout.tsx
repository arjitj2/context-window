import type { Metadata, Viewport } from "next";
import type { ReactNode } from "react";
import { Hanken_Grotesk, Martian_Mono, Newsreader } from "next/font/google";
import "./globals.css";

const display = Newsreader({
  subsets: ["latin"],
  style: ["normal", "italic"],
  variable: "--font-display",
  display: "swap",
});

const body = Hanken_Grotesk({
  subsets: ["latin"],
  variable: "--font-body",
  display: "swap",
});

const mono = Martian_Mono({
  subsets: ["latin"],
  variable: "--font-mono",
  display: "swap",
});

const title = "Context Window: stay in context while your agent works";
const description =
  "A free macOS menu bar app. While Claude or Codex works, a tiny keyboard game slides into the corner of your screen, so you don't drift off to scroll. One key takes you back when your agent is ready.";

const ogImage = {
  url: "/og-image.png",
  width: 1200,
  height: 630,
  alt: "Context Window: stay in context while your agent works. A free menu bar app for Mac.",
};

export const metadata: Metadata = {
  metadataBase: new URL("https://contextwindow.arjit.me"),
  title,
  description,
  applicationName: "Context Window",
  alternates: { canonical: "/" },
  openGraph: {
    title,
    description,
    url: "https://contextwindow.arjit.me",
    siteName: "Context Window",
    images: [ogImage],
    type: "website",
  },
  twitter: {
    card: "summary_large_image",
    title,
    description,
    images: [ogImage],
  },
  icons: {
    icon: [
      { url: "/favicon.ico", sizes: "any" },
      { url: "/favicon.svg", type: "image/svg+xml" },
    ],
    apple: "/logo-512.png",
  },
};

export const viewport: Viewport = {
  themeColor: "#F4F1EA",
};

export default function RootLayout({ children }: Readonly<{ children: ReactNode }>) {
  return (
    <html lang="en" className={`${display.variable} ${body.variable} ${mono.variable}`}>
      <body>{children}</body>
    </html>
  );
}
