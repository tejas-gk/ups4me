"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";

export function ServiceChargeForm() {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: qk.serviceCharge, queryFn: api.admin.getServiceCharge });

  const [charge, setCharge] = useState<number>(500);

  useEffect(() => {
    if (data) setCharge(data.service_charge);
  }, [data]);

  const save = useMutation({
    mutationFn: () => api.admin.putServiceCharge({ service_charge: charge }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.serviceCharge });
      toast.success("Service charge saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    if (Number.isNaN(charge) || charge < 0) return toast.error("Enter a valid amount");
    save.mutate();
  }

  return (
    <Card className="shadow-card max-w-md">
      <CardHeader>
        <CardTitle className="text-base">Service charge</CardTitle>
      </CardHeader>
      <CardContent className="space-y-4">
        <div className="space-y-2">
          <Label>Normal service charge (₹)</Label>
          <Input
            type="number"
            min={0}
            step="1"
            value={Number.isNaN(charge) ? "" : charge}
            onChange={(e) => setCharge(Number(e.target.value))}
          />
          <p className="text-xs text-muted-foreground">
            The default labour charge for a service with no active warranty or AMC. Warranty and
            AMC-covered services are free of labour.
          </p>
        </div>
        <Button onClick={submit} disabled={save.isPending}>
          {save.isPending ? "Saving…" : "Save service charge"}
        </Button>
      </CardContent>
    </Card>
  );
}
