-- Phase 2 review migration: TRUST ELECTION MANAGEMENT SYSTEM
-- Incremental and additive. Run only after explicit approval.
-- This migration does not alter or delete existing users, votes, ballots,
-- voters, candidates, or historical JSON-backed data.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS public.organization_settings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_name_en text NOT NULL DEFAULT 'The New English School Trust',
  organization_name_gu text NOT NULL DEFAULT '',
  primary_language text NOT NULL DEFAULT 'en',
  timezone text NOT NULL DEFAULT 'Asia/Kolkata',
  branding jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.dynamic_config (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  config_key text NOT NULL UNIQUE,
  config_value jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.elections (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_code text NOT NULL UNIQUE,
  name_en text NOT NULL,
  name_gu text NOT NULL DEFAULT '',
  cutoff_date date,
  starts_at timestamptz,
  ends_at timestamptz,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','scheduled','nomination','verification','voting','counting','closed','published','cancelled')),
  male_seat_limit integer NOT NULL DEFAULT 15,
  female_seat_limit integer NOT NULL DEFAULT 2,
  tie_rule text NOT NULL DEFAULT 'TRUST_ELECTION_COMMITTEE_DECISION',
  invalid_ballot_rule text NOT NULL DEFAULT 'REJECT_INVALID_BALLOT',
  no_nota boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT elections_seat_limits_check CHECK (male_seat_limit >= 0 AND female_seat_limit >= 0)
);

CREATE TABLE IF NOT EXISTS public.election_schedules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  schedule_type text NOT NULL,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT election_schedules_time_check CHECK (ends_at >= starts_at)
);

CREATE TABLE IF NOT EXISTS public.member_eligibility (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  legacy_member_table text NOT NULL CHECK (legacy_member_table IN ('voters','votes')),
  legacy_member_id text NOT NULL,
  member_id text,
  sr_number text,
  minimum_age_met boolean,
  marriage_rule_met boolean,
  vasad_residence_rule_met boolean,
  eligibility_status text NOT NULL DEFAULT 'pending'
    CHECK (eligibility_status IN ('pending','eligible','ineligible','manual_review')),
  rejection_remarks text,
  verified_by text,
  verified_at timestamptz,
  rule_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (election_id, legacy_member_table, legacy_member_id)
);

CREATE TABLE IF NOT EXISTS public.document_types (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE,
  name_en text NOT NULL,
  name_gu text NOT NULL DEFAULT '',
  allowed_formats text[] NOT NULL DEFAULT ARRAY['pdf','jpg','jpeg','png']::text[],
  max_size_mb integer NOT NULL DEFAULT 10,
  is_mandatory boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT document_types_max_size_check CHECK (max_size_mb > 0)
);

CREATE TABLE IF NOT EXISTS public.member_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid REFERENCES public.elections(id) ON DELETE CASCADE,
  legacy_member_table text NOT NULL CHECK (legacy_member_table IN ('voters','votes')),
  legacy_member_id text NOT NULL,
  document_type_id uuid NOT NULL REFERENCES public.document_types(id),
  storage_path text NOT NULL,
  file_name text,
  mime_type text,
  file_size_bytes bigint,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected')),
  reviewer text,
  reviewed_at timestamptz,
  remarks text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.document_verification_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_document_id uuid NOT NULL REFERENCES public.member_documents(id) ON DELETE CASCADE,
  reviewer text NOT NULL,
  previous_status text,
  new_status text NOT NULL,
  remarks text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.candidate_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE,
  name_en text NOT NULL,
  name_gu text NOT NULL DEFAULT '',
  voting_limit integer,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT candidate_categories_limit_check CHECK (voting_limit IS NULL OR voting_limit > 0)
);

CREATE TABLE IF NOT EXISTS public.candidate_election_roster (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  legacy_candidate_id bigint NOT NULL,
  category_id uuid NOT NULL REFERENCES public.candidate_categories(id),
  candidate_status text NOT NULL DEFAULT 'registered'
    CHECK (candidate_status IN ('registered','pending','approved','rejected','withdrawn')),
  candidate_number text,
  approval_remarks text,
  approved_by text,
  approved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (election_id, legacy_candidate_id)
);

CREATE TABLE IF NOT EXISTS public.voting_entitlements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  legacy_member_table text NOT NULL CHECK (legacy_member_table IN ('voters','votes')),
  legacy_member_id text NOT NULL,
  auth_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  voting_status text NOT NULL DEFAULT 'pending'
    CHECK (voting_status IN ('pending','eligible','authorized','submitted','cancelled','rejected')),
  voting_method text CHECK (voting_method IN ('online','offline')),
  authorized_device_id uuid,
  submission_status text NOT NULL DEFAULT 'not_submitted'
    CHECK (submission_status IN ('not_submitted','submitted','invalidated')),
  submitted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (election_id, legacy_member_table, legacy_member_id)
);

CREATE TABLE IF NOT EXISTS public.anonymous_ballots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  validity_status text NOT NULL DEFAULT 'valid'
    CHECK (validity_status IN ('valid','invalid','rejected')),
  invalid_reason text,
  submitted_at timestamptz,
  immutable_after_submission boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT anonymous_ballots_no_identity_check CHECK (id IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS public.anonymous_ballot_selections (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ballot_id uuid NOT NULL REFERENCES public.anonymous_ballots(id) ON DELETE RESTRICT,
  legacy_candidate_id bigint NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (ballot_id, legacy_candidate_id)
);

CREATE TABLE IF NOT EXISTS public.offline_polling_devices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  device_code text NOT NULL UNIQUE,
  device_name text,
  polling_station text,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','revoked','retired','lost')),
  encryption_key_reference text,
  last_synced_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.voting_entitlements
  ADD CONSTRAINT voting_entitlements_device_fk
  FOREIGN KEY (authorized_device_id)
  REFERENCES public.offline_polling_devices(id)
  ON DELETE SET NULL;

CREATE TABLE IF NOT EXISTS public.offline_voting_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  entitlement_id uuid NOT NULL REFERENCES public.voting_entitlements(id),
  device_id uuid NOT NULL REFERENCES public.offline_polling_devices(id),
  anonymous_ballot_id uuid REFERENCES public.anonymous_ballots(id),
  sync_status text NOT NULL DEFAULT 'pending'
    CHECK (sync_status IN ('pending','synced','conflict','reconciled','rejected')),
  local_record_hash text,
  conflict_reason text,
  reconciled_by text,
  reconciled_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.counting_villages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  code text NOT NULL,
  name_en text NOT NULL,
  name_gu text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (election_id, code)
);

CREATE TABLE IF NOT EXISTS public.counting_tables (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  village_id uuid REFERENCES public.counting_villages(id) ON DELETE SET NULL,
  table_code text NOT NULL,
  table_name text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (election_id, table_code)
);

CREATE TABLE IF NOT EXISTS public.ballot_serial_ranges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  village_id uuid REFERENCES public.counting_villages(id) ON DELETE SET NULL,
  table_id uuid REFERENCES public.counting_tables(id) ON DELETE SET NULL,
  range_start bigint NOT NULL,
  range_end bigint NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ballot_serial_range_check CHECK (range_end >= range_start)
);

CREATE TABLE IF NOT EXISTS public.counting_batches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  village_id uuid REFERENCES public.counting_villages(id) ON DELETE SET NULL,
  table_id uuid REFERENCES public.counting_tables(id) ON DELETE SET NULL,
  batch_code text NOT NULL,
  serial_range_id uuid REFERENCES public.ballot_serial_ranges(id),
  format_config jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','submitted','supervisor_review','approved','rejected','locked')),
  operator_user_id uuid,
  submitted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (election_id, batch_code)
);

CREATE TABLE IF NOT EXISTS public.counting_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id uuid NOT NULL REFERENCES public.counting_batches(id) ON DELETE CASCADE,
  legacy_candidate_id bigint NOT NULL,
  serial_votes jsonb NOT NULL DEFAULT '{}'::jsonb,
  row_total bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (batch_id, legacy_candidate_id),
  CONSTRAINT counting_entries_serial_votes_object_check CHECK (jsonb_typeof(serial_votes) = 'object'),
  CONSTRAINT counting_entries_row_total_check CHECK (row_total >= 0)
);

CREATE TABLE IF NOT EXISTS public.invalid_ballot_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id uuid NOT NULL REFERENCES public.counting_batches(id) ON DELETE CASCADE,
  serial_number text NOT NULL,
  rejection_reason text NOT NULL,
  rejection_remarks text,
  recorded_by text,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (batch_id, serial_number)
);

CREATE TABLE IF NOT EXISTS public.counting_verifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id uuid NOT NULL REFERENCES public.counting_batches(id) ON DELETE CASCADE,
  supervisor_user_id uuid,
  supervisor_name text,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected','returned')),
  remarks text,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.counting_approvals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id uuid NOT NULL REFERENCES public.counting_batches(id) ON DELETE CASCADE,
  approver_user_id uuid,
  approver_name text,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected')),
  remarks text,
  approved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.counting_change_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id uuid NOT NULL REFERENCES public.counting_batches(id) ON DELETE CASCADE,
  changed_by text,
  change_type text NOT NULL,
  previous_value jsonb,
  new_value jsonb,
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.tie_management (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  legacy_candidate_ids bigint[] NOT NULL,
  position_label text,
  committee_decision text,
  selected_candidate_id bigint,
  decided_by text,
  decided_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.result_publications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid NOT NULL REFERENCES public.elections(id) ON DELETE CASCADE,
  publication_status text NOT NULL DEFAULT 'draft'
    CHECK (publication_status IN ('draft','approved','published','withdrawn')),
  result_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
  approved_by text,
  approved_at timestamptz,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (election_id)
);

CREATE TABLE IF NOT EXISTS public.app_user_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_user_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  legacy_username text,
  role_code text NOT NULL CHECK (role_code IN (
    'super_admin','trust_admin','election_committee','election_officer',
    'polling_officer','counting_operator','counting_supervisor',
    'result_approver','member_voter'
  )),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT app_user_roles_identity_check CHECK (
    (auth_user_id IS NOT NULL AND legacy_username IS NULL)
    OR (auth_user_id IS NULL AND legacy_username IS NOT NULL)
  )
);

CREATE TABLE IF NOT EXISTS public.app_role_permissions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  role_code text NOT NULL,
  permission_code text NOT NULL,
  is_allowed boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (role_code, permission_code)
);

CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  election_id uuid REFERENCES public.elections(id),
  actor_user_id uuid,
  actor_username text,
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id text,
  previous_value jsonb,
  new_value jsonb,
  ip_address inet,
  user_agent text,
  created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.candidate_categories (code, name_en, name_gu, voting_limit)
VALUES
  ('male','Male','પુરુષ',15),
  ('female','Female','સ્ત્રી',2)
ON CONFLICT (code) DO UPDATE SET
  name_en = EXCLUDED.name_en,
  name_gu = EXCLUDED.name_gu,
  voting_limit = EXCLUDED.voting_limit,
  is_active = true;

INSERT INTO public.app_role_permissions (role_code, permission_code)
VALUES
  ('super_admin','*'),
  ('trust_admin','election.manage'),
  ('trust_admin','member.manage'),
  ('trust_admin','candidate.manage'),
  ('trust_admin','counting.approve'),
  ('trust_admin','result.approve'),
  ('trust_admin','result.publish'),
  ('election_committee','tie.decide'),
  ('election_committee','result.review'),
  ('election_officer','election.manage'),
  ('election_officer','member.manage'),
  ('election_officer','candidate.manage'),
  ('election_officer','document.verify'),
  ('polling_officer','offline.authorize'),
  ('polling_officer','offline.verify'),
  ('counting_operator','counting.draft'),
  ('counting_operator','counting.submit'),
  ('counting_supervisor','counting.verify'),
  ('result_approver','result.approve'),
  ('result_approver','result.publish'),
  ('member_voter','voting.cast')
ON CONFLICT (role_code, permission_code) DO UPDATE SET is_allowed = true;

CREATE INDEX IF NOT EXISTS idx_member_eligibility_election ON public.member_eligibility(election_id);
CREATE INDEX IF NOT EXISTS idx_member_documents_member ON public.member_documents(legacy_member_table, legacy_member_id);
CREATE INDEX IF NOT EXISTS idx_member_documents_status ON public.member_documents(status);
CREATE INDEX IF NOT EXISTS idx_roster_election_status ON public.candidate_election_roster(election_id, candidate_status);
CREATE INDEX IF NOT EXISTS idx_entitlements_election_status ON public.voting_entitlements(election_id, voting_status);
CREATE INDEX IF NOT EXISTS idx_anonymous_selections_ballot ON public.anonymous_ballot_selections(ballot_id);
CREATE INDEX IF NOT EXISTS idx_offline_records_election_sync ON public.offline_voting_records(election_id, sync_status);
CREATE INDEX IF NOT EXISTS idx_counting_batches_election_status ON public.counting_batches(election_id, status);
CREATE INDEX IF NOT EXISTS idx_counting_entries_batch ON public.counting_entries(batch_id);
CREATE INDEX IF NOT EXISTS idx_invalid_ballots_batch ON public.invalid_ballot_records(batch_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_election_created ON public.audit_logs(election_id, created_at);
CREATE INDEX IF NOT EXISTS idx_app_roles_auth ON public.app_user_roles(auth_user_id);
CREATE INDEX IF NOT EXISTS idx_app_roles_username ON public.app_user_roles(legacy_username);
