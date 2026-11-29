ALTER TABLE attendance_corrections ALTER COLUMN original_checked_out_at DROP NOT NULL;
ALTER TABLE attendance_corrections ALTER COLUMN original_method DROP NOT NULL;
-- Existing reports retain their original evidence requirements. New reports need both images.
ALTER TABLE work_logs ADD COLUMN IF NOT EXISTS requires_detail_photo BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE work_logs ALTER COLUMN requires_detail_photo SET DEFAULT TRUE;
