import { NextRequest } from "next/server";
import { handleMobileAdminDeliveriesGet } from "@/lib/mobile/phase5Operations";

export async function GET(request: NextRequest) {
  return handleMobileAdminDeliveriesGet(request);
}
