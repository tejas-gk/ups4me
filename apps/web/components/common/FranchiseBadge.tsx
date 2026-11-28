import { Building2 } from "lucide-react";

import { Badge } from "@/components/ui/badge";

/** Small franchise chip for all-franchises (HO) table views. Shows which
 *  franchise a row belongs to. Renders a dash when the name is absent. */
export function FranchiseBadge({ name }: { name: string | null | undefined }) {
  if (!name) return <span className="text-muted-foreground">—</span>;
  return (
    <Badge variant="outline" className="gap-1 font-normal text-muted-foreground">
      <Building2 className="size-3" /> {name}
    </Badge>
  );
}
