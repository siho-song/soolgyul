/** The label readings' share of the scheduled job: a reading's photo goes
 * when staff settle the reading, and after 90 days at the latest. The
 * database says which are due (soolgyul_due_label_read_photos).
 */
export interface LabelReadRetentionStore {
  listDueLabelReadPhotos(): Promise<{ id: string; photo_path: string }[]>;
  // Through the Storage API: a row deleted in SQL leaves the file behind.
  deleteLabelReadPhotos(paths: string[]): Promise<void>;
  forgetLabelReadPhoto(id: string): Promise<void>;
}

export async function runLabelReadRetention(
  store: LabelReadRetentionStore,
): Promise<{ removed: number; failed: number }> {
  let removed = 0, failed = 0;
  for (const read of await store.listDueLabelReadPhotos()) {
    try {
      await store.deleteLabelReadPhotos([read.photo_path]);
      await store.forgetLabelReadPhoto(read.id);
      removed++;
    } catch {
      failed++;
    } // The next run tries it again.
  }
  return { removed, failed };
}
