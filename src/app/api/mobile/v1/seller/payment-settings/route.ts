import { NextRequest } from "next/server";
import {
  handleMobileSellerPaymentSettingsGet,
  handleMobileSellerPaymentSettingsPatch,
} from "@/lib/mobile/phase5Operations";

export async function GET(request: NextRequest) {
  return handleMobileSellerPaymentSettingsGet(request);
}

export async function PATCH(request: NextRequest) {
  return handleMobileSellerPaymentSettingsPatch(request);
}
