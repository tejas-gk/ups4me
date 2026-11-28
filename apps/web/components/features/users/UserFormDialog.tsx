"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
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
import { PhoneInput } from "@/components/ui/phone-input";
import * as valid from "@/lib/validation";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { manageableRoles } from "@/lib/rbac";
import { useMe } from "@/hooks/useMe";
import { ROLE_LABELS, type Role } from "@/lib/types";

export function UserFormDialog({
  open,
  onOpenChange,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
}) {
  const qc = useQueryClient();
  const [fullName, setFullName] = useState("");
  const [email, setEmail] = useState("");
  const [phone, setPhone] = useState("");
  const [role, setRole] = useState<Role>("sales_executive");
  const [franchiseId, setFranchiseId] = useState<string>("");
  const [password, setPassword] = useState("");

  const { data: me } = useMe();
  // A delegated manager may only provision the roles in their slice, and a
  // franchise-bound one is locked to their own branch (mirrors the backend).
  const allowedRoles = manageableRoles(me?.role).filter((r) => r in ROLE_LABELS);
  const franchiseLocked = !!me?.franchise_id;

  const selectedRole = allowedRoles.includes(role)
    ? role
    : (allowedRoles[0] ?? "sales_executive");
  const submitFranchiseId = franchiseLocked ? me!.franchise_id : franchiseId || null;

  const franchisesQ = useQuery({
    queryKey: qk.franchises,
    queryFn: api.franchises.list,
    enabled: open,
  });

  const mut = useMutation({
    mutationFn: () =>
      api.users.create({
        full_name: fullName,
        email,
        phone: phone || null,
        role: selectedRole,
        franchise_id: submitFranchiseId,
        password: password || null,
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["users"] });
      toast.success("User created — activation email sent");
      reset();
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function reset() {
    setFullName("");
    setEmail("");
    setPhone("");
    setRole(allowedRoles[0] ?? "sales_executive");
    setFranchiseId("");
    setPassword("");
  }

  function submit() {
    if (!fullName.trim()) return toast.error("Full name is required");
    const emailErr = valid.email(email, { required: true });
    if (emailErr) return toast.error(emailErr);
    const phoneErr = valid.phone(phone);
    if (phoneErr) return toast.error(phoneErr);
    if (password && password.length < 8)
      return toast.error("Password must be at least 8 characters");
    mut.mutate();
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>Create user</DialogTitle>
          <DialogDescription>
            Leave the password blank to email the user a set-password link.
          </DialogDescription>
        </DialogHeader>
        <div className="grid gap-4 py-2">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>Full name</Label>
              <Input value={fullName} onChange={(e) => setFullName(e.target.value)} />
            </div>
            <div className="space-y-2">
              <Label>Email</Label>
              <Input type="email" value={email} onChange={(e) => setEmail(e.target.value)} />
            </div>
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>Phone</Label>
              <PhoneInput value={phone} onValueChange={setPhone} placeholder="Optional" />
            </div>
            <div className="space-y-2">
              <Label>Role</Label>
              <Select value={selectedRole} onValueChange={(v) => v && setRole(v as Role)}>
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {allowedRoles.map((r) => (
                    <SelectItem key={r} value={r}>
                      {ROLE_LABELS[r]}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
          </div>
          {franchiseLocked ? (
            <div className="space-y-2">
              <Label>Franchise</Label>
              <div className="rounded-xl border border-border bg-muted/40 px-3 py-2 text-sm text-muted-foreground">
                {me?.franchise?.name ?? "Your franchise"} — accounts you create belong to your branch.
              </div>
            </div>
          ) : (
            <div className="space-y-2">
              <Label>Franchise<span className="ml-1 font-normal text-muted-foreground">(optional)</span></Label>
              <Select
                value={franchiseId || "__ho__"}
                onValueChange={(v) => setFranchiseId(v === "__ho__" ? "" : v ?? "")}
              >
                <SelectTrigger>
                  <SelectValue placeholder="Head Office (all franchises)" />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="__ho__">Head Office (all franchises)</SelectItem>
                  {(franchisesQ.data?.items ?? []).map((f) => (
                    <SelectItem key={f.id} value={f.id}>
                      {f.name} ({f.code})
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
          )}
          <div className="space-y-2">
            <Label>Password (optional)</Label>
            <Input
              type="password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="Leave blank to email a setup link"
            />
          </div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Creating…" : "Create user"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
