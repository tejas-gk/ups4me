"use client";

import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { useState } from "react";
import { toast } from "sonner";

import { AuthCard } from "@/components/features/auth/AuthCard";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { api } from "@/lib/api/endpoints";

export function SetPasswordForm({ mode }: { mode: "set" | "reset" }) {
  const router = useRouter();
  const token = useSearchParams().get("token") ?? "";
  const [pw, setPw] = useState("");
  const [confirm, setConfirm] = useState("");
  const [loading, setLoading] = useState(false);

  const isSet = mode === "set";

  if (!token) {
    return (
      <AuthCard title="Invalid link" description="This link is missing its token.">
        <Link href="/login" className="text-sm font-medium text-primary hover:underline">
          Back to sign in
        </Link>
      </AuthCard>
    );
  }

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (pw !== confirm) {
      toast.error("Passwords do not match");
      return;
    }
    if (pw.length < 8) {
      toast.error("Password must be at least 8 characters");
      return;
    }
    setLoading(true);
    try {
      if (isSet) {
        await api.auth.setPassword(token, pw);
        toast.success("Password set — you're all set!");
        router.replace("/");
        router.refresh();
      } else {
        await api.auth.reset(token, pw);
        toast.success("Password reset. Please sign in.");
        router.replace("/login");
      }
    } catch (err) {
      toast.error((err as Error).message || "This link is invalid or expired");
      setLoading(false);
    }
  }

  return (
    <AuthCard
      title={isSet ? "Set your password" : "Reset your password"}
      description={
        isSet
          ? "Choose a password to activate your account."
          : "Choose a new password for your account."
      }
    >
      <form onSubmit={onSubmit} className="space-y-4">
        <div className="space-y-2">
          <Label htmlFor="pw">New password</Label>
          <Input
            id="pw"
            type="password"
            autoComplete="new-password"
            required
            value={pw}
            onChange={(e) => setPw(e.target.value)}
          />
        </div>
        <div className="space-y-2">
          <Label htmlFor="confirm">Confirm password</Label>
          <Input
            id="confirm"
            type="password"
            autoComplete="new-password"
            required
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
          />
        </div>
        <Button type="submit" className="w-full" disabled={loading}>
          {loading ? "Saving…" : isSet ? "Activate account" : "Reset password"}
        </Button>
      </form>
    </AuthCard>
  );
}
