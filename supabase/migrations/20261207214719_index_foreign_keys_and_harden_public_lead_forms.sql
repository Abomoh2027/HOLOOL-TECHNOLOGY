-- Performance: add missing leading-column indexes for public foreign keys.
DO $$
DECLARE
  fk RECORD;
  column_list TEXT;
  index_name TEXT;
BEGIN
  FOR fk IN
    SELECT
      con.conrelid,
      n.nspname AS schema_name,
      c.relname AS table_name,
      con.conname,
      con.conkey
    FROM pg_constraint AS con
    JOIN pg_class AS c ON c.oid = con.conrelid
    JOIN pg_namespace AS n ON n.oid = c.relnamespace
    WHERE con.contype = 'f'
      AND n.nspname = 'public'
      AND NOT EXISTS (
        SELECT 1
        FROM pg_index AS i
        WHERE i.indrelid = con.conrelid
          AND i.indisvalid
          AND i.indisready
          AND i.indnkeyatts >= cardinality(con.conkey)
          AND (
            SELECT array_agg(k.attnum ORDER BY k.ord)
            FROM unnest(i.indkey::smallint[]) WITH ORDINALITY AS k(attnum, ord)
            WHERE k.ord <= cardinality(con.conkey)
          ) = con.conkey
      )
    ORDER BY c.relname, con.conname
  LOOP
    SELECT string_agg(format('%I', a.attname), ', ' ORDER BY k.ord)
      INTO column_list
    FROM unnest(fk.conkey) WITH ORDINALITY AS k(attnum, ord)
    JOIN pg_attribute AS a
      ON a.attrelid = fk.conrelid
     AND a.attnum = k.attnum;

    index_name := left(
      'idx_fk_' || fk.table_name || '_' || substr(md5(fk.conname), 1, 10),
      63
    );

    EXECUTE format(
      'CREATE INDEX IF NOT EXISTS %I ON %I.%I (%s)',
      index_name,
      fk.schema_name,
      fk.table_name,
      column_list
    );
  END LOOP;
END
$$;

-- Public lead forms must pass through the rate-limited Edge Functions.
-- The live website and Android submission contract use these functions.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.quote_requests FROM anon;
REVOKE INSERT ON TABLE public.contact_messages FROM anon;

-- Remove anonymous insert policies so a future grant cannot silently bypass
-- form validation, rate limiting, and server-side normalization.
DROP POLICY IF EXISTS quote_requests_submit_public_anon ON public.quote_requests;
DROP POLICY IF EXISTS contact_messages_submit_anon ON public.contact_messages;
