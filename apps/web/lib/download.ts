import { toast } from "sonner";

/** Save a fetched Blob to a file (the missing download-to-disk primitive). */
export function saveBlob(blob: Blob, filename: string) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

/** Run an async blob loader with a toast; save the result as `filename`. */
export async function saveFile(load: () => Promise<Blob>, filename: string, label = "export") {
  try {
    saveBlob(await load(), filename);
  } catch {
    toast.error(`Could not download the ${label}.`);
  }
}

/** Open a fetched Blob (PDF/image) in a new browser tab. */
export function openBlob(blob: Blob) {
  const url = URL.createObjectURL(blob);
  window.open(url, "_blank", "noopener");
  // Revoke a little later so the tab has time to load.
  setTimeout(() => URL.revokeObjectURL(url), 60_000);
}

/** Run an async blob loader with a toast; open the result. */
export async function openPdf(load: () => Promise<Blob>, label = "document") {
  try {
    openBlob(await load());
  } catch {
    toast.error(`Could not open the ${label}.`);
  }
}

/** Copy a shareable link to the clipboard with a confirmation toast. */
export async function copyLink(load: () => Promise<{ url: string }>) {
  try {
    const { url } = await load();
    await navigator.clipboard.writeText(url);
    toast.success("Shareable link copied to clipboard");
  } catch {
    toast.error("Could not create the link.");
  }
}
