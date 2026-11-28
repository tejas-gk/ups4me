import type { Metadata } from "next";
import { Inter, Geist_Mono } from "next/font/google";
import { cookies } from "next/headers";

import { AppProviders } from "@/providers/AppProviders";
import { COOKIE_ACCENT } from "@/lib/auth/cookies";
import { DEFAULT_ACCENT, accentStyle } from "@/lib/theme/accent";
import "./globals.css";

const inter = Inter({ variable: "--font-sans", subsets: ["latin"] });
const geistMono = Geist_Mono({ variable: "--font-geist-mono", subsets: ["latin"] });

export const metadata: Metadata = {
  title: "UPS4ME",
  description: "UPS4ME — CRM for UPS sales, franchising & support",
};

export default async function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  const accent = (await cookies()).get(COOKIE_ACCENT)?.value ?? DEFAULT_ACCENT;

  return (
    <html
      lang="en"
      suppressHydrationWarning
      className={`${inter.variable} ${geistMono.variable} h-full antialiased`}
    >
      <body className="min-h-full">
        {/* SSR accent injection — correct accent on first paint (no flash). */}
        <style dangerouslySetInnerHTML={{ __html: `:root{${accentStyle(accent)}}` }} />
        <AppProviders>{children}</AppProviders>
      </body>
    </html>
  );
}
