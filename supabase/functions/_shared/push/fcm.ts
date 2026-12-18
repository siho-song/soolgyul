// Firebase Cloud Messaging over its HTTP v1 API: an access token from the
// service account's key, and one notification to one phone.
import {
  googleAccessToken,
  type GoogleAccount,
  googleAccountFrom,
} from "../google_account.ts";

export type FcmAccount = GoogleAccount;

/** What the phone shows; [data] is what the app reads when the member taps it. */
export type FcmNotice = {
  title: string;
  body: string;
  data?: Record<string, string>;
};

/** What became of one notification: taken, the phone is gone, or not taken. */
export type FcmOutcome = "sent" | "gone" | "failed";

const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";

/** The service account from its JSON key file, or `null` when it is not one. */
export const fcmAccountFrom = googleAccountFrom;

/** An access token for sending notifications. */
export function fcmAccessToken(
  account: FcmAccount,
  fetcher: typeof fetch,
  now: Date,
): Promise<string> {
  return googleAccessToken(account, SCOPE, fetcher, now);
}

/**
 * Sends one notification to one phone. Only "not found" means the phone is
 * gone: an "invalid argument" may be the message's fault, and forgetting
 * every phone over a bad message would be worse than keeping a dead one.
 */
export async function sendFcm(
  fetcher: typeof fetch,
  projectId: string,
  accessToken: string,
  token: string,
  notice: FcmNotice,
): Promise<FcmOutcome> {
  try {
    const response = await fetcher(
      `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: notice.title, body: notice.body },
            ...(notice.data ? { data: notice.data } : {}),
            apns: { payload: { aps: { sound: "default" } } },
          },
        }),
      },
    );
    await response.body?.cancel();
    if (response.ok) return "sent";
    return response.status === 404 ? "gone" : "failed";
  } catch {
    return "failed";
  }
}
