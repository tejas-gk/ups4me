"use client";

import { useMutation, useQueryClient } from "@tanstack/react-query";
import { Check, Palette, ShieldCheck, UserRound } from "lucide-react";
import { useTheme } from "next-themes";
import { useSearchParams } from "next/navigation";
import { useState } from "react";
import { toast } from "sonner";

import { Avatar, AvatarFallback, AvatarImage } from "@/components/ui/avatar";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { PhoneInput } from "@/components/ui/phone-input";
import * as valid from "@/lib/validation";
import { Label } from "@/components/ui/label";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { ACCENT_PRESETS, applyAccent } from "@/lib/theme/accent";
import { ROLE_LABELS } from "@/lib/types";
import { initials } from "@/lib/ui";
import { cn } from "@/lib/utils";

export function ProfileTabs() {
  const { data: me } = useMe();
  const tab = useSearchParams().get("tab") ?? "profile";

  if (!me) return null;

  return (
    <Tabs defaultValue={tab} className="max-w-3xl">
      <TabsList>
        <TabsTrigger value="profile">
          <UserRound /> Profile
        </TabsTrigger>
        <TabsTrigger value="security">
          <ShieldCheck /> Security
        </TabsTrigger>
        <TabsTrigger value="appearance">
          <Palette /> Appearance
        </TabsTrigger>
      </TabsList>

      <TabsContent value="profile" className="mt-6">
        <ProfileForm />
      </TabsContent>
      <TabsContent value="security" className="mt-6">
        <SecurityForm />
      </TabsContent>
      <TabsContent value="appearance" className="mt-6">
        <AppearanceForm />
      </TabsContent>
    </Tabs>
  );
}

function ProfileForm() {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const [fullName, setFullName] = useState(me?.full_name ?? "");
  const [phone, setPhone] = useState(me?.phone ?? "");

  const mut = useMutation({
    mutationFn: () => api.me.update({ full_name: fullName, phone: phone || null }),
    onSuccess: (u) => {
      qc.setQueryData(qk.me, u);
      toast.success("Profile updated");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  if (!me) return null;
  return (
    <Card className="shadow-card">
      <CardHeader>
        <CardTitle className="text-base">Personal details</CardTitle>
      </CardHeader>
      <CardContent className="space-y-6">
        <div className="flex items-center gap-4">
          <Avatar className="size-16">
            {me.avatar_url && <AvatarImage src={me.avatar_url} />}
            <AvatarFallback className="bg-primary/10 text-xl font-semibold text-primary">
              {initials(me.full_name)}
            </AvatarFallback>
          </Avatar>
          <div>
            <p className="font-semibold">{me.email}</p>
            <p className="text-sm text-muted-foreground">
              {ROLE_LABELS[me.role]}
              {me.franchise ? ` · ${me.franchise.name}` : " · Head Office"}
            </p>
          </div>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label htmlFor="full_name">Full name</Label>
            <Input id="full_name" value={fullName} onChange={(e) => setFullName(e.target.value)} />
          </div>
          <div className="space-y-2">
            <Label htmlFor="phone">Phone</Label>
            <PhoneInput id="phone" value={phone} onValueChange={setPhone} placeholder="Optional" />
          </div>
        </div>
        <Button onClick={() => mut.mutate()} disabled={mut.isPending}>
          {mut.isPending ? "Saving…" : "Save changes"}
        </Button>
      </CardContent>
    </Card>
  );
}

function SecurityForm() {
  const [cur, setCur] = useState("");
  const [next, setNext] = useState("");
  const [confirm, setConfirm] = useState("");
  const [newEmail, setNewEmail] = useState("");
  const [emailPw, setEmailPw] = useState("");

  const pwMut = useMutation({
    mutationFn: () => api.me.changePassword(cur, next),
    onSuccess: (r) => {
      toast.success(r.message);
      setCur("");
      setNext("");
      setConfirm("");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const emailMut = useMutation({
    mutationFn: () => api.me.changeEmail(newEmail, emailPw),
    onSuccess: (r) => {
      toast.success(r.message);
      setNewEmail("");
      setEmailPw("");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <div className="space-y-6">
      <Card className="shadow-card">
        <CardHeader>
          <CardTitle className="text-base">Change password</CardTitle>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="space-y-2">
            <Label>Current password</Label>
            <Input type="password" value={cur} onChange={(e) => setCur(e.target.value)} />
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>New password</Label>
              <Input type="password" value={next} onChange={(e) => setNext(e.target.value)} />
            </div>
            <div className="space-y-2">
              <Label>Confirm new password</Label>
              <Input type="password" value={confirm} onChange={(e) => setConfirm(e.target.value)} />
            </div>
          </div>
          <Button
            onClick={() => {
              if (next !== confirm) return toast.error("Passwords do not match");
              if (next.length < 8) return toast.error("Password must be at least 8 characters");
              pwMut.mutate();
            }}
            disabled={pwMut.isPending}
          >
            {pwMut.isPending ? "Updating…" : "Update password"}
          </Button>
        </CardContent>
      </Card>

      <Card className="shadow-card">
        <CardHeader>
          <CardTitle className="text-base">Change email</CardTitle>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>New email</Label>
              <Input type="email" value={newEmail} onChange={(e) => setNewEmail(e.target.value)} />
            </div>
            <div className="space-y-2">
              <Label>Current password</Label>
              <Input type="password" value={emailPw} onChange={(e) => setEmailPw(e.target.value)} />
            </div>
          </div>
          <p className="text-xs text-muted-foreground">
            You&apos;ll need to verify the new address before it becomes active.
          </p>
          <Button
            variant="outline"
            onClick={() => {
              const err = valid.email(newEmail, { required: true });
              if (err) return toast.error(err);
              if (!emailPw) return toast.error("Enter your current password");
              emailMut.mutate();
            }}
            disabled={emailMut.isPending}
          >
            {emailMut.isPending ? "Updating…" : "Update email"}
          </Button>
        </CardContent>
      </Card>
    </div>
  );
}

function AppearanceForm() {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const { theme, setTheme } = useTheme();
  const [accent, setAccent] = useState(me?.accent_color ?? "#7A5AF8");

  const mut = useMutation({
    mutationFn: (patch: { accent_color?: string; theme?: "light" | "dark" | "system" }) =>
      api.me.update(patch),
    onSuccess: (u) => {
      qc.setQueryData(qk.me, u);
      toast.success("Appearance updated");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function pickAccent(hex: string) {
    setAccent(hex);
    applyAccent(hex);
    mut.mutate({ accent_color: hex });
  }

  function pickTheme(t: string) {
    setTheme(t);
    mut.mutate({ theme: t as "light" | "dark" | "system" });
  }

  if (!me) return null;
  return (
    <div className="space-y-6">
      <Card className="shadow-card">
        <CardHeader>
          <CardTitle className="text-base">Theme</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="flex gap-3">
            {["light", "dark", "system"].map((t) => (
              <button
                key={t}
                onClick={() => pickTheme(t)}
                className={cn(
                  "flex-1 rounded-xl border-2 px-4 py-3 text-sm font-medium capitalize transition-colors",
                  theme === t ? "border-primary bg-primary/5" : "border-border hover:bg-accent/50",
                )}
              >
                {t}
              </button>
            ))}
          </div>
        </CardContent>
      </Card>

      <Card className="shadow-card">
        <CardHeader>
          <CardTitle className="text-base">Accent color</CardTitle>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="flex flex-wrap gap-3">
            {ACCENT_PRESETS.map((p) => (
              <button
                key={p.value}
                aria-label={p.name}
                onClick={() => pickAccent(p.value)}
                className="grid size-10 place-items-center rounded-full ring-2 ring-offset-2 ring-offset-background transition"
                style={{ background: p.value, boxShadow: accent === p.value ? "0 0 0 2px var(--background), 0 0 0 4px " + p.value : "none" }}
              >
                {accent === p.value && <Check className="size-4 text-white" />}
              </button>
            ))}
          </div>
          <div className="flex items-center gap-3">
            <Label htmlFor="custom-accent" className="text-sm">
              Custom
            </Label>
            <input
              id="custom-accent"
              type="color"
              value={accent}
              onChange={(e) => pickAccent(e.target.value)}
              className="h-9 w-14 cursor-pointer rounded-md border border-border bg-transparent"
            />
            <span className="text-sm text-muted-foreground">{accent}</span>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
