-- Phase 2 review migration: final role policy foundation.
-- Run only after migrations 001-006 have been approved and applied.
-- Individual anonymous ballot access remains revoked and without policies.

CREATE POLICY organization_admin_manage
ON public.organization_settings
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin'
]));

CREATE POLICY dynamic_config_admin_manage
ON public.dynamic_config
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer'
]));

CREATE POLICY election_admin_manage
ON public.elections
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]));

CREATE POLICY schedule_admin_manage
ON public.election_schedules
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]));

CREATE POLICY eligibility_admin_manage
ON public.member_eligibility
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]));

CREATE POLICY documents_admin_manage
ON public.member_documents
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer'
]));

CREATE POLICY document_history_admin_read
ON public.document_verification_history
FOR SELECT
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer'
]));

CREATE POLICY candidate_roster_admin_manage
ON public.candidate_election_roster
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer'
]));

CREATE POLICY entitlement_admin_manage
ON public.voting_entitlements
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer','polling_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer','polling_officer'
]));

CREATE POLICY offline_devices_admin_manage
ON public.offline_polling_devices
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer','polling_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer','polling_officer'
]));

CREATE POLICY offline_records_admin_manage
ON public.offline_voting_records
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer','polling_officer'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_officer','polling_officer'
]));

CREATE POLICY counting_batches_authorized_read
ON public.counting_batches
FOR SELECT
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer',
  'counting_operator','counting_supervisor','result_approver'
]));

CREATE POLICY counting_batches_operator_manage
ON public.counting_batches
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_operator','counting_supervisor'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_operator','counting_supervisor'
]));

CREATE POLICY counting_entries_authorized
ON public.counting_entries
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_operator','counting_supervisor','result_approver'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_operator','counting_supervisor','result_approver'
]));

CREATE POLICY invalid_ballots_authorized
ON public.invalid_ballot_records
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_operator','counting_supervisor','result_approver'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_operator','counting_supervisor','result_approver'
]));

CREATE POLICY counting_verifications_authorized
ON public.counting_verifications
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_supervisor','result_approver'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','counting_supervisor','result_approver'
]));

CREATE POLICY counting_approvals_authorized
ON public.counting_approvals
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','result_approver'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','result_approver'
]));

CREATE POLICY tie_authorized
ON public.tie_management
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','result_approver'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','result_approver'
]));

CREATE POLICY result_publication_authorized
ON public.result_publications
FOR ALL
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','result_approver'
]))
WITH CHECK (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','result_approver'
]));

CREATE POLICY audit_admin_read
ON public.audit_logs
FOR SELECT
TO authenticated
USING (public.has_app_role(ARRAY[
  'super_admin','trust_admin','election_committee','election_officer',
  'counting_supervisor','result_approver'
]));
