import { Suspense } from "react";

import { SetPasswordForm } from "@/components/features/auth/SetPasswordForm";

export default function ResetPasswordPage() {
  return (
    <Suspense>
      <SetPasswordForm mode="reset" />
    </Suspense>
  );
}
