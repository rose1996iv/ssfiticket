import { handleMobileAdminOrderResendEmailPost } from "@/lib/mobile/phase5Operations";

export const dynamic = "force-dynamic";

export async function POST(
  request: Request,
  context: { params: Promise<{ orderId: string }> }
) {
  const { orderId } = await context.params;
  return handleMobileAdminOrderResendEmailPost(request, orderId);
}
