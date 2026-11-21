import { NextRequest } from "next/server";
import { handleMobileAdminDeliveryRetryPost } from "@/lib/mobile/phase5Operations";

export async function POST(
  request: NextRequest,
  context: { params: Promise<{ deliveryId: string }> }
) {
  const { deliveryId } = await context.params;
  return handleMobileAdminDeliveryRetryPost(request, deliveryId);
}
