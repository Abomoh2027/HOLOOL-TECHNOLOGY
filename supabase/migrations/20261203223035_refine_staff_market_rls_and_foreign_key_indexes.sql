DO $$
DECLARE
  item record;
  v_expr text;
BEGIN
  FOR item IN
    SELECT * FROM (VALUES
      ('departments','app_private.has_permission(''users.manage'')'),
      ('staff_members','app_private.has_permission(''users.manage'')'),
      ('teams','app_private.has_permission(''users.manage'')'),
      ('team_memberships','app_private.has_permission(''users.manage'')'),
      ('staff_skills','app_private.has_permission(''users.manage'')'),
      ('lead_sources','app_private.has_permission(''crm.contacts.manage'')')
    ) AS v(table_name,expr)
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I',item.table_name||'_manage',item.table_name);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I',item.table_name||'_staff_manage',item.table_name);

    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (%s)',
      item.table_name||'_staff_insert',item.table_name,item.expr
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (%s) WITH CHECK (%s)',
      item.table_name||'_staff_update',item.table_name,item.expr,item.expr
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (%s)',
      item.table_name||'_staff_delete',item.table_name,item.expr
    );
  END LOOP;
END $$;

-- Index every uncovered foreign key in the new staff/CRM/BI/integration tables.
DO $$
DECLARE
  fk record;
  v_cols text;
  v_idx text;
BEGIN
  FOR fk IN
    SELECT ns.nspname AS schema_name, rel.relname AS table_name, con.conname AS constraint_name,
      con.conkey AS key_attnums, rel.oid AS table_oid,
      array_agg(att.attname ORDER BY k.ord) AS column_names
    FROM pg_constraint con
    JOIN pg_class rel ON rel.oid=con.conrelid
    JOIN pg_namespace ns ON ns.oid=rel.relnamespace
    JOIN unnest(con.conkey) WITH ORDINALITY AS k(attnum,ord) ON true
    JOIN pg_attribute att ON att.attrelid=rel.oid AND att.attnum=k.attnum
    WHERE con.contype='f'
      AND ns.nspname='public'
      AND rel.relname IN (
        'departments','staff_members','teams','team_memberships','staff_skills',
        'customer_contacts','lead_sources','market_segments','competitors',
        'competitor_services','report_sources','market_observations','market_trends',
        'market_reports','market_report_sources','api_integrations'
      )
    GROUP BY ns.nspname,rel.relname,con.conname,con.conkey,rel.oid
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_index ix
      WHERE ix.indrelid=fk.table_oid AND ix.indisvalid AND ix.indisready AND ix.indpred IS NULL
        AND (
          SELECT array_agg(k.attnum::smallint ORDER BY k.ord)
          FROM unnest(ix.indkey::smallint[]) WITH ORDINALITY AS k(attnum,ord)
          WHERE k.ord<=cardinality(fk.key_attnums)
        )=fk.key_attnums
    ) THEN
      SELECT string_agg(format('%I',col),', ' ORDER BY ord)
      INTO v_cols FROM unnest(fk.column_names) WITH ORDINALITY AS u(col,ord);
      v_idx:=left('idx_'||fk.table_name||'_'||fk.constraint_name,63);
      EXECUTE format('CREATE INDEX IF NOT EXISTS %I ON %I.%I (%s)',v_idx,fk.schema_name,fk.table_name,v_cols);
    END IF;
  END LOOP;
END $$;
