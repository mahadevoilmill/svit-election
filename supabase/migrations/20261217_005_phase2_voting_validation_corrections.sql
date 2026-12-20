-- Phase 2 review correction: election-window and offline-device validation.
-- Additive replacement for submit_anonymous_ballot().
-- Original 20261217_002 migration remains unchanged.
-- Do not apply until explicit migration approval.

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
  v_election public.elections%ROWTYPE;
  v_schedule public.election_schedules%ROWTYPE;
  v_ballot_id uuid;
  v_distinct_count integer;
  v_male_count integer;
  v_female_count integer;
  v_candidate_id bigint;
  v_timezone text;
  v_now_in_timezone timestamp;
  v_applicable_schedule_count integer := 0;
  v_active_schedule_count integer := 0;
  v_current_schedule_count integer := 0;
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
  INTO v_election
  FROM public.elections
  WHERE id = p_election_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Election not found';
  END IF;
  IF v_election.status <> 'voting' THEN
    RAISE EXCEPTION 'Election is not currently open for voting';
  END IF;

  IF v_election.starts_at IS NULL OR v_election.ends_at IS NULL THEN
    RAISE EXCEPTION 'Election start and end dates are required';
  END IF;
  IF v_election.ends_at < v_election.starts_at THEN
    RAISE EXCEPTION 'Election start and end dates are invalid';
  END IF;

  SELECT COALESCE(
    NULLIF(
      (SELECT timezone
       FROM public.organization_settings
       WHERE timezone IS NOT NULL AND btrim(timezone) <> ''
       ORDER BY created_at, id
       LIMIT 1),
      ''
    ),
    'UTC'
  ) INTO v_timezone;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_timezone_names
    WHERE name = v_timezone
  ) THEN
    RAISE EXCEPTION 'Configured organization timezone is invalid';
  END IF;

  v_now_in_timezone := timezone(v_timezone, now());

  IF v_now_in_timezone < timezone(v_timezone, v_election.starts_at)
     OR v_now_in_timezone > timezone(v_timezone, v_election.ends_at) THEN
    RAISE EXCEPTION 'Voting window is not currently open';
  END IF;

  FOR v_schedule IN
    SELECT s.*
    FROM public.election_schedules s
    WHERE s.election_id = p_election_id
      AND s.schedule_type IN (
        'voting',
        CASE p_voting_method
          WHEN 'online' THEN 'online'
          WHEN 'offline' THEN 'offline'
        END,
        CASE p_voting_method
          WHEN 'online' THEN 'voting_online'
          WHEN 'offline' THEN 'voting_offline'
        END
      )
    ORDER BY s.created_at, s.id
    FOR UPDATE
  LOOP
    v_applicable_schedule_count := v_applicable_schedule_count + 1;

    IF v_schedule.is_active THEN
      v_active_schedule_count := v_active_schedule_count + 1;

      IF v_schedule.starts_at IS NULL OR v_schedule.ends_at IS NULL
         OR v_schedule.ends_at < v_schedule.starts_at THEN
        RAISE EXCEPTION 'Applicable voting schedule dates are invalid';
      END IF;

      IF timezone(v_timezone, v_schedule.starts_at) < timezone(v_timezone, v_election.starts_at)
         OR timezone(v_timezone, v_schedule.ends_at) > timezone(v_timezone, v_election.ends_at) THEN
        RAISE EXCEPTION 'Applicable voting schedule is outside the election window';
      END IF;

      IF v_now_in_timezone >= timezone(v_timezone, v_schedule.starts_at)
         AND v_now_in_timezone <= timezone(v_timezone, v_schedule.ends_at) THEN
        v_current_schedule_count := v_current_schedule_count + 1;
      END IF;
    END IF;
  END LOOP;

  IF v_applicable_schedule_count = 0 THEN
    RAISE EXCEPTION 'Applicable voting schedule not found';
  END IF;
  IF v_active_schedule_count = 0 THEN
    RAISE EXCEPTION 'Applicable active voting schedule not found';
  END IF;
  IF v_current_schedule_count = 0 THEN
    RAISE EXCEPTION 'Voting schedule is not currently open';
  END IF;
  IF v_current_schedule_count > 1 THEN
    RAISE EXCEPTION 'Multiple applicable active voting schedules are currently open';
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

  IF p_voting_method = 'online' THEN
    IF v_entitlement.authorized_device_id IS NOT NULL THEN
      RAISE EXCEPTION 'Online voting entitlement is assigned to an offline device';
    END IF;
  ELSE
    IF v_entitlement.authorized_device_id IS NULL THEN
      RAISE EXCEPTION 'Offline voting entitlement has no authorized device';
    END IF;
    IF NOT EXISTS (
      SELECT 1
      FROM public.offline_polling_devices d
      WHERE d.id = v_entitlement.authorized_device_id
        AND d.status = 'active'
    ) THEN
      RAISE EXCEPTION 'Authorized offline polling device is not active';
    END IF;
    IF NOT EXISTS (
      SELECT 1
      FROM public.offline_voting_records r
      WHERE r.election_id = p_election_id
        AND r.entitlement_id = v_entitlement.id
        AND r.device_id = v_entitlement.authorized_device_id
        AND r.sync_status IN ('pending','synced','reconciled')
    ) THEN
      RAISE EXCEPTION 'Offline polling authorization record not found';
    END IF;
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
