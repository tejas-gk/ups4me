"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Switch } from "@/components/ui/switch";
import * as valid from "@/lib/validation";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";

export function SmtpForm() {
  const qc = useQueryClient();
  const { data: me } = useMe();
  const { data } = useQuery({ queryKey: qk.smtp, queryFn: api.admin.getSmtp });

  const [form, setForm] = useState({
    host: "",
    port: 587,
    username: "",
    password: "",
    from_email: "",
    from_name: "UPS4ME",
    start_tls: true,
    use_tls: false,
    is_active: true,
  });
  const [passwordSet, setPasswordSet] = useState(false);

  useEffect(() => {
    if (data) {
      setForm((f) => ({
        ...f,
        host: data.host ?? "",
        port: data.port ?? 587,
        username: data.username ?? "",
        from_email: data.from_email ?? "",
        from_name: data.from_name ?? "UPS4ME",
        start_tls: data.start_tls,
        use_tls: data.use_tls,
        is_active: data.is_active,
        password: "",
      }));
      setPasswordSet(data.password_set);
    }
  }, [data]);

  function validate(): string | null {
    if (!form.host.trim()) return "SMTP host is required";
    if (!Number.isInteger(form.port) || form.port < 1 || form.port > 65535)
      return "Port must be between 1 and 65535";
    const emailErr = valid.email(form.from_email, { required: true });
    if (emailErr) return `From email: ${emailErr.replace(/^Email:?\s*/i, "")}`;
    return null;
  }

  const save = useMutation({
    mutationFn: () => {
      const body: Record<string, unknown> = { ...form };
      if (!form.password) delete body.password; // keep existing
      return api.admin.putSmtp(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.smtp });
      toast.success("SMTP settings saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const test = useMutation({
    mutationFn: () => api.admin.testSmtp(me?.email ?? ""),
    onSuccess: (r) => toast.success(r.message),
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <Card className="shadow-card">
      <CardHeader>
        <CardTitle className="text-base">SMTP configuration</CardTitle>
      </CardHeader>
      <CardContent className="space-y-4">
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label>Host</Label>
            <Input value={form.host} onChange={(e) => setForm({ ...form, host: e.target.value })} placeholder="smtp.provider.com" />
          </div>
          <div className="space-y-2">
            <Label>Port</Label>
            <Input
              type="number"
              value={form.port}
              onChange={(e) => setForm({ ...form, port: Number(e.target.value) })}
            />
          </div>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label>Username</Label>
            <Input value={form.username} onChange={(e) => setForm({ ...form, username: e.target.value })} />
          </div>
          <div className="space-y-2">
            <Label>Password {passwordSet && <span className="text-xs text-muted-foreground">(set — leave blank to keep)</span>}</Label>
            <Input
              type="password"
              value={form.password}
              onChange={(e) => setForm({ ...form, password: e.target.value })}
              placeholder={passwordSet ? "••••••••" : ""}
            />
          </div>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label>From email</Label>
            <Input value={form.from_email} onChange={(e) => setForm({ ...form, from_email: e.target.value })} placeholder="no-reply@company.com" />
          </div>
          <div className="space-y-2">
            <Label>From name</Label>
            <Input value={form.from_name} onChange={(e) => setForm({ ...form, from_name: e.target.value })} />
          </div>
        </div>
        <div className="flex flex-wrap gap-6 pt-1">
          <label className="flex items-center gap-2 text-sm">
            <Switch
              checked={form.start_tls}
              onCheckedChange={(v) => setForm({ ...form, start_tls: v, use_tls: v ? false : form.use_tls })}
            />
            STARTTLS (port 587)
          </label>
          <label className="flex items-center gap-2 text-sm">
            <Switch
              checked={form.use_tls}
              onCheckedChange={(v) => setForm({ ...form, use_tls: v, start_tls: v ? false : form.start_tls })}
            />
            SSL/TLS (port 465)
          </label>
          <label className="flex items-center gap-2 text-sm">
            <Switch checked={form.is_active} onCheckedChange={(v) => setForm({ ...form, is_active: v })} />
            Active
          </label>
        </div>
        <div className="flex gap-2 pt-2">
          <Button onClick={() => { const err = validate(); if (err) return toast.error(err); save.mutate(); }} disabled={save.isPending}>
            {save.isPending ? "Saving…" : "Save settings"}
          </Button>
          <Button variant="outline" onClick={() => test.mutate()} disabled={test.isPending}>
            {test.isPending ? "Sending…" : `Send test to me`}
          </Button>
        </div>
      </CardContent>
    </Card>
  );
}
