import type { Metadata, Viewport } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import { SiteTabs } from "@/components/site-tabs";
import { JazzMiniBar } from "@/components/jazz-mini-bar";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: "Gather",
  description:
    "AI가 그려주는 감성 모임 초대장, 우리끼리만 열리는 암호화 공간.",
  verification: {
    google: "4955857802749535624",
  },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover",
  themeColor: "#FEE500",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html
      lang="ko"
      className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}
    >
      <body className="min-h-dvh flex flex-col">
        <SiteTabs />
        {children}
        <JazzMiniBar />
        <SiteTabs mobile />
      </body>
    </html>
  );
}
