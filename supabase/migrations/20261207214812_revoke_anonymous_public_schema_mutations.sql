DO $$
DECLARE
  obj RECORD;
BEGIN
  FOR obj IN
    SELECT DISTINCT table_schema, table_name
    FROM information_schema.role_table_grants
    WHERE grantee = 'anon'
      AND table_schema = 'public'
      AND privilege_type IN ('INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER')
  LOOP
    EXECUTE format(
      'REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON TABLE %I.%I FROM anon',
      obj.table_schema,
      obj.table_name
    );
  END LOOP;
END
$$;
