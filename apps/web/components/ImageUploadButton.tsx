"use client";

import { useRef, useState } from "react";
import { Upload } from "lucide-react";
import { ApiError, uploadImage } from "@/lib/api";
import { btnSmall } from "./ui";

/**
 * Accessible file picker + upload button backed by POST /uploads/image.
 * Returns the stored public URL (absolutized by the API) via onUploaded.
 */
export function ImageUploadButton({
  onUploaded,
  kind = "product",
  label = "Upload image",
  className,
}: {
  onUploaded: (result: { url: string; path: string }) => void;
  kind?: string;
  label?: string;
  className?: string;
}) {
  const inputRef = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function onChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setBusy(true);
    setError(null);
    try {
      const res = await uploadImage(file, kind);
      onUploaded(res);
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "Upload failed");
    } finally {
      setBusy(false);
    }
  }

  return (
    <span className="inline-flex flex-wrap items-center gap-2">
      <input
        ref={inputRef}
        type="file"
        accept="image/jpeg,image/png,image/webp,image/gif"
        className="sr-only"
        aria-label={label}
        onChange={onChange}
        tabIndex={-1}
      />
      <button
        type="button"
        className={className ?? btnSmall}
        disabled={busy}
        onClick={() => inputRef.current?.click()}
      >
        <Upload size={14} aria-hidden />
        {busy ? "Uploading…" : label}
      </button>
      {error ? (
        <span role="alert" className="text-xs font-medium text-danger">
          {error}
        </span>
      ) : null}
    </span>
  );
}
