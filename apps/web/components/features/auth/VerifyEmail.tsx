"use client";

import Link from "next/link";
import { useSearchParams } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { CheckCircle2, XCircle, Loader2 } from "lucide-react";

import { AuthCard } from "@/components/features/auth/AuthCard";
import { buttonVariants } from "@/components/ui/button";
import { api } from "@/lib/api/endpoints";
import { cn } from "@/lib/utils";

export function VerifyEmail() {
  const token = useSearchParams().get("token") ?? "";
  const [state, setState] = useState<"loading" | "ok" | "error">("loading");
  const ran = useRef(false);

  useEffect(() => {
    if (ran.current) return;
    ran.current = true;
    if (!token) {
      setState("error");
      return;
    }
    api.auth
      .verifyEmail(token)
      .then(() => setState("ok"))
      .catch(() => setState("error"));
  }, [token]);

  return (
    <AuthCard
      title="Email verification"
      description={
        state === "loading"
          ? "Verifying your email…"
          : state === "ok"
            ? "You're verified!"
            : "We couldn't verify this link."
      }
    >
      <div className="flex flex-col items-center gap-4 py-2 text-center">
        {state === "loading" && <Loader2 className="size-10 animate-spin text-muted-foreground" />}
        {state === "ok" && <CheckCircle2 className="size-10 text-emerald-500" />}
        {state === "error" && <XCircle className="size-10 text-destructive" />}
        <p className="text-sm text-muted-foreground">
          {state === "ok"
            ? "Your email has been verified. You can now sign in."
            : state === "error"
              ? "This verification link is invalid or has expired."
              : ""}
        </p>
        {state !== "loading" && (
          <Link href="/login" className={cn(buttonVariants(), "w-full")}>
            Continue to sign in
          </Link>
        )}
      </div>
    </AuthCard>
  );
}
