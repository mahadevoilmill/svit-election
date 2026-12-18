-- Phase 2 review migration: authentication migration tracking only.
-- Run only after explicit approval. This migration adds no password data,
-- does not alter existing passwords, and does not disable legacy login.

CREATE TABLE IF NOT EXISTS public.app_auth_accounts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  legacy_username text NOT NULL UNIQUE,
  migration_status text NOT NULL DEFAULT 'pending'
    CHECK (migration_status IN ('pending','invited','verified','migrated','failed','disabled')),
  invite_sent_at timestamptz,
  verified_at timestamptz,
  migrated_at timestamptz,
  last_login_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.app_auth_accounts ENABLE ROW LEVEL SECURITY;

CREATE POLICY auth_account_self_read
ON public.app_auth_accounts
FOR SELECT
TO authenticated
USING (
  auth_user_id = auth.uid()
);

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'users'
  ) THEN
    INSERT INTO public.app_auth_accounts (legacy_username)
    SELECT username
    FROM public.users
    ON CONFLICT (legacy_username) DO NOTHING;
  END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_app_auth_accounts_status
ON public.app_auth_accounts(migration_status);
