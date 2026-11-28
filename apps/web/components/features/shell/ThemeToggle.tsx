"use client";

import { useQueryClient } from "@tanstack/react-query";
import { Moon, Sun } from "lucide-react";
import { useTheme } from "next-themes";
import { useEffect, useState } from "react";

import { Button } from "@/components/ui/button";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import type { User } from "@/lib/types";

export function ThemeToggle() {
  const { resolvedTheme, setTheme } = useTheme();
  const qc = useQueryClient();
  const [mounted, setMounted] = useState(false);
  useEffect(() => setMounted(true), []);

  const isDark = resolvedTheme === "dark";

  function toggle() {
    const next = isDark ? "light" : "dark";
    setTheme(next);
    // Persist so it survives reloads and syncs across devices.
    qc.setQueryData<User>(qk.me, (prev) => (prev ? { ...prev, theme: next } : prev));
    api.me.update({ theme: next }).catch(() => null);
  }

  return (
    <Button
      variant="outline"
      size="icon"
      className="rounded-xl"
      aria-label="Toggle theme"
      onClick={toggle}
    >
      {mounted && isDark ? <Sun className="size-[18px]" /> : <Moon className="size-[18px]" />}
    </Button>
  );
}
