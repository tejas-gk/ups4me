"use client";

import { useQuery } from "@tanstack/react-query";
import { type ColumnDef } from "@tanstack/react-table";
import { Users } from "lucide-react";
import { useMemo, useState } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { isHoRole } from "@/lib/rbac";
import { type SaleRegistryCustomerRow, type SaleRegistryRow } from "@/lib/domain";

export function SaleRegistryManager() {
  const { data: me } = useMe();
  const ho = isHoRole(me?.role);
  const [franchiseId, setFranchiseId] = useState<string>("");
  const [selected, setSelected] = useState<SaleRegistryRow | null>(null);

  const filters = useMemo(
    () => (franchiseId ? { franchise_id: franchiseId } : {}),
    [franchiseId],
  );

  const { data, isLoading } = useQuery({
    queryKey: qk.saleRegistry(filters),
    queryFn: () => api.saleRegistry.products(filters),
  });

  const franchisesQ = useQuery({
    queryKey: qk.franchises,
    queryFn: api.franchises.list,
    enabled: ho,
  });

  const columns = useMemo<ColumnDef<SaleRegistryRow, unknown>[]>(() => [
    { header: "Code", cell: ({ row }) => <span className="font-mono text-xs">{row.original.code}</span> },
    { header: "Product", cell: ({ row }) => <span className="font-medium">{row.original.name}</span> },
    { header: "Type", cell: ({ row }) =>
        row.original.type_name
          ? <Badge variant="secondary">{row.original.type_name}</Badge>
          : <span className="text-muted-foreground">—</span> },
    { header: "Units sold", cell: ({ row }) => <span className="tabular-nums">{row.original.units_sold}</span> },
  ], []);

  return (
    <div>
      <PageHeader
        title="Sale Registry"
        description="Every product ever sold and how many units. Drill into a product to see the customers who own it."
      />
      <DataTable
        columns={columns}
        data={data ?? []}
        isLoading={isLoading}
        searchAccessor={(p) => `${p.code} ${p.name} ${p.type_name ?? ""}`}
        searchPlaceholder="Search by product code or name"
        emptyText="No products have been sold yet."
        toolbarExtra={
          ho && (
            <Select value={franchiseId || "all"} onValueChange={(v) => setFranchiseId(v === "all" ? "" : v)}>
              <SelectTrigger className="h-11 w-full sm:w-56"><SelectValue placeholder="All franchises" /></SelectTrigger>
              <SelectContent>
                <SelectItem value="all">All franchises</SelectItem>
                {(franchisesQ.data?.items ?? []).map((f) => (
                  <SelectItem key={f.id} value={f.id}>{f.name}</SelectItem>
                ))}
              </SelectContent>
            </Select>
          )
        }
        rowActions={(p) => (
          <Button variant="ghost" size="sm" onClick={() => setSelected(p)}>
            <Users className="size-4" /> View customers
          </Button>
        )}
      />

      <ProductCustomersDialog
        product={selected}
        franchiseId={franchiseId}
        onOpenChange={(v) => { if (!v) setSelected(null); }}
      />
    </div>
  );
}

function ProductCustomersDialog({
  product,
  franchiseId,
  onOpenChange,
}: {
  product: SaleRegistryRow | null;
  franchiseId: string;
  onOpenChange: (open: boolean) => void;
}) {
  const productId = product?.product_id ?? "";
  const filters = useMemo(
    () => (franchiseId ? { franchise_id: franchiseId } : {}),
    [franchiseId],
  );

  const { data, isLoading } = useQuery({
    queryKey: qk.saleRegistryCustomers(productId, filters),
    queryFn: () => api.saleRegistry.customers(productId, filters),
    enabled: !!product,
  });

  const columns = useMemo<ColumnDef<SaleRegistryCustomerRow, unknown>[]>(() => [
    { header: "Customer", cell: ({ row }) => (
        <div>
          <div className="font-medium">{row.original.name}</div>
          {row.original.code && <div className="text-xs text-muted-foreground">{row.original.code}</div>}
        </div>
      ) },
    { header: "Phone", cell: ({ row }) =>
        row.original.phone
          ? <span className="tabular-nums">{row.original.phone}</span>
          : <span className="text-muted-foreground">—</span> },
    { header: "Units", cell: ({ row }) => <span className="tabular-nums">{row.original.units}</span> },
    { header: "Warranty", cell: ({ row }) =>
        row.original.in_warranty
          ? <Badge className="border-emerald-200 bg-emerald-50 text-emerald-700 dark:border-emerald-900/40 dark:bg-emerald-950/40 dark:text-emerald-300">In warranty</Badge>
          : <Badge variant="outline" className="text-muted-foreground">Not in warranty</Badge> },
    { header: "AMC", cell: ({ row }) =>
        row.original.amc_active
          ? <Badge className="border-blue-200 bg-blue-50 text-blue-700 dark:border-blue-900/40 dark:bg-blue-950/40 dark:text-blue-300">AMC active</Badge>
          : <span className="text-muted-foreground">—</span> },
    { header: "Latest", cell: ({ row }) => (
        <div className="text-xs">
          {row.original.latest_order_number && <div className="font-mono">{row.original.latest_order_number}</div>}
          {row.original.latest_invoice_number && <div className="font-mono text-muted-foreground">{row.original.latest_invoice_number}</div>}
          {!row.original.latest_order_number && !row.original.latest_invoice_number && <span className="text-muted-foreground">—</span>}
        </div>
      ) },
  ], []);

  const tableFilters = useMemo<TableFilter<SaleRegistryCustomerRow>[]>(() => [
    {
      id: "warranty",
      label: "Warranty",
      options: [
        { value: "in", label: "In warranty" },
        { value: "out", label: "Not in warranty" },
      ],
      test: (row, v) => (v === "in" ? row.in_warranty : !row.in_warranty),
    },
    {
      id: "amc",
      label: "AMC",
      options: [{ value: "active", label: "AMC active" }],
      test: (row, v) => (v === "active" ? row.amc_active : true),
    },
  ], []);

  return (
    <Dialog open={!!product} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-3xl max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>
            {product?.name}
            {product?.code && <span className="ml-2 font-mono text-sm font-normal text-muted-foreground">{product.code}</span>}
          </DialogTitle>
        </DialogHeader>
        <DataTable
          columns={columns}
          data={data ?? []}
          isLoading={isLoading}
          searchAccessor={(c) => `${c.name} ${c.phone ?? ""} ${c.code ?? ""} ${c.latest_order_number ?? ""} ${c.latest_invoice_number ?? ""}`}
          searchPlaceholder="Search customer, order or invoice"
          filters={tableFilters}
          emptyText="No customers own this product yet."
          rowHref={(c) => `/customers/${c.customer_id}`}
        />
      </DialogContent>
    </Dialog>
  );
}
