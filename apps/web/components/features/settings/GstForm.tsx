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

export function GstForm() {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: qk.gst, queryFn: api.admin.getGst });

  const [rate, setRate] = useState<number>(18);

  useEffect(() => {
    if (data) setRate(data.gst_rate);
  }, [data]);

  const save = useMutation({
    mutationFn: () => api.admin.putGst({ gst_rate: rate }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.gst });
      toast.success("GST rate saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    if (Number.isNaN(rate) || rate < 0 || rate > 100)
      return toast.error("GST rate must be between 0 and 100");
    save.mutate();
  }

  return (
    <Card className="shadow-card max-w-md">
      <CardHeader>
        <CardTitle className="text-base">GST rate</CardTitle>
      </CardHeader>
      <CardContent className="space-y-4">
        <div className="space-y-2">
          <Label>Company GST rate (%)</Label>
          <Input
            type="number"
            min={0}
            max={100}
            step="0.01"
            value={Number.isNaN(rate) ? "" : rate}
            onChange={(e) => setRate(Number(e.target.value))}
          />
          <p className="text-xs text-muted-foreground">
            Applied to every quotation and invoice line, and the conversion tax breakdown.
          </p>
        </div>
        <Button onClick={submit} disabled={save.isPending}>
          {save.isPending ? "Saving…" : "Save GST rate"}
        </Button>
      </CardContent>
    </Card>
  );
}
