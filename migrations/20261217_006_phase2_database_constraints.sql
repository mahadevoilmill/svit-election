-- Phase 2 review migration: remaining additive database constraints.
-- Run only after migrations 001-005 have been approved and applied.

ALTER TABLE public.elections
  ADD CONSTRAINT elections_voting_dates_check
  CHECK (
    (starts_at IS NULL AND ends_at IS NULL)
    OR (starts_at IS NOT NULL AND ends_at IS NOT NULL AND ends_at >= starts_at)
  );

ALTER TABLE public.elections
  ADD CONSTRAINT elections_approved_seat_limits_check
  CHECK (male_seat_limit = 15 AND female_seat_limit = 2);

ALTER TABLE public.ballot_serial_ranges
  ADD CONSTRAINT ballot_serial_ranges_positive_check
  CHECK (range_start >= 0 AND range_end >= range_start);

ALTER TABLE public.invalid_ballot_records
  ADD CONSTRAINT invalid_ballot_reason_nonempty_check
  CHECK (length(btrim(rejection_reason)) > 0);

CREATE OR REPLACE FUNCTION public.validate_counting_entry()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_serial text;
  v_value numeric;
  v_sum numeric := 0;
  v_batch public.counting_batches%ROWTYPE;
  v_range public.ballot_serial_ranges%ROWTYPE;
BEGIN
  IF jsonb_typeof(NEW.serial_votes) <> 'object' THEN
    RAISE EXCEPTION 'Counting serial_votes must be a JSON object';
  END IF;

  FOR v_serial, v_value IN
    SELECT key, value::text::numeric
    FROM jsonb_each(NEW.serial_votes)
  LOOP
    IF v_serial !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'Counting serial number must contain digits only';
    END IF;
    IF v_value < 0 OR v_value <> trunc(v_value) THEN
      RAISE EXCEPTION 'Counting serial values must be non-negative integers';
    END IF;
    v_sum := v_sum + v_value;
  END LOOP;

  IF v_sum <> NEW.row_total THEN
    RAISE EXCEPTION 'Candidate row_total must equal the sum of serial_votes';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.candidate_election_roster r
    JOIN public.counting_batches b ON b.id = NEW.batch_id
    WHERE r.election_id = b.election_id
      AND r.legacy_candidate_id = NEW.legacy_candidate_id
      AND r.candidate_status = 'approved'
  ) THEN
    RAISE EXCEPTION 'Counting candidate must be approved for the batch election';
  END IF;

  SELECT *
  INTO v_batch
  FROM public.counting_batches
  WHERE id = NEW.batch_id;

  IF v_batch.status = 'locked' OR v_batch.status = 'approved' THEN
    RAISE EXCEPTION 'Approved or locked counting entries are immutable';
  END IF;

  IF v_batch.serial_range_id IS NOT NULL THEN
    SELECT *
    INTO v_range
    FROM public.ballot_serial_ranges
    WHERE id = v_batch.serial_range_id;

    FOR v_serial IN
      SELECT key
      FROM jsonb_each_text(NEW.serial_votes)
    LOOP
      IF v_range.id IS NOT NULL
         AND (v_serial::bigint < v_range.range_start
              OR v_serial::bigint > v_range.range_end) THEN
        RAISE EXCEPTION 'Counting serial is outside the configured ballot range';
      END IF;
    END LOOP;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_counting_entry ON public.counting_entries;
CREATE TRIGGER trg_validate_counting_entry
BEFORE INSERT OR UPDATE ON public.counting_entries
FOR EACH ROW EXECUTE FUNCTION public.validate_counting_entry();

CREATE OR REPLACE FUNCTION public.validate_counting_status_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.status = 'locked' THEN
    RAISE EXCEPTION 'Locked counting batches cannot be changed';
  END IF;

  IF NEW.status = OLD.status THEN
    RETURN NEW;
  END IF;

  IF OLD.status = 'draft' AND NEW.status IN ('submitted','rejected') THEN
    RETURN NEW;
  END IF;
  IF OLD.status = 'submitted' AND NEW.status IN ('supervisor_review','rejected') THEN
    RETURN NEW;
  END IF;
  IF OLD.status = 'supervisor_review' AND NEW.status IN ('approved','rejected','submitted') THEN
    RETURN NEW;
  END IF;
  IF OLD.status = 'rejected' AND NEW.status IN ('draft','submitted') THEN
    RETURN NEW;
  END IF;
  IF OLD.status = 'approved' AND NEW.status = 'locked' THEN
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Invalid counting status transition: % -> %', OLD.status, NEW.status;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_counting_status_transition ON public.counting_batches;
CREATE TRIGGER trg_validate_counting_status_transition
BEFORE UPDATE ON public.counting_batches
FOR EACH ROW EXECUTE FUNCTION public.validate_counting_status_transition();

CREATE OR REPLACE FUNCTION public.validate_invalid_ballot_record()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_batch public.counting_batches%ROWTYPE;
BEGIN
  IF length(btrim(NEW.rejection_reason)) = 0 THEN
    RAISE EXCEPTION 'Invalid ballot rejection reason is required';
  END IF;

  SELECT *
  INTO v_batch
  FROM public.counting_batches
  WHERE id = NEW.batch_id;

  IF v_batch.status = 'locked' THEN
    RAISE EXCEPTION 'Locked counting batches cannot add invalid ballot records';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_invalid_ballot_record ON public.invalid_ballot_records;
CREATE TRIGGER trg_validate_invalid_ballot_record
BEFORE INSERT OR UPDATE ON public.invalid_ballot_records
FOR EACH ROW EXECUTE FUNCTION public.validate_invalid_ballot_record();

REVOKE ALL ON FUNCTION public.validate_counting_entry() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.validate_counting_status_transition() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.validate_invalid_ballot_record() FROM PUBLIC;
