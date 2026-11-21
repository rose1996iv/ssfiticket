import { handleMobileAdminOrderWhatsAppGet } from "@/lib/mobile/phase5Operations";

export const dynamic = "force-dynamic";

export async function GET(
  request: Request,
  context: { params: Promise<{ orderId: string }> }
) {
  const { orderId } = await context.params;
  return handleMobileAdminOrderWhatsAppGet(request, orderId);
}
