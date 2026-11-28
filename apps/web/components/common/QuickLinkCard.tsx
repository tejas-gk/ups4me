import Link from "next/link";
import { ChevronRight, type LucideIcon } from "lucide-react";

import { Card } from "@/components/ui/card";
import { cn } from "@/lib/utils";

export function QuickLinkCard({
  href, icon: Icon, title, subtitle, badge,
}: {
  href: string;
  icon: LucideIcon;
  title: string;
  subtitle?: string;
  badge?: number;
}) {
  return (
    <Link href={href} className="group block">
      <Card className="shadow-card flex-row items-center gap-4 p-4 transition-colors group-hover:border-primary/40">
        <div className="grid size-10 shrink-0 place-items-center rounded-xl bg-primary/10 text-primary">
          <Icon className="size-5" />
        </div>
        <div className="min-w-0 flex-1">
          <p className="truncate text-sm font-semibold">{title}</p>
          {subtitle && <p className="truncate text-xs text-muted-foreground">{subtitle}</p>}
        </div>
        {badge ? (
          <span className="grid min-w-6 place-items-center rounded-full bg-primary px-1.5 text-xs font-semibold text-primary-foreground">
            {badge > 99 ? "99+" : badge}
          </span>
        ) : null}
        <ChevronRight className={cn("size-4 shrink-0 text-muted-foreground transition-transform group-hover:translate-x-0.5")} />
      </Card>
    </Link>
  );
}
