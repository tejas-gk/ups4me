"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Pencil, Plus, RotateCcw, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Checkbox } from "@/components/ui/checkbox";
import {
  Dialog,
  DialogContent,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Switch } from "@/components/ui/switch";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import {
  ROLE_LABELS,
  type NotificationEvent,
  type Role,
  type RoutingRule,
} from "@/lib/types";

const CONNECTOR_LABELS: Record<string, string> = {
  email: "Email",
  in_app: "In-app",
  whatsapp: "WhatsApp",
};

const ALL_CHANNELS = ["in_app", "email", "whatsapp"] as const;

function ChannelCheckboxes({
  value,
  onChange,
}: {
  value: string[];
  onChange: (v: string[]) => void;
}) {
  const toggle = (c: string) =>
    onChange(value.includes(c) ? value.filter((x) => x !== c) : [...value, c]);
  return (
    <div className="flex flex-wrap gap-4">
      {ALL_CHANNELS.map((c) => (
        <label key={c} className="flex items-center gap-2 text-sm">
          <Checkbox checked={value.includes(c)} onCheckedChange={() => toggle(c)} />
          {CONNECTOR_LABELS[c]}
        </label>
      ))}
    </div>
  );
}

/** Shared create/edit dialog for a routing rule (internal or consumer scope). */
function RuleDialog({
  scope,
  events,
  rule,
  trigger,
}: {
  scope: "internal" | "consumer";
  events: NotificationEvent[];
  rule?: RoutingRule;
  trigger: React.ReactNode;
}) {
  const qc = useQueryClient();
  const isEdit = !!rule;
  const [open, setOpen] = useState(false);

  const defaultChannels = scope === "consumer" ? ["whatsapp", "email"] : ["in_app"];
  const defaultTarget = scope === "consumer" ? "customer" : "role";

  const [eventKey, setEventKey] = useState(rule?.event_key ?? "");
  const [channels, setChannels] = useState<string[]>(rule?.channels ?? defaultChannels);
  const [targetType, setTargetType] = useState<string>(rule?.target_type ?? defaultTarget);
  const [targetRole, setTargetRole] = useState<Role>((rule?.target_role as Role) ?? "admin");
  const [targetUserId, setTargetUserId] = useState<string>(rule?.target_user_id ?? "");

  // Re-seed the form each time the dialog opens (fresh add, or prefilled edit).
  useEffect(() => {
    if (!open) return;
    setEventKey(rule?.event_key ?? "");
    setChannels(rule?.channels ?? defaultChannels);
    setTargetType(rule?.target_type ?? defaultTarget);
    setTargetRole((rule?.target_role as Role) ?? "admin");
    setTargetUserId(rule?.target_user_id ?? "");
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open]);

  const options = events.filter((e) =>
    scope === "consumer" ? e.scope === "consumer" : e.scope !== "consumer",
  );

  const { data: users } = useQuery({
    queryKey: qk.users({ page_size: 200, is_active: true }),
    queryFn: () => api.users.list({ page_size: 200, is_active: true }),
    enabled: scope === "internal",
  });

  const buildBody = () => ({
    event_key: eventKey,
    channels,
    target_type: targetType,
    target_role: targetType === "role" ? targetRole : null,
    target_user_id: targetType === "user" ? targetUserId || null : null,
    is_enabled: rule?.is_enabled ?? true,
  });

  const mut = useMutation({
    mutationFn: () =>
      isEdit ? api.admin.updateRoute(rule!.id, buildBody()) : api.admin.createRoute(buildBody()),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.routes });
      toast.success(isEdit ? "Routing rule updated" : "Routing rule added");
      setOpen(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const submit = () => {
    if (!eventKey) return toast.error("Select an event");
    if (channels.length === 0) return toast.error("Select at least one channel");
    if (targetType === "user" && !targetUserId) return toast.error("Select a user");
    mut.mutate();
  };

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>{trigger}</DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{isEdit ? "Edit routing rule" : "Add routing rule"}</DialogTitle>
        </DialogHeader>
        <div className="grid gap-4 py-2">
          <div className="space-y-2">
            <Label>Event</Label>
            <Select value={eventKey} onValueChange={(v) => setEventKey(v ?? "")}>
              <SelectTrigger>
                <SelectValue placeholder="Select event" />
              </SelectTrigger>
              <SelectContent>
                {options.map((e) => (
                  <SelectItem key={e.key} value={e.key}>
                    {e.title} <span className="text-muted-foreground">({e.source_module})</span>
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div className="space-y-2">
            <Label>Channels</Label>
            <ChannelCheckboxes value={channels} onChange={setChannels} />
          </div>
          {scope === "consumer" ? (
            <p className="text-xs text-muted-foreground">
              Consumer events are delivered to the customer on the order/contract.
            </p>
          ) : (
            <div className="grid grid-cols-2 gap-4">
              <div className="space-y-2">
                <Label>Target</Label>
                <Select value={targetType} onValueChange={(v) => setTargetType(v ?? "role")}>
                  <SelectTrigger>
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    <SelectItem value="role">Role</SelectItem>
                    <SelectItem value="all">Everyone</SelectItem>
                    <SelectItem value="user">Specific user</SelectItem>
                  </SelectContent>
                </Select>
              </div>
              {targetType === "role" && (
                <div className="space-y-2">
                  <Label>Role</Label>
                  <Select value={targetRole} onValueChange={(v) => v && setTargetRole(v as Role)}>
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
                </div>
              )}
              {targetType === "user" && (
                <div className="space-y-2">
                  <Label>User</Label>
                  <Select value={targetUserId} onValueChange={(v) => setTargetUserId(v ?? "")}>
                    <SelectTrigger>
                      <SelectValue placeholder="Select user" />
                    </SelectTrigger>
                    <SelectContent>
                      {(users?.items ?? []).map((u) => (
                        <SelectItem key={u.id} value={u.id}>
                          {u.full_name}{" "}
                          <span className="text-muted-foreground">({u.email})</span>
                        </SelectItem>
                      ))}
                    </SelectContent>
                  </Select>
                </div>
              )}
            </div>
          )}
        </div>
        <DialogFooter>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : isEdit ? "Save changes" : "Add rule"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

export function RoutingManager() {
  const qc = useQueryClient();
  const [confirmReset, setConfirmReset] = useState<"internal" | "consumer" | null>(null);
  const { data: routes } = useQuery({ queryKey: qk.routes, queryFn: api.admin.routes });
  const { data: events } = useQuery({ queryKey: qk.events, queryFn: api.admin.events });

  const eventTitle = (key: string) => events?.find((e) => e.key === key)?.title ?? key;
  const eventScope = new Map((events ?? []).map((e) => [e.key, e.scope]));

  const internalRoutes = (routes ?? []).filter((r) => eventScope.get(r.event_key) !== "consumer");
  const consumerRoutes = (routes ?? []).filter((r) => eventScope.get(r.event_key) === "consumer");

  const restore = useMutation({
    mutationFn: (scope: "internal" | "consumer") =>
      scope === "consumer" ? api.admin.restoreConsumerRoutes() : api.admin.restoreRoutes(),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.routes });
      toast.success("Routing reset to defaults");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const toggle = useMutation({
    mutationFn: ({ id, body }: { id: string; body: Record<string, unknown> }) =>
      api.admin.updateRoute(id, body),
    onSuccess: () => qc.invalidateQueries({ queryKey: qk.routes }),
    onError: (e) => toast.error((e as Error).message),
  });
  const del = useMutation({
    mutationFn: (id: string) => api.admin.deleteRoute(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.routes });
      toast.success("Rule removed");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const targetLabel = (r: RoutingRule) => {
    switch (r.target_type) {
      case "all":
        return "Everyone";
      case "role":
        return ROLE_LABELS[r.target_role as Role] ?? r.target_role;
      case "customer":
        return "Customer";
      default:
        return "Specific user";
    }
  };

  const renderList = (list: RoutingRule[], scope: "internal" | "consumer") =>
    list.length === 0 ? (
      <p className="py-8 text-center text-sm text-muted-foreground">
        No routing rules yet. Restore defaults or add one to control where notifications go.
      </p>
    ) : (
      <ul className="divide-y">
        {list.map((r) => (
          <li key={r.id} className="flex items-center gap-3 py-3">
            <div className="min-w-0 flex-1">
              <p className="font-medium">{eventTitle(r.event_key)}</p>
              <p className="text-xs text-muted-foreground">{targetLabel(r)}</p>
            </div>
            <div className="flex flex-wrap justify-end gap-1">
              {r.channels.map((c) => (
                <Badge key={c} variant="secondary">
                  {CONNECTOR_LABELS[c] ?? c}
                </Badge>
              ))}
            </div>
            <Switch
              checked={r.is_enabled}
              disabled={toggle.isPending}
              onCheckedChange={(v) =>
                toggle.mutate({
                  id: r.id,
                  body: {
                    event_key: r.event_key,
                    channels: r.channels,
                    target_type: r.target_type,
                    target_role: r.target_role,
                    target_user_id: r.target_user_id,
                    is_enabled: v,
                  },
                })
              }
            />
            <RuleDialog
              scope={scope}
              events={events ?? []}
              rule={r}
              trigger={
                <Button variant="ghost" size="icon" className="size-8">
                  <Pencil className="size-4" />
                </Button>
              }
            />
            <Button variant="ghost" size="icon" className="size-8" onClick={() => del.mutate(r.id)} disabled={del.isPending}>
              <Trash2 className="size-4 text-destructive" />
            </Button>
          </li>
        ))}
      </ul>
    );

  return (
    <>
      <Card className="shadow-card">
        <CardHeader>
          <CardTitle className="text-base">Routing matrix</CardTitle>
        </CardHeader>
        <CardContent>
          <Tabs defaultValue="internal">
            <TabsList>
              <TabsTrigger value="internal">Internal</TabsTrigger>
              <TabsTrigger value="consumer">Consumer</TabsTrigger>
            </TabsList>
            <TabsContent value="internal" className="mt-4">
              <div className="mb-2 flex items-center justify-end gap-2">
                <Button
                  variant="outline"
                  onClick={() => setConfirmReset("internal")}
                  disabled={restore.isPending}
                >
                  <RotateCcw className="size-4" /> Restore defaults
                </Button>
                <RuleDialog
                  scope="internal"
                  events={events ?? []}
                  trigger={
                    <Button>
                      <Plus className="size-4" /> Add rule
                    </Button>
                  }
                />
              </div>
              {renderList(internalRoutes, "internal")}
            </TabsContent>
            <TabsContent value="consumer" className="mt-4">
              <div className="mb-2 flex items-center justify-end gap-2">
                <Button
                  variant="outline"
                  onClick={() => setConfirmReset("consumer")}
                  disabled={restore.isPending}
                >
                  <RotateCcw className="size-4" /> Restore defaults
                </Button>
                <RuleDialog
                  scope="consumer"
                  events={events ?? []}
                  trigger={
                    <Button>
                      <Plus className="size-4" /> Add rule
                    </Button>
                  }
                />
              </div>
              {renderList(consumerRoutes, "consumer")}
            </TabsContent>
          </Tabs>
        </CardContent>
      </Card>
      <ConfirmDialog
        open={confirmReset !== null}
        onOpenChange={(v) => !v && setConfirmReset(null)}
        title="Restore defaults"
        description={
          confirmReset === "consumer"
            ? "Reset the consumer notification routing to the default configuration? Any custom consumer rules will be replaced."
            : "Reset the internal notification routing to the default configuration? Any custom rules will be replaced."
        }
        confirmLabel="Restore defaults"
        onConfirm={() => {
          if (confirmReset) restore.mutate(confirmReset);
        }}
      />
    </>
  );
}
