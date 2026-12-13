import type { Metadata } from "next";
import { GeistSans } from "geist/font/sans";
import { GeistMono } from "geist/font/mono";
import { ThemeProvider } from "next-themes";
import "./globals.css";
import { Toaster } from "@/components/ui/toaster";
import { ReflectiveOverlayRuntime } from "@/components/ui/ReflectiveOverlayRuntime";

export const metadata: Metadata = {
  title: "GS AI — Grapsee Agency",
  description: "GS AI platform command centre — native Android & iOS clients, one streaming API contract, built by Grapsee Agency.",
  keywords: ["GS AI", "Grapsee Agency", "AI assistant", "Android", "iOS", "chat"],
  authors: [{ name: "Grapsee Agency" }],
  icons: {
    icon: "/logo.svg",
  },
  openGraph: {
    title: "GS AI",
    description: "AI-powered development with modern React stack",
    url: "/",
    siteName: "Grapsee Agency",
    type: "website",
  },
  twitter: {
    card: "summary_large_image",
    title: "GS AI",
    description: "AI-powered development with modern React stack",
  },
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" suppressHydrationWarning>
      <body
        className={`${GeistSans.variable} ${GeistMono.variable} antialiased bg-background text-foreground`}
      >
        <ThemeProvider attribute="class" defaultTheme="system" enableSystem>
          {children}
          <Toaster />
          <ReflectiveOverlayRuntime />
        </ThemeProvider>
      </body>
    </html>
  );
}
