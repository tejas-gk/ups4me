"use client";

import { useQuery } from "@tanstack/react-query";

import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";

export function useMe() {
  return useQuery({
    queryKey: qk.me,
    queryFn: api.me.get,
    staleTime: 60_000,
  });
}
