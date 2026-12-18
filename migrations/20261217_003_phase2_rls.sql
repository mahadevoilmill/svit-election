-- Phase 2 review migration: staged RLS foundation.
-- Run only after approval and after the two preceding Phase 2 migrations.
-- Existing users, ballots, votes and voters tables are intentionally unchanged.

CREATE OR REPLACE FUNCTION public.has_app_role(p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.app_user_roles r
    WHERE r.is_active
      AND r.auth_user_id = auth.uid()
      AND r.role_code = ANY(p_roles)
  );
$$;

REVOKE ALL ON FUNCTION public.has_app_role(text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_app_role(text[]) TO authenticated;

-- Enable RLS only for newly created Phase 2 tables.
ALTER TABLE public.organization_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dynamic_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.elections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.election_schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_eligibility ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.document_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.document_verification_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.candidate_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.candidate_election_roster ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.voting_entitlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anonymous_ballots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anonymous_ballot_selections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.offline_polling_devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.offline_voting_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.counting_villages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.counting_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ballot_serial_ranges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.counting_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.counting_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invalid_ballot_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.counting_verifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.counting_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.counting_change_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tie_management ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.result_publications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_role_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- Public can read approved, published result snapshots only.
CREATE POLICY result_publication_public_read
ON public.result_publications
FOR SELECT
TO anon, authenticated
USING (publication_status = 'published');

-- Public read is allowed for active organization/configuration and election catalog.
CREATE POLICY organization_public_read
ON public.organization_settings
FOR SELECT
TO anon, authenticated
USING (true);

CREATE POLICY election_public_read
ON public.elections
FOR SELECT
TO anon, authenticated
USING (status IN ('scheduled','voting','closed','published'));

CREATE POLICY schedule_public_read
ON public.election_schedules
FOR SELECT
TO anon, authenticated
USING (is_active);

CREATE POLICY candidate_category_public_read
ON public.candidate_categories
FOR SELECT
TO anon, authenticated
USING (is_active);

CREATE POLICY roster_public_read
ON public.candidate_election_roster
FOR SELECT
TO authenticated
USING (
  candidate_status = 'approved'
);

-- Administrative roles receive service APIs through the backend; direct REST
-- access is denied by default unless an explicit policy below is added.
CREATE POLICY role_rows_self_read
ON public.app_user_roles
FOR SELECT
TO authenticated
USING (auth_user_id = auth.uid());

CREATE POLICY entitlements_self_read
ON public.voting_entitlements
FOR SELECT
TO authenticated
USING (
  auth_user_id = auth.uid()
);

-- Ballot secrecy: no anon/authenticated policy can read or write selections.
-- Direct table access is revoked below. The backend uses service_role for
-- validated server-side operations and must not expose individual selections.
REVOKE ALL ON TABLE public.anonymous_ballots FROM anon, authenticated;
REVOKE ALL ON TABLE public.anonymous_ballot_selections FROM anon, authenticated;
GRANT SELECT ON TABLE public.anonymous_ballots TO service_role;
GRANT ALL ON TABLE public.anonymous_ballot_selections TO service_role;
