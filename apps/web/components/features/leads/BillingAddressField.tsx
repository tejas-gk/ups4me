"use client";

import { Pencil } from "lucide-react";

import { Button } from "@/components/ui/button";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import type { Lead } from "@/lib/domain";

/** The lead's complete postal address — "address, taluk, city - pincode" —
 *  skipping empty parts (mirrors the backend's lead_full_address). */
export function leadFullAddress(lead?: Pick<Lead, "address" | "taluk" | "city" | "pincode"> | null): string {
  if (!lead) return "";
  const head = [lead.address, lead.taluk, lead.city].map((p) => p?.trim()).filter(Boolean).join(", ");
  const pin = lead.pincode?.trim();
  return pin ? (head ? `${head} - ${pin}` : pin) : head;
}

/** Billing address on the convert dialogs: prefilled from the lead and shown
 *  read-only; "Edit" reveals the textarea only when something changed. */
export function BillingAddressField({ value, onChange, editing, onEdit }: {
  value: string; onChange: (v: string) => void; editing: boolean; onEdit: () => void;
}) {
  return (
    <div className="space-y-2">
      <div className="flex items-center justify-between">
        <Label>Billing address</Label>
        {!editing && (
          <Button type="button" variant="ghost" size="sm" onClick={onEdit}>
            <Pencil className="size-3.5" /> Edit
          </Button>
        )}
      </div>
      {editing ? (
        <Textarea value={value} onChange={(e) => onChange(e.target.value)} placeholder="Invoice billing address" maxLength={500} />
      ) : (
        <p className="whitespace-pre-line rounded-md border border-border bg-muted/40 px-3 py-2 text-sm">{value}</p>
      )}
    </div>
  );
}
