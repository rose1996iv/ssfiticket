import { NextRequest } from "next/server";
import { handleMobileSellerOrderRecommendationPost } from "@/lib/mobile/phase5Operations";

export async function POST(
  request: NextRequest,
  context: { params: Promise<{ orderId: string }> }
) {
  const { orderId } = await context.params;
  return handleMobileSellerOrderRecommendationPost(request, orderId);
}
