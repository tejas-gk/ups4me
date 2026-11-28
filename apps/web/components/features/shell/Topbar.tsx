"use client";

import { Menu } from "lucide-react";

import { NotificationBell } from "@/components/features/shell/NotificationBell";
import { ProfileMenu } from "@/components/features/shell/ProfileMenu";
import { ThemeToggle } from "@/components/features/shell/ThemeToggle";
import { Button } from "@/components/ui/button";
import { useNewNotificationToasts } from "@/hooks/useNewNotificationToasts";
import type { User } from "@/lib/types";

export function Topbar({
  user,
  title,
  onMenu,
}: {
  user: User;
  title: string;
  onMenu?: () => void;
}) {
  // Topbar is mounted once per authenticated shell: pop toasts for new notifications.
  useNewNotificationToasts();
  return (
    <header className="sticky top-0 z-20 flex h-16 items-center gap-3 border-b border-border bg-background/80 px-4 backdrop-blur-md md:px-6">
      <Button
        variant="outline"
        size="icon"
        className="rounded-xl md:hidden"
        onClick={onMenu}
        aria-label="Open menu"
      >
        <Menu className="size-[18px]" />
      </Button>
      <h1 className="text-[15px] font-semibold tracking-tight">{title}</h1>
      <div className="ml-auto flex items-center gap-2">
        <ThemeToggle />
        <NotificationBell />
        <ProfileMenu user={user} />
      </div>
    </header>
  );
}
