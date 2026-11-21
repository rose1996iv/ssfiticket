import { NextRequest } from "next/server";
import {
  handleMobileSellerPaymentQrDelete,
  handleMobileSellerPaymentQrPost,
} from "@/lib/mobile/phase5Operations";

export async function POST(request: NextRequest) {
  return handleMobileSellerPaymentQrPost(request);
}

export async function DELETE(request: NextRequest) {
  return handleMobileSellerPaymentQrDelete(request);
}
