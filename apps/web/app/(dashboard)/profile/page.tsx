import { Suspense } from "react";

import { PageHeader } from "@/components/common/PageHeader";
import { ProfileTabs } from "@/components/features/profile/ProfileTabs";

export default function ProfilePage() {
  return (
    <div>
      <PageHeader title="Profile & Settings" description="Manage your account, security and appearance." />
      <Suspense>
        <ProfileTabs />
      </Suspense>
    </div>
  );
}
