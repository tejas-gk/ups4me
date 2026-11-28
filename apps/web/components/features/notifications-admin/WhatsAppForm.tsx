"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Switch } from "@/components/ui/switch";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";

export function WhatsAppForm() {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: qk.whatsapp, queryFn: api.admin.getWhatsapp });

  const [form, setForm] = useState({
    app_id: "",
    business_account_id: "",
    phone_number_id: "",
    verify_token: "",
    access_token: "",
    app_secret: "",
    is_active: false,
  });
  const [accessTokenSet, setAccessTokenSet] = useState(false);
  const [appSecretSet, setAppSecretSet] = useState(false);

  useEffect(() => {
    if (data) {
      setForm((f) => ({
        ...f,
        app_id: data.app_id ?? "",
        business_account_id: data.business_account_id ?? "",
        phone_number_id: data.phone_number_id ?? "",
        verify_token: data.verify_token ?? "",
        is_active: data.is_active,
        access_token: "",
        app_secret: "",
      }));
      setAccessTokenSet(data.access_token_set);
      setAppSecretSet(data.app_secret_set);
    }
  }, [data]);

  // When turning the connector ON, the send path needs at least a phone number ID
  // and an access token (either newly entered, or already stored).
  function validate(): string | null {
    if (!form.is_active) return null;
    if (!form.phone_number_id.trim()) return "Phone number ID is required to activate WhatsApp";
    if (!form.access_token.trim() && !accessTokenSet)
      return "Access token is required to activate WhatsApp";
    return null;
  }

  const save = useMutation({
    mutationFn: () => {
      const body: Record<string, unknown> = { ...form };
      if (!form.access_token) delete body.access_token; // keep existing
      if (!form.app_secret) delete body.app_secret; // keep existing
      return api.admin.putWhatsapp(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.whatsapp });
      toast.success("WhatsApp settings saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <Card className="shadow-card">
      <CardHeader>
        <CardTitle className="text-base">WhatsApp Business API</CardTitle>
      </CardHeader>
      <CardContent className="space-y-4">
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label>Meta App ID</Label>
            <Input value={form.app_id} onChange={(e) => setForm({ ...form, app_id: e.target.value })} />
          </div>
          <div className="space-y-2">
            <Label>WhatsApp Business Account ID</Label>
            <Input
              value={form.business_account_id}
              onChange={(e) => setForm({ ...form, business_account_id: e.target.value })}
            />
          </div>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label>Phone number ID</Label>
            <Input
              value={form.phone_number_id}
              onChange={(e) => setForm({ ...form, phone_number_id: e.target.value })}
            />
          </div>
          <div className="space-y-2">
            <Label>Webhook verify token</Label>
            <Input
              value={form.verify_token}
              onChange={(e) => setForm({ ...form, verify_token: e.target.value })}
            />
          </div>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label>
              Access token{" "}
              {accessTokenSet && (
                <span className="text-xs text-muted-foreground">(set — leave blank to keep)</span>
              )}
            </Label>
            <Input
              type="password"
              value={form.access_token}
              onChange={(e) => setForm({ ...form, access_token: e.target.value })}
              placeholder={accessTokenSet ? "•••• set" : ""}
            />
          </div>
          <div className="space-y-2">
            <Label>
              App secret{" "}
              {appSecretSet && (
                <span className="text-xs text-muted-foreground">(set — leave blank to keep)</span>
              )}
            </Label>
            <Input
              type="password"
              value={form.app_secret}
              onChange={(e) => setForm({ ...form, app_secret: e.target.value })}
              placeholder={appSecretSet ? "•••• set" : ""}
            />
          </div>
        </div>
        <div className="flex flex-wrap gap-6 pt-1">
          <label className="flex items-center gap-2 text-sm">
            <Switch checked={form.is_active} onCheckedChange={(v) => setForm({ ...form, is_active: v })} />
            Active
          </label>
        </div>
        <div className="flex gap-2 pt-2">
          <Button onClick={() => { const err = validate(); if (err) return toast.error(err); save.mutate(); }} disabled={save.isPending}>
            {save.isPending ? "Saving…" : "Save settings"}
          </Button>
        </div>
      </CardContent>
    </Card>
  );
}
