import { handleMobileAdminPaymentScreenshotPreviewGet } from "@/lib/mobile/phase5Operations";

export const dynamic = "force-dynamic";

export async function GET(
  request: Request,
  context: { params: Promise<{ paymentId: string }> }
) {
  const { paymentId } = await context.params;
  return handleMobileAdminPaymentScreenshotPreviewGet(request, paymentId);
}
