"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Check, PackageCheck, X } from "lucide-react";
import Link from "next/link";
import { toast } from "sonner";

import { EmptyState } from "@/components/common/EmptyState";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Skeleton } from "@/components/ui/skeleton";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { api } from "@/lib/api/endpoints";
import type { SparePartRequest } from "@/lib/domain";
import { fmtDate, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";

export function ServiceInbox() {
  return (
    <div>
      <PageHeader title="Service inbox" description="Approve spare parts, accept returns and clear charge overrides." />
      <Tabs defaultValue="parts">
        <TabsList className="mb-5">
          <TabsTrigger value="parts">Parts</TabsTrigger>
          <TabsTrigger value="returns">Returns</TabsTrigger>
          <TabsTrigger value="overrides">Overrides</TabsTrigger>
        </TabsList>
        <TabsContent value="parts"><PartsTab /></TabsContent>
        <TabsContent value="returns"><ReturnsTab /></TabsContent>
        <TabsContent value="overrides"><OverridesTab /></TabsContent>
      </Tabs>
    </div>
  );
}

function PartsTab() {
  const qc = useQueryClient();
  const pendingQ = useQuery({ queryKey: qk.sparePartRequests({ status: "pending" }), queryFn: () => api.spareParts.requests({ status: "pending" }) });
  const approvedQ = useQuery({ queryKey: qk.sparePartRequests({ status: "approved" }), queryFn: () => api.spareParts.requests({ status: "approved" }) });
  const invalidate = () => qc.invalidateQueries({ queryKey: ["spare-part-requests"] });
  const decide = useMutation({
    mutationFn: ({ reqId, approve }: { reqId: string; approve: boolean }) => api.spareParts.decide(reqId, { approve }),
    onSuccess: () => { invalidate(); toast.success("Decision saved"); },
    onError: (e) => toast.error((e as Error).message),
  });
  const fulfill = useMutation({
    mutationFn: (reqId: string) => api.spareParts.fulfill(reqId),
    onSuccess: () => { invalidate(); toast.success("Fulfilled from stock"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (pendingQ.isLoading || approvedQ.isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const rows = [...(pendingQ.data ?? []), ...(approvedQ.data ?? [])];
  if (rows.length === 0) return <EmptyState icon={PackageCheck} title="No spare-part requests" description="Approved and pending requests will appear here." />;

  const total = (r: SparePartRequest) => r.items.reduce((sum, it) => sum + it.unit_price * it.quantity, 0);

  return (
    <div className="grid gap-4 md:grid-cols-2">
      {rows.map((r) => (
        <Card key={r.id} className="gap-4 p-5">
          <div className="flex items-center justify-between">
            <Link href={`/service/${r.service_request_id}`} className="text-sm font-medium hover:text-primary">View request</Link>
            <StatusBadge status={r.status} />
          </div>
          <div className="space-y-1">
            {r.items.map((it) => (
              <div key={it.id} className="flex items-center justify-between text-sm text-muted-foreground">
                <span>{it.product_name} <span className="text-muted-foreground/70">×{it.quantity}</span></span>
                <span className="tabular-nums">{money(it.unit_price * it.quantity)}</span>
              </div>
            ))}
          </div>
          <div className="flex items-center justify-between border-t border-border pt-3">
            <span className="text-sm font-semibold">{money(total(r))}</span>
            {r.status === "pending" ? (
              <div className="flex gap-2">
                <Button size="sm" onClick={() => decide.mutate({ reqId: r.id, approve: true })} disabled={decide.isPending}><Check className="size-4" /> Approve</Button>
                <Button size="sm" variant="ghost" onClick={() => decide.mutate({ reqId: r.id, approve: false })} disabled={decide.isPending}><X className="size-4" /> Reject</Button>
              </div>
            ) : (
              <Button size="sm" onClick={() => fulfill.mutate(r.id)} disabled={fulfill.isPending}>Fulfil from stock</Button>
            )}
          </div>
        </Card>
      ))}
    </div>
  );
}

function ReturnsTab() {
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({ queryKey: qk.sparePartReturns({ status: "pending" }), queryFn: () => api.spareParts.returns({ status: "pending" }) });
  const accept = useMutation({
    mutationFn: (rid: string) => api.spareParts.acceptReturn(rid),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["spare-part-returns"] }); toast.success("Return accepted into faulty stock"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const rows = data ?? [];
  if (rows.length === 0) return <EmptyState icon={PackageCheck} title="No pending returns" description="Faulty parts awaiting acceptance will appear here." />;

  return (
    <div className="grid gap-4 md:grid-cols-2">
      {rows.map((r) => (
        <Card key={r.id} className="gap-3 p-5">
          <div className="flex items-center justify-between">
            <p className="text-sm font-medium">{r.name}</p>
            <StatusBadge status={r.status} />
          </div>
          <div className="space-y-2 text-sm">
            {r.serial && <div className="flex justify-between"><span className="text-muted-foreground">Serial</span><span className="font-medium">{r.serial}</span></div>}
            <div className="flex justify-between gap-4"><span className="text-muted-foreground">Fault</span><span className="text-right font-medium">{r.fault}</span></div>
            <div className="flex justify-between"><span className="text-muted-foreground">Logged</span><span>{fmtDate(r.created_at)}</span></div>
          </div>
          <Button size="sm" className="self-start" onClick={() => accept.mutate(r.id)} disabled={accept.isPending}>
            <PackageCheck className="size-4" /> Accept to faulty stock
          </Button>
        </Card>
      ))}
    </div>
  );
}

function OverridesTab() {
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({ queryKey: qk.services({ override_status: "pending" }), queryFn: () => api.services.list({ override_status: "pending" }) });
  const decide = useMutation({
    mutationFn: ({ id, approve }: { id: string; approve: boolean }) => api.services.decideOverride(id, { approve }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["services"] }); toast.success("Override decided"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const rows = data?.items ?? [];
  if (rows.length === 0) return <EmptyState icon={PackageCheck} title="No pending overrides" description="Charge overrides awaiting a decision will appear here." />;

  return (
    <div className="grid gap-4 md:grid-cols-2">
      {rows.map((s) => (
        <Card key={s.id} className="gap-3 p-5">
          <div className="flex items-center justify-between">
            <Link href={`/service/${s.id}`} className="text-sm font-medium hover:text-primary">{s.customer.name}</Link>
            <span className="text-xs text-muted-foreground">{s.service_number}</span>
          </div>
          <div className="flex items-center justify-between text-sm">
            <span className="text-muted-foreground">Override amount</span>
            <span className="font-semibold">{money(s.override_amount)}</span>
          </div>
          <div className="flex gap-2">
            <Button size="sm" onClick={() => decide.mutate({ id: s.id, approve: true })} disabled={decide.isPending}><Check className="size-4" /> Approve</Button>
            <Button size="sm" variant="ghost" onClick={() => decide.mutate({ id: s.id, approve: false })} disabled={decide.isPending}><X className="size-4" /> Reject</Button>
          </div>
        </Card>
      ))}
    </div>
  );
}
