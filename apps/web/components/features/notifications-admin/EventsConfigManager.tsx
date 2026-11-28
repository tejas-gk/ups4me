"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { ArrowDown, ArrowUp, Plus, RotateCcw, Save, X } from "lucide-react";
import { useRef, useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Switch } from "@/components/ui/switch";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Textarea } from "@/components/ui/textarea";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import type { NotificationEvent, Template } from "@/lib/types";

const CHANNEL_LABELS: Record<string, string> = {
  in_app: "In-app message",
  email: "Email",
  whatsapp: "WhatsApp",
};

// The dispatcher injects these for every event, on top of the event's own params.
const COMPUTED_PARAMS = ["customer_name", "franchise_name", "link"];

function paramNames(event: NotificationEvent): string[] {
  const names = event.params.map((p) => p.name);
  for (const c of COMPUTED_PARAMS) if (!names.includes(c)) names.push(c);
  return names;
}

/** Insert `token` at the caret of a (blurred) input/textarea, keeping the caret sane. */
function insertAtCaret(
  el: HTMLInputElement | HTMLTextAreaElement,
  token: string,
  current: string,
  set: (v: string) => void,
) {
  const start = el.selectionStart ?? current.length;
  const end = el.selectionEnd ?? start;
  set(current.slice(0, start) + token + current.slice(end));
  requestAnimationFrame(() => {
    el.focus();
    const pos = start + token.length;
    try {
      el.setSelectionRange(pos, pos);
    } catch {
      /* selection APIs unavailable — noop */
    }
  });
}

function ParamChips({ names, onInsert }: { names: string[]; onInsert: (n: string) => void }) {
  if (names.length === 0) return null;
  return (
    <div className="space-y-1">
      <p className="text-xs text-muted-foreground">Insert a placeholder:</p>
      <div className="flex flex-wrap gap-1">
        {names.map((n) => (
          <button
            key={n}
            type="button"
            onClick={() => onInsert(n)}
            className="inline-flex items-center rounded-full border border-border px-2 py-0.5 font-mono text-xs text-foreground transition-colors hover:bg-muted"
          >
            {`{{${n}}}`}
          </button>
        ))}
      </div>
    </div>
  );
}

/** Local "Restore to default" control shared by every editor. */
function RestoreDefaultButton({ eventKey, connector }: { eventKey: string; connector: string }) {
  const qc = useQueryClient();
  const [confirm, setConfirm] = useState(false);
  const mut = useMutation({
    mutationFn: () => api.admin.restoreTemplate(eventKey, connector),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.templates });
      toast.success("Restored to default");
    },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <>
      <Button variant="ghost" size="sm" onClick={() => setConfirm(true)} disabled={mut.isPending}>
        <RotateCcw className="size-4" /> Restore to default
      </Button>
      <ConfirmDialog
        open={confirm}
        onOpenChange={setConfirm}
        title="Restore to default"
        description="Reset this message to its default? Your customisations for this channel will be lost."
        confirmLabel="Restore"
        onConfirm={async () => {
          await mut.mutateAsync();
        }}
      />
    </>
  );
}

function useSaveTemplate() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ template, body }: { template?: Template; body: Record<string, unknown> }) =>
      template ? api.admin.updateTemplate(template.id, body) : api.admin.createTemplate(body),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.templates });
      toast.success("Template saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });
}

/** in_app (body only) + email (subject + HTML body) editor. */
function TextTemplateEditor({
  event,
  connector,
  template,
  withSubject,
  bodyLabel,
  bodyPlaceholder,
}: {
  event: NotificationEvent;
  connector: "in_app" | "email";
  template?: Template;
  withSubject: boolean;
  bodyLabel: string;
  bodyPlaceholder: string;
}) {
  const save = useSaveTemplate();
  const [subject, setSubject] = useState(template?.subject ?? "");
  const [body, setBody] = useState(template?.body_template ?? "");
  const focused = useRef<{ el: HTMLInputElement | HTMLTextAreaElement; field: "subject" | "body" } | null>(
    null,
  );

  const insert = (name: string) => {
    const token = `{{${name}}}`;
    const f = focused.current;
    if (withSubject && f?.field === "subject") insertAtCaret(f.el, token, subject, setSubject);
    else if (f?.field === "body") insertAtCaret(f.el, token, body, setBody);
    else setBody(body + token);
  };

  const onSave = () =>
    save.mutate({
      template,
      body: {
        event_key: event.key,
        connector,
        locale: template?.locale ?? "en",
        subject: withSubject ? subject || null : null,
        body_template: body,
        meta: null,
        is_active: true,
      },
    });

  return (
    <div className="space-y-3">
      {withSubject && (
        <div className="space-y-2">
          <Label>Subject</Label>
          <Input
            value={subject}
            onChange={(e) => setSubject(e.target.value)}
            onFocus={(e) => (focused.current = { el: e.currentTarget, field: "subject" })}
            placeholder="Subject line…"
          />
        </div>
      )}
      <div className="space-y-2">
        <Label>{bodyLabel}</Label>
        <Textarea
          value={body}
          onChange={(e) => setBody(e.target.value)}
          onFocus={(e) => (focused.current = { el: e.currentTarget, field: "body" })}
          placeholder={bodyPlaceholder}
          className="min-h-28 font-mono text-xs"
        />
      </div>
      <ParamChips names={paramNames(event)} onInsert={insert} />
      <div className="flex items-center justify-between">
        <RestoreDefaultButton eventKey={event.key} connector={connector} />
        <Button size="sm" onClick={onSave} disabled={save.isPending}>
          <Save className="size-4" /> {save.isPending ? "Saving…" : "Save"}
        </Button>
      </div>
    </div>
  );
}

/** WhatsApp editor: Meta template config (name/language/param order/doc link) + reference body. */
function WhatsAppEditor({ event, template }: { event: NotificationEvent; template?: Template }) {
  const save = useSaveTemplate();
  const meta = template?.meta ?? null;
  const suggestedName = `ups4me_${event.key.replaceAll(".", "_")}`;

  const [templateName, setTemplateName] = useState(meta?.template_name ?? suggestedName);
  const [language, setLanguage] = useState(meta?.language ?? "en");
  const [docLink, setDocLink] = useState(meta?.doc_link ?? !!event.document);
  const [paramOrder, setParamOrder] = useState<string[]>(meta?.param_order ?? ["customer_name"]);
  const [refBody, setRefBody] = useState(template?.body_template ?? "");
  const bodyEl = useRef<HTMLTextAreaElement | null>(null);

  const names = paramNames(event);

  const move = (i: number, dir: -1 | 1) => {
    const j = i + dir;
    if (j < 0 || j >= paramOrder.length) return;
    const next = [...paramOrder];
    [next[i], next[j]] = [next[j], next[i]];
    setParamOrder(next);
  };
  const removeAt = (i: number) => setParamOrder(paramOrder.filter((_, k) => k !== i));

  const insert = (name: string) => {
    const token = `{{${name}}}`;
    if (bodyEl.current) insertAtCaret(bodyEl.current, token, refBody, setRefBody);
    else setRefBody(refBody + token);
  };

  const onSave = () =>
    save.mutate({
      template,
      body: {
        event_key: event.key,
        connector: "whatsapp",
        locale: template?.locale ?? "en",
        subject: null,
        body_template: refBody,
        meta: {
          template_name: templateName,
          language,
          param_order: paramOrder,
          doc_link: docLink,
        },
        is_active: true,
      },
    });

  return (
    <div className="space-y-3">
      <div className="grid gap-3 sm:grid-cols-2">
        <div className="space-y-2">
          <Label>Template name</Label>
          <Input
            value={templateName}
            onChange={(e) => setTemplateName(e.target.value)}
            placeholder={suggestedName}
            className="font-mono text-xs"
          />
        </div>
        <div className="space-y-2">
          <Label>Language</Label>
          <Input value={language} onChange={(e) => setLanguage(e.target.value)} placeholder="en" />
        </div>
      </div>

      <div className="space-y-2">
        <Label>
          Parameter order <span className="text-muted-foreground">(fills {"{{1}}"}, {"{{2}}"}…)</span>
        </Label>
        {paramOrder.length === 0 ? (
          <p className="text-xs text-muted-foreground">No parameters mapped.</p>
        ) : (
          <ul className="space-y-1">
            {paramOrder.map((p, i) => (
              <li key={`${p}-${i}`} className="flex items-center gap-2 text-sm">
                <Badge variant="outline" className="font-mono">{`{{${i + 1}}}`}</Badge>
                <span className="flex-1 font-mono text-xs">{p}</span>
                <Button
                  variant="ghost"
                  size="icon"
                  className="size-7"
                  disabled={i === 0}
                  onClick={() => move(i, -1)}
                >
                  <ArrowUp className="size-3.5" />
                </Button>
                <Button
                  variant="ghost"
                  size="icon"
                  className="size-7"
                  disabled={i === paramOrder.length - 1}
                  onClick={() => move(i, 1)}
                >
                  <ArrowDown className="size-3.5" />
                </Button>
                <Button variant="ghost" size="icon" className="size-7" onClick={() => removeAt(i)}>
                  <X className="size-3.5 text-destructive" />
                </Button>
              </li>
            ))}
          </ul>
        )}
        <div className="flex flex-wrap gap-1">
          {names.map((n) => (
            <Button
              key={n}
              type="button"
              size="sm"
              variant="outline"
              className="h-7 px-2 font-mono text-xs"
              onClick={() => setParamOrder([...paramOrder, n])}
            >
              <Plus className="size-3" /> {n}
            </Button>
          ))}
        </div>
      </div>

      <label className="flex items-center gap-2 text-sm">
        <Switch checked={docLink} onCheckedChange={setDocLink} />
        Attach a &quot;View document&quot; link button
      </label>

      <div className="space-y-2">
        <Label>Reference body</Label>
        <Textarea
          value={refBody}
          onChange={(e) => setRefBody(e.target.value)}
          onFocus={(e) => (bodyEl.current = e.currentTarget)}
          placeholder="Human-readable reference of the approved WhatsApp template…"
          className="min-h-24 font-mono text-xs"
        />
        <p className="text-xs text-muted-foreground">
          WhatsApp delivers the Meta-approved template above; this reference mirrors its wording.
        </p>
      </div>

      <ParamChips names={names} onInsert={insert} />
      <div className="flex items-center justify-between">
        <RestoreDefaultButton eventKey={event.key} connector="whatsapp" />
        <Button size="sm" onClick={onSave} disabled={save.isPending}>
          <Save className="size-4" /> {save.isPending ? "Saving…" : "Save"}
        </Button>
      </div>
    </div>
  );
}

function ChannelSection({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div className="rounded-xl border p-4">
      <p className="mb-3 text-sm font-medium">{title}</p>
      {children}
    </div>
  );
}

function EventCard({ event, templates }: { event: NotificationEvent; templates: Template[] }) {
  const find = (connector: string) =>
    templates.find((t) => t.event_key === event.key && t.connector === connector);
  const isConsumer = event.scope === "consumer";

  const inApp = find("in_app");
  const email = find("email");
  const whatsapp = find("whatsapp");

  return (
    <Card className="shadow-card">
      <CardHeader>
        <div className="flex flex-wrap items-center gap-2">
          <CardTitle className="text-base">{event.title}</CardTitle>
          <Badge variant="outline">{event.source_module}</Badge>
          {event.document && <Badge variant="secondary">doc: {event.document}</Badge>}
        </div>
        <p className="text-sm text-muted-foreground">{event.description}</p>
        <p className="font-mono text-xs text-muted-foreground">{event.key}</p>
      </CardHeader>
      <CardContent className="space-y-4">
        {isConsumer ? (
          <>
            <ChannelSection title={CHANNEL_LABELS.email}>
              <TextTemplateEditor
                key={`email-${email?.id ?? "new"}`}
                event={event}
                connector="email"
                template={email}
                withSubject
                bodyLabel="HTML body"
                bodyPlaceholder="<p>Dear {{customer_name}}, …</p>"
              />
            </ChannelSection>
            <ChannelSection title={CHANNEL_LABELS.whatsapp}>
              <WhatsAppEditor key={`wa-${whatsapp?.id ?? "new"}`} event={event} template={whatsapp} />
            </ChannelSection>
          </>
        ) : (
          <>
            <ChannelSection title={CHANNEL_LABELS.in_app}>
              <TextTemplateEditor
                key={`inapp-${inApp?.id ?? "new"}`}
                event={event}
                connector="in_app"
                template={inApp}
                withSubject={false}
                bodyLabel="Message"
                bodyPlaceholder="Leave blank to use the built-in message for this event…"
              />
            </ChannelSection>
            <ChannelSection title={CHANNEL_LABELS.email}>
              <TextTemplateEditor
                key={`email-${email?.id ?? "new"}`}
                event={event}
                connector="email"
                template={email}
                withSubject
                bodyLabel="HTML body"
                bodyPlaceholder="Leave blank to use the built-in message for this event…"
              />
            </ChannelSection>
          </>
        )}
      </CardContent>
    </Card>
  );
}

export function EventsConfigManager() {
  const qc = useQueryClient();
  const [search, setSearch] = useState("");
  const [confirmRestoreAll, setConfirmRestoreAll] = useState(false);

  const { data: events } = useQuery({ queryKey: qk.events, queryFn: api.admin.events });
  const { data: templates } = useQuery({ queryKey: qk.templates, queryFn: api.admin.templates });

  const restoreAll = useMutation({
    mutationFn: () => api.admin.restoreTemplates(),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.templates });
      toast.success("All templates restored to defaults");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const q = search.trim().toLowerCase();
  const matches = (e: NotificationEvent) =>
    !q || e.title.toLowerCase().includes(q) || e.key.toLowerCase().includes(q);

  const all = events ?? [];
  const tmpls = templates ?? [];
  const internal = all.filter((e) => e.scope !== "consumer" && matches(e));
  const customer = all.filter((e) => e.scope === "consumer" && matches(e));

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <Input
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search events…"
          className="max-w-xs"
        />
        <Button
          variant="outline"
          onClick={() => setConfirmRestoreAll(true)}
          disabled={restoreAll.isPending}
        >
          <RotateCcw className="size-4" /> Restore all defaults
        </Button>
      </div>

      <Tabs defaultValue="internal">
        <TabsList>
          <TabsTrigger value="internal">Internal ({internal.length})</TabsTrigger>
          <TabsTrigger value="customer">Customer ({customer.length})</TabsTrigger>
        </TabsList>
        <TabsContent value="internal" className="mt-4 space-y-4">
          {internal.length === 0 ? (
            <p className="py-8 text-center text-sm text-muted-foreground">No matching events.</p>
          ) : (
            internal.map((e) => <EventCard key={e.key} event={e} templates={tmpls} />)
          )}
        </TabsContent>
        <TabsContent value="customer" className="mt-4 space-y-4">
          {customer.length === 0 ? (
            <p className="py-8 text-center text-sm text-muted-foreground">No matching events.</p>
          ) : (
            customer.map((e) => <EventCard key={e.key} event={e} templates={tmpls} />)
          )}
        </TabsContent>
      </Tabs>

      <ConfirmDialog
        open={confirmRestoreAll}
        onOpenChange={setConfirmRestoreAll}
        title="Restore all defaults"
        description="Reset every customer-facing message template to its seeded default? Any customisations to those templates will be replaced."
        confirmLabel="Restore all"
        onConfirm={async () => {
          await restoreAll.mutateAsync();
        }}
      />
    </div>
  );
}
