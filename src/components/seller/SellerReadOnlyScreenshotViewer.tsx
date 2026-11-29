"use client";

import { useState } from "react";
import { Camera, Loader2 } from "lucide-react";
import { createSellerPaymentScreenshotUrl } from "@/server/actions/paymentScreenshot";

export function SellerReadOnlyScreenshotViewer({
  paymentId,
  hasScreenshot,
}: {
  paymentId: string;
  hasScreenshot: boolean;
}) {
  const [url, setUrl] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  if (!hasScreenshot) {
    return (
      <div className="rounded-xl border border-amber-200 bg-amber-50/70 p-4 text-xs text-amber-900">
        <p className="font-bold">Awaiting Customer Payment Screenshot</p>
        <p className="mt-1">
          Customers submit their payment confirmation screenshot directly via their order link.
          Sellers have read-only access to customer payment information and screenshots.
        </p>
      </div>
    );
  }

  const handleView = async () => {
    setLoading(true);
    setError(null);
    const res = await createSellerPaymentScreenshotUrl(paymentId, "VIEW");
    if (res.success && res.url) {
      setUrl(res.url);
    } else {
      setError(res.error ?? "Unable to load screenshot preview.");
    }
    setLoading(false);
  };

  return (
    <div className="rounded-xl border border-[#eadbcf] bg-[#fffaf7] p-4 space-y-2.5">
      <div className="flex items-center justify-between gap-2">
        <p className="text-xs font-bold text-[#35110f]">
          Customer Payment Screenshot (Read-Only)
        </p>
        <span className="rounded-full border border-[#eadbcf] bg-white px-2.5 py-0.5 text-[10px] font-semibold text-[#705a54]">
          View Only
        </span>
      </div>
      {url ? (
        /* eslint-disable-next-line @next/next/no-img-element */
        <img
          src={url}
          alt="Customer payment screenshot"
          className="max-h-72 w-full rounded-lg border border-[#eadbcf] bg-white object-contain"
        />
      ) : (
        <button
          type="button"
          onClick={handleView}
          disabled={loading}
          className="inline-flex items-center gap-1.5 rounded-lg border border-[#eadbcf] bg-white px-3 py-2 text-xs font-semibold text-[#7c1619] transition hover:bg-[#f8e9df] disabled:opacity-60"
        >
          {loading ? <Loader2 size={13} className="animate-spin" /> : <Camera size={13} />}
          <span>{loading ? "Loading..." : "View Payment Screenshot"}</span>
        </button>
      )}
      {error && <p className="text-xs text-red-600">{error}</p>}
    </div>
  );
}
