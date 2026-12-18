// A notice to one member: every phone they turned notifications on for, sent
// through the same Firebase account as the marketing messages. Best effort:
// what cannot be sent is logged and never fails what the member did.
import type { ServiceRest } from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import {
  fcmAccessToken,
  fcmAccountFrom,
  type FcmNotice,
  sendFcm,
} from "./fcm.ts";

export type Notifier = (userId: string, notice: FcmNotice) => Promise<void>;

export function memberNotifier(
  rest: ServiceRest,
  env: (name: string) => string | undefined = Deno.env.get,
  fetcher: typeof fetch = boundedFetch,
  now: () => Date = () => new Date(),
): Notifier {
  return async (userId, notice) => {
    try {
      const account = fcmAccountFrom(env("FIREBASE_SERVICE_ACCOUNT"));
      if (account === null) return;
      const phones = await rest<Array<{ token: string }>>(
        `user_push_devices?user_id=eq.${
          encodeURIComponent(userId)
        }&select=token`,
      );
      if (!phones.length) return;
      const accessToken = await fcmAccessToken(account, fetcher, now());
      for (const { token } of phones) {
        const outcome = await sendFcm(
          fetcher,
          account.project_id,
          accessToken,
          token,
          notice,
        );
        if (outcome === "gone") {
          await rest(
            `user_push_devices?token=eq.${encodeURIComponent(token)}`,
            {
              method: "DELETE",
              headers: { Prefer: "return=minimal" },
            },
          );
        }
      }
    } catch (error) {
      console.error(
        JSON.stringify({ event: "member_notice_failed", error: String(error) }),
      );
    }
  };
}
