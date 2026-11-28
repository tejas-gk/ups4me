"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { AlertTriangle, Camera, Tags, TrendingDown, Wrench } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DataTable } from "@/components/common/DataTable";
import { Section } from "@/components/common/DetailLayout";
import { EmptyState } from "@/components/common/EmptyState";
import { PageHeader } from "@/components/common/PageHeader";
import { SerialWizard, type SerialSlot } from "@/components/common/SerialWizard";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import {
  Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { MediaUploader } from "@/components/common/MediaUploader";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Textarea } from "@/components/ui/textarea";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { InventoryItem, StockOverviewRow, UntaggedGroup } from "@/lib/domain";
import { qk } from "@/lib/query/keys";
import { can, isHoRole } from "@/lib/rbac";
import type { Role } from "@/lib/types";

/** Roles that may flag a unit in their own inventory as Faulty/Damaged — mirrors
 *  FAULTY_MARK_ROLES in backend inventory_service (warehouse → HO-owned units,
 *  franchise manager/executive → their own franchise's units). */
const FAULTY_MARK_ROLES: ReadonlySet<Role> = new Set<Role>([
  "admin", "warehouse_manager", "warehouse_executive", "franchise_manager", "franchise_executive",
]);
function canMarkFaulty(role: Role | undefined): boolean {
  return !!role && FAULTY_MARK_ROLES.has(role);
}

export function InventoryManager() {
  const { data: me } = useMe();
  // Faulty units are listed owner-scoped to anyone who can read inventory.
  const showFaulty = can(me?.role, "inventory:read");
  return (
    <div>
      <PageHeader title="Inventory" description="Stock levels, serialised units, tagging and demand across the network." />
      <Tabs defaultValue="stock">
        <TabsList className="mb-4">
          <TabsTrigger value="stock">Stock</TabsTrigger>
          <TabsTrigger value="serials">Serial units</TabsTrigger>
          <TabsTrigger value="untagged">Untagged</TabsTrigger>
          {showFaulty && <TabsTrigger value="faulty">Faulty</TabsTrigger>}
          <TabsTrigger value="demand">Demand</TabsTrigger>
        </TabsList>

        <TabsContent value="stock"><StockTab /></TabsContent>
        <TabsContent value="serials"><SerialUnitsTab /></TabsContent>
        <TabsContent value="untagged"><UntaggedTab /></TabsContent>
        {showFaulty && <TabsContent value="faulty"><FaultyTab /></TabsContent>}
        <TabsContent value="demand"><DemandTab /></TabsContent>
      </Tabs>
    </div>
  );
}

/** Dialog listing a product's serial units, searchable + paginated. Shared by the
 *  Stock tab (every in-stock unit, tagged or not) and the Serial units tab (tagged
 *  units) via the "View units" action. In-stock units can be flagged faulty here. */
function ViewUnitsDialog({
  row, onOpenChange, allInStock = false,
}: { row: StockOverviewRow | null; onOpenChange: (v: boolean) => void; allInStock?: boolean }) {
  const { data: me } = useMe();
  const canFlag = canMarkFaulty(me?.role);
  const [toFlag, setToFlag] = useState<InventoryItem | null>(null);
  const [toPhoto, setToPhoto] = useState<InventoryItem | null>(null);
  const filters = allInStock
    ? { product_id: row?.product_id ?? undefined, status: "in_stock", page_size: 100 }
    : { product_id: row?.product_id ?? undefined, tagged: true, page_size: 100 };
  const { data, isLoading } = useQuery({
    queryKey: qk.inventoryItems(filters),
    queryFn: () => api.inventory.items(filters),
    enabled: !!row,
  });
  const units = data?.items ?? [];

  const columns: ColumnDef<InventoryItem, unknown>[] = [
    { header: "UPS4ME serial", cell: ({ row }) => row.original.ups4me_serial ?? <span className="text-muted-foreground">Untagged</span> },
    { header: "Vendor serial", cell: ({ row }) => row.original.vendor_serial ?? "—" },
    { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
  ];

  return (
    <>
    <MarkFaultyDialog item={toFlag} onOpenChange={(v) => { if (!v) setToFlag(null); }} />
    <UnitPhotosDialog item={toPhoto} onOpenChange={(v) => { if (!v) setToPhoto(null); }} />
    <Dialog open={!!row} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-3xl">
        <DialogHeader>
          <DialogTitle>{row?.product_name}</DialogTitle>
          {row && (
            <DialogDescription>
              {row.tagged} tagged · {row.untagged} untagged · {row.faulty} faulty
            </DialogDescription>
          )}
        </DialogHeader>
        <DataTable
          columns={columns}
          data={units}
          isLoading={isLoading}
          searchAccessor={(it) => `${it.ups4me_serial ?? ""} ${it.vendor_serial ?? ""}`}
          searchPlaceholder="Search serials"
          emptyText={allInStock ? "No units in stock." : "No tagged units."}
          rowActions={(u) => (
            <>
              {/* Photos ride with the serialised unit, so they are offered wherever it is listed. */}
              {u.ups4me_serial && (
                <Button variant="ghost" size="sm" data-no-row-nav onClick={() => setToPhoto(u)}>
                  <Camera className="size-4" /> Photos
                </Button>
              )}
              {canFlag && u.status === "in_stock" && u.ups4me_serial && (
                <Button variant="ghost" size="sm" data-no-row-nav onClick={() => setToFlag(u)}>
                  <AlertTriangle className="size-4" /> Mark faulty
                </Button>
              )}
            </>
          )}
        />
      </DialogContent>
    </Dialog>
    </>
  );
}

/** Reason dialog for registering a unit as Faulty/Damaged. */
function MarkFaultyDialog({ item, onOpenChange }: { item: InventoryItem | null; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const [reason, setReason] = useState("");
  const mark = useMutation({
    mutationFn: () => api.inventory.markFaulty(item!.id, reason.trim()),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["faulty"] });
      qc.invalidateQueries({ queryKey: ["inventory-items"] });
      qc.invalidateQueries({ queryKey: ["inventory-overview"] });
      qc.invalidateQueries({ queryKey: ["stock"] });
      toast.success("Unit marked faulty");
      setReason("");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });
  const close = (v: boolean) => {
    if (mark.isPending) return;
    if (!v) setReason("");
    onOpenChange(v);
  };
  return (
    <Dialog open={!!item} onOpenChange={close}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>Mark as faulty / damaged</DialogTitle>
          <DialogDescription>
            {item?.product_name} · {item?.ups4me_serial ?? item?.vendor_serial ?? "Untagged unit"}. The unit leaves
            available stock and moves to the Faulty list until it is fixed or discarded.
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-1.5">
          <Label htmlFor="faulty-reason">Reason</Label>
          <Textarea
            id="faulty-reason"
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            placeholder="e.g. Damaged in transit, does not power on"
            maxLength={500}
          />
        </div>
        <div className="flex justify-end gap-2">
          <Button variant="ghost" disabled={mark.isPending} onClick={() => close(false)}>Cancel</Button>
          <Button variant="destructive" disabled={!reason.trim() || mark.isPending} onClick={() => mark.mutate()}>
            Mark faulty
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}

function StockTab() {
  const [active, setActive] = useState<StockOverviewRow | null>(null);
  const { data, isLoading } = useQuery({
    queryKey: ["inventory-overview", ""],
    queryFn: () => api.inventory.overview(),
  });
  const rows = data ?? [];

  const columns: ColumnDef<StockOverviewRow, unknown>[] = [
    {
      header: "Product",
      cell: ({ row }) => (
        <div>
          <p className="font-medium">{row.original.product_name}</p>
          {row.original.product_code && <p className="text-xs text-muted-foreground">{row.original.product_code}</p>}
        </div>
      ),
    },
    { header: "Tagged", cell: ({ row }) => <span className="tabular-nums">{row.original.tagged}</span> },
    { header: "Untagged", cell: ({ row }) => <span className="tabular-nums">{row.original.untagged}</span> },
    { header: "Faulty", cell: ({ row }) => <span className="tabular-nums">{row.original.faulty}</span> },
    { header: "Total", cell: ({ row }) => <span className="tabular-nums font-medium">{row.original.total}</span> },
  ];

  return (
    <>
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        searchAccessor={(s) => `${s.product_name} ${s.product_code ?? ""}`}
        searchPlaceholder="Search stock"
        emptyText="No stock recorded."
        rowActions={(r) => (
          <Button variant="outline" size="sm" data-no-row-nav onClick={() => setActive(r)}>
            View units
          </Button>
        )}
      />
      <ViewUnitsDialog row={active} onOpenChange={(v) => !v && setActive(null)} allInStock />
    </>
  );
}

function SerialUnitsTab() {
  const [active, setActive] = useState<StockOverviewRow | null>(null);
  const { data, isLoading } = useQuery({
    queryKey: ["inventory-overview", ""],
    queryFn: () => api.inventory.overview(),
  });
  const rows = (data ?? []).filter((r) => r.tagged > 0);

  const columns: ColumnDef<StockOverviewRow, unknown>[] = [
    {
      header: "Product",
      cell: ({ row }) => (
        <div>
          <p className="font-medium">{row.original.product_name}</p>
          {row.original.product_code && <p className="text-xs text-muted-foreground">{row.original.product_code}</p>}
        </div>
      ),
    },
    { header: "Tagged", cell: ({ row }) => <span className="tabular-nums font-medium">{row.original.tagged}</span> },
  ];

  return (
    <>
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        searchAccessor={(s) => `${s.product_name} ${s.product_code ?? ""}`}
        searchPlaceholder="Search serial units"
        emptyText="No serialised units."
        rowActions={(r) => (
          <Button variant="outline" size="sm" data-no-row-nav onClick={() => setActive(r)}>
            View units
          </Button>
        )}
      />
      <ViewUnitsDialog row={active} onOpenChange={(v) => !v && setActive(null)} />
    </>
  );
}

function UntaggedTab() {
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({ queryKey: qk.untagged, queryFn: () => api.inventory.untagged() });
  const [active, setActive] = useState<UntaggedGroup | null>(null);

  const itemFilters = { product_id: active?.product_id ?? undefined, status: "in_stock", tagged: false, page_size: 200 };
  const { data: itemsData } = useQuery({
    queryKey: qk.inventoryItems(itemFilters),
    queryFn: () => api.inventory.items(itemFilters),
    enabled: !!active,
  });
  const items = itemsData?.items ?? [];
  const slots: SerialSlot[] = active
    ? items.map((it, idx) => ({
        key: it.id, itemId: it.id, productId: active.product_id!, productName: active.product_name, unitIndex: idx,
      }))
    : [];

  const close = () => {
    setActive(null);
    qc.invalidateQueries({ queryKey: qk.untagged });
    qc.invalidateQueries({ queryKey: ["inventory-items"] });
    qc.invalidateQueries({ queryKey: ["inventory-overview"] });
    qc.invalidateQueries({ queryKey: ["stock"] });
  };

  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const groups = data ?? [];
  if (!groups.length) return <EmptyState icon={Tags} title="Nothing to tag" description="Every unit in stock has a UPS4ME serial." />;

  return (
    <>
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {groups.map((g) => (
          <Card key={g.product_id ?? g.product_name} className="gap-4">
            <div>
              <p className="font-medium">{g.product_name}</p>
              <p className="mt-1 text-sm text-muted-foreground">{g.count} untagged {g.count === 1 ? "unit" : "units"}</p>
            </div>
            <Button variant="outline" className="w-full" onClick={() => setActive(g)}>
              <Tags className="size-4" /> Tag serials
            </Button>
          </Card>
        ))}
      </div>
      <SerialWizard
        open={!!active}
        onOpenChange={(v) => { if (!v) close(); }}
        slots={slots}
        title="Tag serials"
        mode="tag"
        draftKey={`untag-${active?.product_id ?? ""}`}
        requireUps
        onTag={async (itemId, body) => { await api.inventory.tag(itemId, body); }}
      />
    </>
  );
}

function FaultyTab() {
  const qc = useQueryClient();
  const { data: me } = useMe();
  const canManage = can(me?.role, "faulty:manage");
  const { data, isLoading } = useQuery({ queryKey: qk.faulty, queryFn: () => api.spareParts.faulty() });
  const [toDiscard, setToDiscard] = useState<InventoryItem | null>(null);

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: ["faulty"] });
    qc.invalidateQueries({ queryKey: ["inventory-items"] });
    qc.invalidateQueries({ queryKey: ["inventory-overview"] });
    qc.invalidateQueries({ queryKey: ["stock"] });
  };
  const fixed = useMutation({
    mutationFn: (id: string) => api.spareParts.markFixed(id),
    onSuccess: () => { invalidate(); toast.success("Marked as fixed"); },
    onError: (e) => toast.error((e as Error).message),
  });
  const discard = useMutation({
    mutationFn: (id: string) => api.spareParts.discard(id),
    onSuccess: () => { invalidate(); toast.success("Unit discarded"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const items = data ?? [];
  if (!items.length) return <EmptyState icon={Wrench} title="No faulty units" description="Units marked faulty or damaged, awaiting repair or disposal, appear here." />;

  const busy = fixed.isPending || discard.isPending;

  return (
    <>
      <Section>
        {items.map((it) => (
          <div key={it.id} className="flex flex-wrap items-center gap-3 border-b border-border py-3 last:border-0">
            <div className="min-w-0 flex-1">
              <p className="truncate text-sm font-medium">{it.product_name}</p>
              <p className="truncate text-xs text-muted-foreground">{it.ups4me_serial ?? it.vendor_serial ?? "—"}</p>
            </div>
            <StatusBadge status="faulty" tone="danger" label="Faulty" />
            {canManage && (
              <div className="flex items-center gap-2">
                <Button variant="outline" size="sm" disabled={busy} onClick={() => fixed.mutate(it.id)}>Fixed</Button>
                <Button variant="ghost" size="sm" disabled={busy} onClick={() => setToDiscard(it)}>Discard</Button>
              </div>
            )}
          </div>
        ))}
      </Section>
      <ConfirmDialog
        open={!!toDiscard}
        onOpenChange={(v) => { if (!v) setToDiscard(null); }}
        title="Discard permanently?"
        description="This unit is removed from the database and cannot be recovered."
        confirmLabel="Discard"
        destructive
        onConfirm={async () => { if (toDiscard) await discard.mutateAsync(toDiscard.id); }}
      />
    </>
  );
}

function DemandTab() {
  const { data: me } = useMe();
  const isHo = isHoRole(me?.role);
  const [input, setInput] = useState("5");
  const [threshold, setThreshold] = useState(5);
  const { data, isLoading } = useQuery({
    queryKey: ["inventory-demand", threshold],
    queryFn: () => api.inventory.demand(threshold),
  });

  const apply = () => {
    const n = Number(input);
    setThreshold(Number.isFinite(n) && n >= 0 ? n : 5);
  };

  const franchiseLow = data?.franchise_low ?? [];
  const centralLow = data?.central_low ?? [];

  return (
    <div className="space-y-6">
      <div className="flex items-end gap-3">
        <div className="space-y-1.5">
          <Label htmlFor="demand-threshold">Low-stock threshold</Label>
          <Input
            id="demand-threshold"
            type="number"
            min={0}
            value={input}
            onChange={(e) => setInput(e.target.value)}
            onKeyDown={(e) => { if (e.key === "Enter") apply(); }}
            className="w-32"
          />
        </div>
        <Button onClick={apply}>Apply</Button>
      </div>

      {isLoading ? (
        <Skeleton className="h-40 w-full rounded-2xl" />
      ) : (
        <div className={isHo ? "grid gap-6 lg:grid-cols-2" : "grid gap-6"}>
          <Section title={isHo ? "Franchise stock to fulfil" : "Stock to replenish"}>
            {franchiseLow.length === 0 ? (
              <p className="py-6 text-center text-sm text-muted-foreground">No outstanding demand.</p>
            ) : franchiseLow.map((r, i) => (
              <div key={`${r.franchise_id}-${r.product_id}-${i}`} className="flex items-center gap-3 border-b border-border py-3 last:border-0">
                <div className="min-w-0 flex-1">
                  <p className="truncate text-sm font-medium">{r.product_name}</p>
                  {isHo && <p className="truncate text-xs text-muted-foreground">{r.franchise_name}</p>}
                </div>
                <span className="tabular-nums text-sm font-medium">{r.on_hand}</span>
              </div>
            ))}
          </Section>

          {isHo && (
            <Section title="Central low stock">
              {centralLow.length === 0 ? (
                <p className="py-6 text-center text-sm text-muted-foreground">Central stock is healthy.</p>
              ) : centralLow.map((r, i) => (
                <div key={`${r.product_id}-${i}`} className="flex items-center gap-3 border-b border-border py-3 last:border-0">
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-sm font-medium">{r.product_name}</p>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="tabular-nums text-sm font-medium">{r.central_stock}</span>
                    <TrendingDown className="size-4 text-amber-600 dark:text-amber-400" />
                  </div>
                </div>
              ))}
            </Section>
          )}
        </div>
      )}
    </div>
  );
}

/** Per-unit evidence: one label photo + one product photo, both OPTIONAL.
 *  They belong to the unit, so they follow it wherever it goes rather than
 *  living on the purchase order or dispatch it happened to arrive on. */
function UnitPhotosDialog({ item, onOpenChange }: { item: InventoryItem | null; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({
    queryKey: ["inventory-item-media", item?.id],
    queryFn: () => api.inventory.itemMedia(item!.id),
    enabled: !!item,
  });
  const have = new Set((data ?? []).map((m) => m.kind));

  const upload = useMutation({
    mutationFn: ({ kind, dataBase64, contentType }: { kind: string; dataBase64: string; contentType: string }) =>
      api.inventory.addItemMedia(item!.id, { kind, data_base64: dataBase64, content_type: contentType }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["inventory-item-media", item?.id] });
      toast.success("Photo saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <Dialog open={!!item} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>Unit photos</DialogTitle>
          <DialogDescription>
            {item?.ups4me_serial ?? item?.vendor_serial ?? "—"} · both photos are optional
          </DialogDescription>
        </DialogHeader>
        {isLoading ? <Skeleton className="h-24 w-full rounded-xl" /> : (
          <div className="space-y-4">
            {([["label_photo", "Label photo"], ["product_photo", "Product photo"]] as const).map(([kind, label]) => (
              <div key={kind} className="space-y-2">
                <Label>{label}{have.has(kind) && <span className="ml-2 text-xs text-muted-foreground">captured — uploading replaces it</span>}</Label>
                <MediaUploader
                  label={have.has(kind) ? `Replace ${label.toLowerCase()}` : `Add ${label.toLowerCase()}`}
                  count={have.has(kind) ? 1 : 0}
                  max={1}
                  disabled={upload.isPending}
                  onUpload={async (dataBase64, contentType) => {
                    await upload.mutateAsync({ kind, dataBase64, contentType });
                  }}
                />
              </div>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
