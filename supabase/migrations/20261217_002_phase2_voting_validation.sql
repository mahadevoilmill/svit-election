-- Phase 2 review migration: server-side entitlement and anonymous ballot validation.
-- Run only after 20261217_001_phase2_foundation.sql has been approved and applied.

CREATE OR REPLACE FUNCTION public.submit_anonymous_ballot(
  p_election_id uuid,
  p_legacy_member_table text,
  p_legacy_member_id text,
  p_voting_method text,
  p_candidate_ids bigint[]
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_entitlement public.voting_entitlements%ROWTYPE;
  v_ballot_id uuid;
  v_distinct_count integer;
  v_male_count integer;
  v_female_count integer;
  v_candidate_id bigint;
BEGIN
  IF p_voting_method NOT IN ('online','offline') THEN
    RAISE EXCEPTION 'Invalid voting method';
  END IF;
  IF p_legacy_member_table NOT IN ('voters','votes') THEN
    RAISE EXCEPTION 'Invalid legacy member table';
  END IF;
  IF p_candidate_ids IS NULL OR array_length(p_candidate_ids, 1) IS NULL THEN
    RAISE EXCEPTION 'Candidate selections are required';
  END IF;

  SELECT *
  INTO v_entitlement
  FROM public.voting_entitlements
  WHERE election_id = p_election_id
    AND legacy_member_table = p_legacy_member_table
    AND legacy_member_id = p_legacy_member_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Voting entitlement not found';
  END IF;
  IF v_entitlement.voting_status NOT IN ('eligible','authorized') THEN
    RAISE EXCEPTION 'Voter entitlement is not available';
  END IF;
  IF v_entitlement.submission_status <> 'not_submitted'
     OR v_entitlement.voting_status = 'submitted' THEN
    RAISE EXCEPTION 'Voter has already submitted';
  END IF;
  IF auth.uid() IS NOT NULL
     AND v_entitlement.auth_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Voting entitlement belongs to another authenticated user';
  END IF;

  SELECT count(DISTINCT u.candidate_id)
  INTO v_distinct_count
  FROM unnest(p_candidate_ids) AS u(candidate_id);
  IF v_distinct_count <> 17 THEN
    RAISE EXCEPTION 'Exactly 17 distinct candidates are required';
  END IF;

  IF array_length(p_candidate_ids, 1) <> v_distinct_count THEN
    RAISE EXCEPTION 'Duplicate candidate selections are not allowed';
  END IF;

  SELECT count(*)
  INTO v_male_count
  FROM unnest(p_candidate_ids) AS u(candidate_id)
  JOIN public.candidate_election_roster r
    ON r.legacy_candidate_id = u.candidate_id
   AND r.election_id = p_election_id
   AND r.candidate_status = 'approved'
  JOIN public.candidate_categories c
    ON c.id = r.category_id
   AND c.code = 'male';

  SELECT count(*)
  INTO v_female_count
  FROM unnest(p_candidate_ids) AS u(candidate_id)
  JOIN public.candidate_election_roster r
    ON r.legacy_candidate_id = u.candidate_id
   AND r.election_id = p_election_id
   AND r.candidate_status = 'approved'
  JOIN public.candidate_categories c
    ON c.id = r.category_id
   AND c.code = 'female';

  IF v_male_count <> 15 THEN
    RAISE EXCEPTION 'Exactly 15 Male candidates are required';
  END IF;
  IF v_female_count <> 2 THEN
    RAISE EXCEPTION 'Exactly 2 Female candidates are required';
  END IF;

  INSERT INTO public.anonymous_ballots (
    election_id,
    validity_status,
    submitted_at,
    immutable_after_submission
  )
  VALUES (
    p_election_id,
    'valid',
    now(),
    true
  )
  RETURNING id INTO v_ballot_id;

  FOREACH v_candidate_id IN ARRAY p_candidate_ids LOOP
    INSERT INTO public.anonymous_ballot_selections (
      ballot_id,
      legacy_candidate_id
    )
    VALUES (
      v_ballot_id,
      v_candidate_id
    );
  END LOOP;

  UPDATE public.voting_entitlements
  SET
    voting_status = 'submitted',
    voting_method = p_voting_method,
    submission_status = 'submitted',
    submitted_at = now(),
    updated_at = now()
  WHERE id = v_entitlement.id;

  INSERT INTO public.audit_logs (
    election_id,
    actor_username,
    action,
    entity_type,
    entity_id,
    new_value
  )
  VALUES (
    p_election_id,
    NULL,
    'ballot_submitted',
    'anonymous_ballot',
    v_ballot_id::text,
    jsonb_build_object('method', p_voting_method)
  );

  RETURN v_ballot_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_anonymous_ballot(uuid, text, text, text, bigint[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.submit_anonymous_ballot(uuid, text, text, text, bigint[]) FROM anon;
GRANT EXECUTE ON FUNCTION public.submit_anonymous_ballot(uuid, text, text, text, bigint[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_anonymous_ballot(uuid, text, text, text, bigint[]) TO service_role;

CREATE OR REPLACE FUNCTION public.prevent_anonymous_ballot_changes()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.submitted_at IS NOT NULL AND OLD.immutable_after_submission THEN
      RAISE EXCEPTION 'Submitted ballots are immutable';
    END IF;
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.submitted_at IS NOT NULL AND OLD.immutable_after_submission THEN
      RAISE EXCEPTION 'Submitted ballots are immutable';
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  ELSE
    RETURN NEW;
  END IF;
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_anonymous_ballot_changes ON public.anonymous_ballots;
CREATE TRIGGER trg_prevent_anonymous_ballot_changes
BEFORE UPDATE OR DELETE ON public.anonymous_ballots
FOR EACH ROW EXECUTE FUNCTION public.prevent_anonymous_ballot_changes();

CREATE OR REPLACE FUNCTION public.prevent_submitted_ballot_selection_changes()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_submitted_at timestamptz;
  v_immutable boolean;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_submitted_at := NULL;
  END IF;

  IF TG_OP = 'DELETE' THEN
    SELECT submitted_at, immutable_after_submission
    INTO v_submitted_at, v_immutable
    FROM public.anonymous_ballots
    WHERE id = OLD.ballot_id;
  ELSE
    SELECT submitted_at, immutable_after_submission
    INTO v_submitted_at, v_immutable
    FROM public.anonymous_ballots
    WHERE id = NEW.ballot_id;
  END IF;

  IF v_submitted_at IS NOT NULL AND v_immutable THEN
    RAISE EXCEPTION 'Submitted ballot selections are immutable';
  END IF;
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  ELSE
    RETURN NEW;
  END IF;
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_submitted_ballot_selection_changes ON public.anonymous_ballot_selections;
CREATE TRIGGER trg_prevent_submitted_ballot_selection_changes
BEFORE UPDATE OR DELETE ON public.anonymous_ballot_selections
FOR EACH ROW EXECUTE FUNCTION public.prevent_submitted_ballot_selection_changes();
