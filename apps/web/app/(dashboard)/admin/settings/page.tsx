"use client";

import { PageHeader } from "@/components/common/PageHeader";
import { GstForm } from "@/components/features/settings/GstForm";
import { ServiceChargeForm } from "@/components/features/settings/ServiceChargeForm";

export default function AdminSettingsPage() {
  return (
    <div>
      <PageHeader
        title="Settings"
        description="Company-wide configuration applied across quotations, invoices and orders."
      />
      <div className="grid gap-6 md:grid-cols-2">
        <GstForm />
        <ServiceChargeForm />
      </div>
    </div>
  );
}
