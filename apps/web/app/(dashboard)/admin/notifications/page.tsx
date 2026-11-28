"use client";

import { FileText, Mail, MessageCircle, Split } from "lucide-react";

import { PageHeader } from "@/components/common/PageHeader";
import { EventsConfigManager } from "@/components/features/notifications-admin/EventsConfigManager";
import { RoutingManager } from "@/components/features/notifications-admin/RoutingManager";
import { SmtpForm } from "@/components/features/notifications-admin/SmtpForm";
import { WhatsAppForm } from "@/components/features/notifications-admin/WhatsAppForm";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";

export default function AdminNotificationsPage() {
  return (
    <div>
      <PageHeader
        title="Notification Service"
        description="Configure email delivery and route events to channels and roles."
      />
      <Tabs defaultValue="routing" className="max-w-3xl">
        <TabsList>
          <TabsTrigger value="routing">
            <Split /> Routing
          </TabsTrigger>
          <TabsTrigger value="smtp">
            <Mail /> Email (SMTP)
          </TabsTrigger>
          <TabsTrigger value="whatsapp">
            <MessageCircle /> WhatsApp
          </TabsTrigger>
          <TabsTrigger value="events">
            <FileText /> Events Config
          </TabsTrigger>
        </TabsList>
        <TabsContent value="routing" className="mt-6">
          <RoutingManager />
        </TabsContent>
        <TabsContent value="smtp" className="mt-6">
          <SmtpForm />
        </TabsContent>
        <TabsContent value="whatsapp" className="mt-6">
          <WhatsAppForm />
        </TabsContent>
        <TabsContent value="events" className="mt-6">
          <EventsConfigManager />
        </TabsContent>
      </Tabs>
    </div>
  );
}
