ALTER TABLE climb_attempts
  ADD COLUMN attempt_count INTEGER CHECK (attempt_count IS NULL OR attempt_count >= 1);
