import { Suspense } from "react";

import { SetPasswordForm } from "@/components/features/auth/SetPasswordForm";

export default function SetPasswordPage() {
  return (
    <Suspense>
      <SetPasswordForm mode="set" />
    </Suspense>
  );
}
