"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useRef } from "react";

import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";

// Poll cadence for the bell badge + list (and therefore the new-notification
// toasts). Kept short so approvals pop up promptly.
const UNREAD_POLL_MS = 20_000;
const LIST_POLL_MS = 25_000;

export function useUnreadCount() {
  const qc = useQueryClient();
  const query = useQuery({
    queryKey: qk.unread,
    queryFn: api.notifications.unreadCount,
    refetchInterval: UNREAD_POLL_MS,
    refetchOnWindowFocus: true,
  });
  // The list has its own cache entry; when the badge moves, refresh the list
  // right away so the dropdown (and toasts) never lag behind the count.
  const count = query.data?.count;
  const prev = useRef<number | undefined>(undefined);
  useEffect(() => {
    if (count === undefined) return;
    if (prev.current !== undefined && prev.current !== count) {
      qc.invalidateQueries({ queryKey: qk.notifications(1) });
    }
    prev.current = count;
  }, [count, qc]);
  return query;
}

export function useNotifications(page = 1) {
  return useQuery({
    queryKey: qk.notifications(page),
    queryFn: () => api.notifications.list(page),
    refetchInterval: page === 1 ? LIST_POLL_MS : false,
    refetchOnWindowFocus: true,
  });
}

export function useMarkRead() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => api.notifications.markRead(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["notifications"] });
    },
  });
}

export function useMarkAllRead() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: () => api.notifications.markAllRead(),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["notifications"] });
    },
  });
}
