"use client";

import { Avatar, AvatarFallback, AvatarImage } from "@/components/ui/avatar";
import {
  AdminDashboard, EmptyCard, ExecutiveDashboard, FinanceDashboard, SalesDashboard,
  ServiceManagerDashboard, SupportDashboard, WarehouseDashboard,
} from "@/components/features/overview/dashboards";
import { useMe } from "@/hooks/useMe";
import { useUnreadCount } from "@/hooks/useNotifications";
import { initials } from "@/lib/ui";
import type { Role } from "@/lib/types";

function DashboardForRole({ role }: { role: Role }) {
  switch (role) {
    case "admin":
      return <AdminDashboard />;
    case "ho_executive":
    case "franchise_manager":
      return <ExecutiveDashboard />;
    case "finance":
      return <FinanceDashboard />;
    case "sales_executive":
      return <SalesDashboard />;
    case "warehouse_manager":
      return <WarehouseDashboard />;
    case "service_manager":
      return <ServiceManagerDashboard />;
    case "customer_support":
      return <SupportDashboard />;
    default:
      return <EmptyCard text="Your dashboard is available in the mobile app." />;
  }
}

export function Overview() {
  const { data: me } = useMe();
  const { data: unread } = useUnreadCount();

  return (
    <div className="space-y-6">
      <div className="flex items-center gap-4">
        <Avatar className="size-14">
          {me?.avatar_url && <AvatarImage src={me.avatar_url} />}
          <AvatarFallback className="bg-primary/10 text-lg font-semibold text-primary">
            {me ? initials(me.full_name) : "…"}
          </AvatarFallback>
        </Avatar>
        <div>
          <h2 className="text-2xl font-bold tracking-tight">
            Welcome back, {me?.full_name.split(" ")[0]}
          </h2>
          <p className="text-sm text-muted-foreground">
            {unread?.count
              ? `You have ${unread.count} unread notification${unread.count > 1 ? "s" : ""}.`
              : "You're all caught up."}
          </p>
        </div>
      </div>

      {me && <DashboardForRole role={me.role} />}
    </div>
  );
}
