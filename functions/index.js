// Optional: sends an FCM push to a donor when a new alert (response) is created.
// Requires the Blaze plan. Deploy with: firebase deploy --only functions
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';

initializeApp();

export const notifyDonor = onDocumentCreated('responses/{rid}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  const r = snap.data();
  if (!r || r.sim === true || r.status !== 'notified' || !r.donorId) return;

  const userRef = getFirestore().doc(`users/${r.donorId}`);
  const user = await userRef.get();
  const token = user.exists ? user.get('fcmToken') : null;
  if (!token) return;

  const dist = typeof r.dist === 'number' ? `${r.dist.toFixed(1)} km away` : 'nearby';
  const hospital = (r.hospital && r.hospital.name) || 'the hospital';

  try {
    await getMessaging().send({
      token,
      notification: {
        title: `${r.group} blood needed, ${dist}`,
        body: `${hospital}. Open BloodLink to respond.`,
      },
      data: { requestId: String(r.requestId || '') },
      android: { priority: 'high' },
      apns: { payload: { aps: { sound: 'default' } } },
    });
  } catch (err) {
    const code = err && err.code;
    if (
      code === 'messaging/registration-token-not-registered' ||
      code === 'messaging/invalid-registration-token'
    ) {
      await userRef.update({ fcmToken: FieldValue.delete() });
    } else {
      console.error('FCM send failed', err);
    }
  }
});
