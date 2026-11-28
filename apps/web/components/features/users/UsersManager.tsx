"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { MoreHorizontal, UserPlus } from "lucide-react";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { UserFormDialog } from "@/components/features/users/UserFormDialog";
import { Avatar, AvatarFallback } from "@/components/ui/avatar";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { can, manageableRoles } from "@/lib/rbac";
import { useMe } from "@/hooks/useMe";
import { ROLE_LABELS, type User } from "@/lib/types";
import { initials } from "@/lib/ui";

function StatusBadge({ user }: { user: User }) {
  if (!user.is_active)
    return <Badge variant="secondary" className="text-muted-foreground">Deactivated</Badge>;
  if (!user.is_verified)
    return (
      <Badge className="border-amber-200 bg-amber-50 text-amber-700 dark:border-amber-900/40 dark:bg-amber-950/40 dark:text-amber-300">
        Pending
      </Badge>
    );
  return (
    <Badge className="border-emerald-200 bg-emerald-50 text-emerald-700 dark:border-emerald-900/40 dark:bg-emerald-950/40 dark:text-emerald-300">
      Active
    </Badge>
  );
}

function RowActions({ user }: { user: User }) {
  const qc = useQueryClient();
  const { data: me } = useMe();
  const [confirmDelete, setConfirmDelete] = useState(false);
  const deactivate = useMutation({
    mutationFn: () => api.users.deactivate(user.id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["users"] });
      toast.success(`${user.full_name} deactivated`);
    },
    onError: (e) => toast.error((e as Error).message),
  });
  const resend = useMutation({
    mutationFn: () => api.users.resendVerification(user.id),
    onSuccess: () => toast.success("Activation email sent"),
    onError: (e) => toast.error((e as Error).message),
  });
  const remove = useMutation({
    mutationFn: () => api.users.remove(user.id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["users"] });
      toast.success(`${user.full_name} deleted`);
    },
  });
  const canDelete = can(me?.role, "user:delete") && me?.id !== user.id;
  return (
    <>
      <DropdownMenu>
        <DropdownMenuTrigger asChild>
          <Button variant="ghost" size="icon" className="size-9">
            <MoreHorizontal className="size-4" />
          </Button>
        </DropdownMenuTrigger>
        <DropdownMenuContent align="end">
          <DropdownMenuItem onSelect={() => resend.mutate()}>Resend activation</DropdownMenuItem>
          {user.is_active && (
            <DropdownMenuItem variant="destructive" onSelect={() => deactivate.mutate()}>
              Deactivate
            </DropdownMenuItem>
          )}
          {canDelete && (
            <DropdownMenuItem variant="destructive" onSelect={() => setConfirmDelete(true)}>
              Delete permanently
            </DropdownMenuItem>
          )}
        </DropdownMenuContent>
      </DropdownMenu>
      <ConfirmDialog
        open={confirmDelete}
        onOpenChange={setConfirmDelete}
        title="Delete user"
        description={`Permanently remove ${user.full_name} and revoke all sessions. This cannot be undone.`}
        confirmLabel="Delete permanently"
        destructive
        onConfirm={async () => {
          await remove.mutateAsync();
        }}
      />
    </>
  );
}

export function UsersManager() {
  const [open, setOpen] = useState(false);

  const { data, isLoading } = useQuery({
    queryKey: qk.users({ page_size: 100 }),
    queryFn: () => api.users.list({ page_size: 100 }),
  });

  const columns = useMemo<ColumnDef<User, unknown>[]>(
    () => [
      {
        header: "Member",
        accessorKey: "full_name",
        cell: ({ row }) => (
          <div className="flex items-center gap-3">
            <Avatar className="size-9">
              <AvatarFallback className="bg-primary/10 text-xs font-semibold text-primary">
                {initials(row.original.full_name)}
              </AvatarFallback>
            </Avatar>
            <div>
              <p className="font-medium">{row.original.full_name}</p>
              <p className="text-xs text-muted-foreground">{row.original.email}</p>
            </div>
          </div>
        ),
      },
      {
        header: "Role",
        cell: ({ row }) => (
          <Badge variant="secondary">{ROLE_LABELS[row.original.role]}</Badge>
        ),
      },
      {
        header: "Franchise",
        cell: ({ row }) => row.original.franchise?.name ?? "—",
      },
      {
        header: "Status",
        cell: ({ row }) => <StatusBadge user={row.original} />,
      },
    ],
    [],
  );

  const { data: me } = useMe();
  // A delegated manager only administers a slice of roles — the backend filters the
  // list to match, so the role filter offers exactly that slice.
  const roleOptions = useMemo(() => {
    const slice = manageableRoles(me?.role);
    return slice
      .filter((r) => r in ROLE_LABELS)
      .map((value) => ({ value, label: ROLE_LABELS[value] }));
  }, [me?.role]);

  const filters = useMemo<TableFilter<User>[]>(() => [
    {
      id: "status",
      label: "Status",
      options: [
        { value: "active", label: "Active" },
        { value: "pending", label: "Pending" },
        { value: "deactivated", label: "Deactivated" },
      ],
      test: (u, v) =>
        v === "deactivated"
          ? !u.is_active
          : v === "pending"
            ? u.is_active && !u.is_verified
            : u.is_active && u.is_verified,
    },
    {
      id: "role",
      label: "Role",
      options: roleOptions,
      test: (u, v) => u.role === v,
    },
  ], [roleOptions]);

  return (
    <div>
      <PageHeader
        title="User Management"
        description={
          me?.role === "admin"
            ? "Create and manage platform users across roles and franchises."
            : "Create and manage the team you administer."
        }
        actions={
          <Button onClick={() => setOpen(true)}>
            <UserPlus className="size-4" /> New user
          </Button>
        }
      />
      <DataTable
        columns={columns}
        data={data?.items ?? []}
        isLoading={isLoading}
        searchAccessor={(u) => `${u.full_name} ${u.email}`}
        searchPlaceholder="Search by name or email"
        filters={filters}
        emptyText="No users yet."
        rowActions={(u) => <RowActions user={u} />}
      />
      <UserFormDialog open={open} onOpenChange={setOpen} />
    </div>
  );
}
