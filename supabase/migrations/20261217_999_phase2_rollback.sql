-- Phase 2 rollback SQL for review.
-- Run only after migration approval and only if rollback is authorized.
-- This file does not delete legacy users, voters, votes, ballots or candidates.
-- It removes only new Phase 2 tables and objects.

-- Drop trigger-dependent objects before trigger functions.
DROP TRIGGER IF EXISTS trg_prevent_anonymous_ballot_changes ON public.anonymous_ballots;
DROP TRIGGER IF EXISTS trg_prevent_submitted_ballot_selection_changes ON public.anonymous_ballot_selections;

DROP TRIGGER IF EXISTS trg_validate_counting_entry ON public.counting_entries;
DROP TRIGGER IF EXISTS trg_validate_counting_status_transition ON public.counting_batches;
DROP TRIGGER IF EXISTS trg_validate_invalid_ballot_record ON public.invalid_ballot_records;
DROP TRIGGER IF EXISTS trg_validate_election_dates ON public.elections;

DROP FUNCTION IF EXISTS public.submit_anonymous_ballot(uuid, text, text, text, bigint[]);
DROP FUNCTION IF EXISTS public.prevent_anonymous_ballot_changes();
DROP FUNCTION IF EXISTS public.prevent_submitted_ballot_selection_changes();
DROP FUNCTION IF EXISTS public.validate_counting_entry();
DROP FUNCTION IF EXISTS public.validate_counting_status_transition();
DROP FUNCTION IF EXISTS public.validate_invalid_ballot_record();
DROP FUNCTION IF EXISTS public.validate_election_dates();

DROP TABLE IF EXISTS public.app_auth_accounts;
DROP TABLE IF EXISTS public.audit_logs;
DROP TABLE IF EXISTS public.app_role_permissions;
DROP TABLE IF EXISTS public.app_user_roles;
DROP TABLE IF EXISTS public.result_publications;
DROP TABLE IF EXISTS public.tie_management;
DROP TABLE IF EXISTS public.counting_change_history;
DROP TABLE IF EXISTS public.counting_approvals;
DROP TABLE IF EXISTS public.counting_verifications;
DROP TABLE IF EXISTS public.invalid_ballot_records;
DROP TABLE IF EXISTS public.counting_entries;
DROP TABLE IF EXISTS public.counting_batches;
DROP TABLE IF EXISTS public.ballot_serial_ranges;
DROP TABLE IF EXISTS public.counting_tables;
DROP TABLE IF EXISTS public.counting_villages;
DROP TABLE IF EXISTS public.offline_voting_records;
DROP TABLE IF EXISTS public.anonymous_ballot_selections;
DROP TABLE IF EXISTS public.anonymous_ballots;
DROP TABLE IF EXISTS public.voting_entitlements;
DROP TABLE IF EXISTS public.offline_polling_devices;
DROP TABLE IF EXISTS public.candidate_election_roster;
DROP TABLE IF EXISTS public.candidate_categories;
DROP TABLE IF EXISTS public.document_verification_history;
DROP TABLE IF EXISTS public.member_documents;
DROP TABLE IF EXISTS public.document_types;
DROP TABLE IF EXISTS public.member_eligibility;
DROP TABLE IF EXISTS public.election_schedules;
DROP TABLE IF EXISTS public.elections;
DROP TABLE IF EXISTS public.dynamic_config;
DROP TABLE IF EXISTS public.organization_settings;

DROP FUNCTION IF EXISTS public.has_app_role(text[]);
