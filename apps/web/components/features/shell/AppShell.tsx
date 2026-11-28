"use client";

import { motion } from "motion/react";
import { usePathname, useRouter } from "next/navigation";
import { useTheme } from "next-themes";
import { useEffect, useRef, useState } from "react";

import { SidebarContent } from "@/components/features/shell/Sidebar";
import { Topbar } from "@/components/features/shell/Topbar";
import { useMe } from "@/hooks/useMe";
import { ApiError } from "@/lib/api/client";
import { fadeIn } from "@/lib/motion";
import { applyAccent } from "@/lib/theme/accent";
import { cn } from "@/lib/utils";

const TITLES: Record<string, string> = {
  "/": "Dashboard",
  "/finance": "Analytics",
  "/sale-registry": "Sale Registry",
  "/leads": "Leads",
  "/quotations": "Quotations",
  "/customers": "Customers",
  "/orders": "Orders",
  "/invoices": "Invoices",
  "/service": "Service Requests",
  "/installations": "Installations",
  "/warranty": "Warranties",
  "/amc": "AMC",
  "/procurement": "Procurement",
  "/inventory": "Inventory",
  "/dispatch": "Dispatch",
  "/vendors": "Vendors",
  "/profile": "Profile & Settings",
  "/admin/users": "User Management",
  "/admin/franchises": "Franchises",
  "/admin/product-types": "Product Types",
  "/admin/products": "Products",
  "/admin/amc-plans": "AMC Plans",
  "/admin/notifications": "Notification Service",
  "/admin/settings": "Settings",
};

function titleFor(pathname: string): string {
  if (TITLES[pathname]) return TITLES[pathname];
  const match = Object.keys(TITLES)
    .filter((k) => k !== "/")
    .find((k) => pathname.startsWith(k));
  return match ? TITLES[match] : "UPS4ME";
}

export function AppShell({ children }: { children: React.ReactNode }) {
  const { data: user, isLoading, error } = useMe();
  const router = useRouter();
  const pathname = usePathname();
  const { setTheme } = useTheme();
  const [mobileOpen, setMobileOpen] = useState(false);
  const themeApplied = useRef(false);

  // Session dead -> back to login.
  useEffect(() => {
    if (error instanceof ApiError && error.status === 401) {
      router.replace("/login");
    }
  }, [error, router]);

  // Sync per-user accent + theme once the profile loads. Theme is applied only
  // once so that later toggles (and background refetches) don't revert it.
  useEffect(() => {
    if (!user) return;
    applyAccent(user.accent_color);
    if (!themeApplied.current && user.theme) {
      setTheme(user.theme);
      themeApplied.current = true;
    }
  }, [user, setTheme]);

  if (isLoading || !user) {
    return (
      <div className="grid min-h-svh place-items-center bg-background">
        <div className="size-8 animate-spin rounded-full border-2 border-primary border-t-transparent" />
      </div>
    );
  }

  return (
    <div className="flex min-h-svh bg-background">
      {/* Desktop sidebar */}
      <aside className="sticky top-0 hidden h-svh w-64 shrink-0 flex-col border-r border-sidebar-border md:flex">
        <SidebarContent role={user.role} />
      </aside>

      {/* Mobile drawer */}
      {mobileOpen && (
        <div className="fixed inset-0 z-40 md:hidden" onClick={() => setMobileOpen(false)}>
          <div className="absolute inset-0 bg-black/40" />
          <motion.aside
            initial={{ x: -280 }}
            animate={{ x: 0 }}
            className="absolute left-0 top-0 flex h-full w-64 flex-col border-r border-sidebar-border bg-sidebar"
            onClick={(e) => e.stopPropagation()}
          >
            <SidebarContent role={user.role} onNavigate={() => setMobileOpen(false)} />
          </motion.aside>
        </div>
      )}

      <div className="flex min-w-0 flex-1 flex-col">
        <Topbar user={user} title={titleFor(pathname)} onMenu={() => setMobileOpen(true)} />
        <motion.main
          key={pathname}
          variants={fadeIn}
          initial="hidden"
          animate="show"
          className={cn("mx-auto w-full max-w-[1400px] flex-1 p-4 md:p-6")}
        >
          {children}
        </motion.main>
      </div>
    </div>
  );
}
