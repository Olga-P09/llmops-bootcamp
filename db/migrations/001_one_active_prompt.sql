BEGIN;

CREATE EXTENSION IF NOT EXISTS btree_gist;

LOCK TABLE prompts IN ACCESS EXCLUSIVE MODE;

-- Keep the most recently created active version. For seeds with the same
-- timestamp, version sorts deterministically and support-system v2 wins over v1.
WITH ranked AS (
    SELECT name, version,
           row_number() OVER (
               PARTITION BY name ORDER BY created_at DESC, version DESC
           ) AS position
    FROM prompts
    WHERE active
)
UPDATE prompts
SET active = false
FROM ranked
WHERE prompts.name = ranked.name
  AND prompts.version = ranked.version
  AND ranked.position > 1;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'prompts'::regclass
          AND conname = 'prompts_one_active_version'
    ) THEN
        -- Activation updates all versions in one statement. Check the final state.
        ALTER TABLE prompts
            ADD CONSTRAINT prompts_one_active_version
            EXCLUDE USING gist (name WITH =) WHERE (active)
            DEFERRABLE INITIALLY DEFERRED;
    END IF;
END;
$$;

COMMIT;
