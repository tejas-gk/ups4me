"use client";

import { useMutation, useQueryClient } from "@tanstack/react-query";
import { Gauge, Plus, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Switch } from "@/components/ui/switch";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import {
  ROLE_LABELS,
  type FieldDatatype,
  type FieldGroup,
  type ProductType,
  type Role,
} from "@/lib/types";

const DEFAULT_ROLE: Role = "sales_executive";

interface EditorField {
  name: string;
  datatype: FieldDatatype;
  required: boolean;
  options: string[]; // dropdown option values
  // number routing
  threshold: string;
  roleBelow: Role;
  roleAtOrAbove: Role;
  // dropdown routing: optionValue -> role
  optionRoles: Record<string, Role>;
}

function blankField(): EditorField {
  return {
    name: "",
    datatype: "text",
    required: false,
    options: [],
    threshold: "",
    roleBelow: DEFAULT_ROLE,
    roleAtOrAbove: DEFAULT_ROLE,
    optionRoles: {},
  };
}

function toEditor(f: ProductType["fields"][number]): EditorField {
  const r = (f.routing ?? {}) as Record<string, unknown>;
  return {
    name: f.name,
    datatype: f.datatype,
    required: f.required,
    options: (f.options as string[]) ?? [],
    threshold: r.threshold != null ? String(r.threshold) : "",
    roleBelow: (r.role_below as Role) ?? DEFAULT_ROLE,
    roleAtOrAbove: (r.role_at_or_above as Role) ?? DEFAULT_ROLE,
    optionRoles: (r.options as Record<string, Role>) ?? {},
  };
}

/** Serialize an editor field for the API. Reading-group fields never carry routing. */
function serializeField(f: EditorField, sort: number, group: FieldGroup) {
  let routing: Record<string, unknown> = {};
  if (group === "requirement" && f.datatype === "number" && f.threshold !== "") {
    routing = {
      threshold: Number(f.threshold),
      role_below: f.roleBelow,
      role_at_or_above: f.roleAtOrAbove,
    };
  } else if (group === "requirement" && f.datatype === "dropdown") {
    const optRoles: Record<string, string> = {};
    for (const opt of f.options) {
      if (opt && f.optionRoles[opt]) optRoles[opt] = f.optionRoles[opt];
    }
    if (Object.keys(optRoles).length) routing = { options: optRoles };
  }
  return {
    group,
    name: f.name.trim(),
    datatype: f.datatype,
    options: f.datatype === "dropdown" ? f.options.filter(Boolean) : [],
    routing,
    required: f.required,
    sort,
  };
}

function RoleSelect({
  value,
  onChange,
}: {
  value: Role;
  onChange: (r: Role) => void;
}) {
  return (
    <Select value={value} onValueChange={(v) => v && onChange(v as Role)}>
      <SelectTrigger>
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        {Object.entries(ROLE_LABELS).map(([r, label]) => (
          <SelectItem key={r} value={r}>
            {label}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  );
}

/** One field editor. `showRouting` adds the condition→role blocks (requirement group only). */
function FieldRow({
  field: f,
  onPatch,
  onRemove,
  showRouting,
}: {
  field: EditorField;
  onPatch: (patch: Partial<EditorField>) => void;
  onRemove: () => void;
  showRouting: boolean;
}) {
  return (
    <div className="space-y-3 rounded-xl border border-border p-3">
      <div className="flex items-start gap-2">
        <div className="flex-1 space-y-2">
          <Label className="text-xs">Field name</Label>
          <Input
            value={f.name}
            onChange={(e) => onPatch({ name: e.target.value })}
            placeholder={showRouting ? "Capacity" : "Input (V)"}
          />
        </div>
        <div className="w-40 space-y-2">
          <Label className="text-xs">Type</Label>
          <Select
            value={f.datatype}
            onValueChange={(v) => v && onPatch({ datatype: v as FieldDatatype })}
          >
            <SelectTrigger>
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="text">Text</SelectItem>
              <SelectItem value="number">Number</SelectItem>
              <SelectItem value="dropdown">Dropdown</SelectItem>
            </SelectContent>
          </Select>
        </div>
        <Button
          type="button"
          variant="ghost"
          size="icon"
          className="mt-6 size-8"
          onClick={onRemove}
        >
          <Trash2 className="size-4 text-destructive" />
        </Button>
      </div>

      <label className="flex items-center gap-2 text-sm">
        <Switch checked={f.required} onCheckedChange={(v) => onPatch({ required: v })} />
        Required
      </label>

      {showRouting && f.datatype === "number" && (
        <div className="space-y-3 rounded-lg bg-muted/40 p-3">
          <p className="text-xs font-medium text-muted-foreground">
            Routing condition (optional)
          </p>
          <div className="grid gap-3 sm:grid-cols-3">
            <div className="space-y-2">
              <Label className="text-xs">If value is under</Label>
              <Input
                type="number"
                value={f.threshold}
                onChange={(e) => onPatch({ threshold: e.target.value })}
                placeholder="10"
              />
            </div>
            <div className="space-y-2">
              <Label className="text-xs">…assign to</Label>
              <RoleSelect value={f.roleBelow} onChange={(r) => onPatch({ roleBelow: r })} />
            </div>
            <div className="space-y-2">
              <Label className="text-xs">At or above, assign to</Label>
              <RoleSelect
                value={f.roleAtOrAbove}
                onChange={(r) => onPatch({ roleAtOrAbove: r })}
              />
            </div>
          </div>
        </div>
      )}

      {f.datatype === "dropdown" && (
        <div className="space-y-3 rounded-lg bg-muted/40 p-3">
          <div className="flex items-center justify-between">
            <p className="text-xs font-medium text-muted-foreground">
              {showRouting ? "Options → routed role" : "Options"}
            </p>
            <Button
              type="button"
              variant="outline"
              size="sm"
              onClick={() => onPatch({ options: [...f.options, ""] })}
            >
              <Plus className="size-4" /> Option
            </Button>
          </div>
          {f.options.length === 0 && (
            <p className="text-xs text-muted-foreground">No options yet.</p>
          )}
          {f.options.map((opt, oi) => (
            <div key={oi} className="flex items-center gap-2">
              <Input
                className="flex-1"
                value={opt}
                placeholder="Option value"
                onChange={(e) => {
                  const next = [...f.options];
                  const prev = next[oi];
                  next[oi] = e.target.value;
                  const roles = { ...f.optionRoles };
                  if (prev in roles) {
                    roles[e.target.value] = roles[prev];
                    if (prev !== e.target.value) delete roles[prev];
                  }
                  onPatch({ options: next, optionRoles: roles });
                }}
              />
              {showRouting && (
                <div className="w-44">
                  <RoleSelect
                    value={f.optionRoles[opt] ?? DEFAULT_ROLE}
                    onChange={(r) =>
                      onPatch({ optionRoles: { ...f.optionRoles, [opt]: r } })
                    }
                  />
                </div>
              )}
              <Button
                type="button"
                variant="ghost"
                size="icon"
                className="size-8"
                onClick={() => {
                  const next = f.options.filter((_, idx) => idx !== oi);
                  const roles = { ...f.optionRoles };
                  delete roles[opt];
                  onPatch({ options: next, optionRoles: roles });
                }}
              >
                <Trash2 className="size-4 text-destructive" />
              </Button>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

export function ProductTypeFormDialog({
  open,
  onOpenChange,
  productType,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  productType?: ProductType | null;
}) {
  const qc = useQueryClient();
  const editing = !!productType;

  const [name, setName] = useState("");
  const [prefix, setPrefix] = useState("");
  const [qtyEnabled, setQtyEnabled] = useState(true);
  const [isActive, setIsActive] = useState(true);
  const [fields, setFields] = useState<EditorField[]>([]);
  const [readings, setReadings] = useState<EditorField[]>([]);

  useEffect(() => {
    if (!open) return;
    if (productType) {
      setName(productType.name);
      setPrefix(productType.prefix ?? "");
      setQtyEnabled(productType.qty_enabled);
      setIsActive(productType.is_active);
      setFields(
        productType.fields
          .filter((f) => (f.group ?? "requirement") === "requirement")
          .map(toEditor),
      );
      setReadings(productType.fields.filter((f) => f.group === "reading").map(toEditor));
    } else {
      setName("");
      setPrefix("");
      setQtyEnabled(true);
      setIsActive(true);
      setFields([]);
      setReadings([]);
    }
  }, [open, productType]);

  function patchField(i: number, patch: Partial<EditorField>) {
    setFields((fs) => fs.map((f, idx) => (idx === i ? { ...f, ...patch } : f)));
  }
  function patchReading(i: number, patch: Partial<EditorField>) {
    setReadings((fs) => fs.map((f, idx) => (idx === i ? { ...f, ...patch } : f)));
  }

  const mut = useMutation({
    mutationFn: () => {
      const body = {
        name: name.trim(),
        prefix: prefix.trim() || null,
        qty_enabled: qtyEnabled,
        is_active: isActive,
        sort: productType?.sort ?? 0,
        fields: [
          ...fields.map((f, i) => serializeField(f, i, "requirement")),
          ...readings.map((f, i) => serializeField(f, fields.length + i, "reading")),
        ],
      };
      return editing
        ? api.productTypes.update(productType!.id, body)
        : api.productTypes.create(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.productTypes });
      toast.success(editing ? "Product type updated" : "Product type created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    if (!name.trim()) return toast.error("Name is required");
    for (const f of [...fields, ...readings]) {
      if (!f.name.trim()) return toast.error("Every field needs a name");
      if (f.datatype === "dropdown" && f.options.filter(Boolean).length === 0)
        return toast.error(`Add at least one option to "${f.name || "the dropdown field"}"`);
    }
    mut.mutate();
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-2xl">
        <DialogHeader>
          <DialogTitle>{editing ? "Edit product type" : "New product type"}</DialogTitle>
          <DialogDescription>
            Configure the fields a sales exec fills in (and how they route the lead), plus the
            readings a technician records when commissioning this product.
          </DialogDescription>
        </DialogHeader>

        <div className="grid gap-5 py-2">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>Name</Label>
              <Input value={name} onChange={(e) => setName(e.target.value)} placeholder="UPS" />
            </div>
            <div className="flex items-end gap-6">
              <label className="flex items-center gap-2 text-sm">
                <Switch checked={qtyEnabled} onCheckedChange={setQtyEnabled} />
                Quantity field
              </label>
              <label className="flex items-center gap-2 text-sm">
                <Switch checked={isActive} onCheckedChange={setIsActive} />
                Active
              </label>
            </div>
            <div className="space-y-2">
              <Label>Code prefix</Label>
              <Input
                value={prefix}
                onChange={(e) =>
                  setPrefix(e.target.value.replace(/[^a-zA-Z0-9]/g, "").slice(0, 8).toUpperCase())
                }
                placeholder="UPS"
              />
              <p className="text-xs text-muted-foreground">
                Products of this type are coded {prefix || "<PREFIX>"}-00001.
              </p>
            </div>
          </div>

          <div className="space-y-3">
            <div className="flex items-center justify-between">
              <Label>Requirement fields</Label>
              <Button
                type="button"
                variant="outline"
                size="sm"
                onClick={() => setFields((fs) => [...fs, blankField()])}
              >
                <Plus className="size-4" /> Add field
              </Button>
            </div>

            {fields.length === 0 && (
              <p className="rounded-lg border border-dashed py-6 text-center text-sm text-muted-foreground">
                No fields yet. Add one (e.g. a “Capacity” number field).
              </p>
            )}

            {fields.map((f, i) => (
              <FieldRow
                key={i}
                field={f}
                onPatch={(patch) => patchField(i, patch)}
                onRemove={() => setFields((fs) => fs.filter((_, idx) => idx !== i))}
                showRouting
              />
            ))}
          </div>

          <div className="space-y-3 rounded-xl border border-border/70 bg-muted/20 p-3">
            <div className="flex items-center justify-between">
              <Label className="flex items-center gap-2">
                <Gauge className="size-4 text-muted-foreground" /> Readings required
              </Label>
              <Button
                type="button"
                variant="outline"
                size="sm"
                onClick={() => setReadings((fs) => [...fs, blankField()])}
              >
                <Plus className="size-4" /> Add reading
              </Button>
            </div>
            <p className="text-xs text-muted-foreground">
              Measurements a technician records per installed unit at commissioning (e.g. Input
              (V), Output (V), Load (%)). Leave empty if this product needs none.
            </p>

            {readings.map((f, i) => (
              <FieldRow
                key={i}
                field={f}
                onPatch={(patch) => patchReading(i, patch)}
                onRemove={() => setReadings((fs) => fs.filter((_, idx) => idx !== i))}
                showRouting={false}
              />
            ))}
          </div>
        </div>

        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : editing ? "Save changes" : "Create product type"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
