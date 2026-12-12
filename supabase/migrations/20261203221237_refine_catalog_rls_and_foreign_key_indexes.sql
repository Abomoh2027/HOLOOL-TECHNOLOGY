-- Refine new RLS policies: avoid permissive SELECT overlaps from FOR ALL policies.
DO $$
DECLARE
  item record;
  cmd text;
  permission_expr text;
BEGIN
  FOR item IN
    SELECT * FROM (VALUES
      ('product_categories','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('product_category_translations','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('products','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('product_translations','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('product_variants','app_private.has_permission(''catalog.services.manage'')'),
      ('product_media','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('product_prices','app_private.has_permission(''catalog.pricing.manage'')'),
      ('packages','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('package_translations','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('package_items','(app_private.has_permission(''catalog.services.manage'') OR app_private.has_permission(''content.manage''))'),
      ('package_prices','app_private.has_permission(''catalog.pricing.manage'')'),
      ('discount_campaigns','app_private.has_permission(''catalog.pricing.manage'')'),
      ('coupons','app_private.has_permission(''catalog.pricing.manage'')'),
      ('discount_campaign_targets','app_private.has_permission(''catalog.pricing.manage'')'),
      ('exchange_rates','app_private.has_permission(''settings.manage'')'),
      ('tax_settings','app_private.has_permission(''settings.manage'')'),
      ('opportunities','app_private.has_permission(''crm.contacts.manage'')'),
      ('customer_interactions','app_private.has_permission(''crm.contacts.manage'')')
    ) AS v(table_name, permission_expr)
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', item.table_name||'_staff_manage', item.table_name);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', item.table_name||'_staff_insert', item.table_name);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', item.table_name||'_staff_update', item.table_name);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', item.table_name||'_staff_delete', item.table_name);

    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (%s)',
      item.table_name||'_staff_insert', item.table_name, item.permission_expr
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (%s) WITH CHECK (%s)',
      item.table_name||'_staff_update', item.table_name, item.permission_expr, item.permission_expr
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (%s)',
      item.table_name||'_staff_delete', item.table_name, item.permission_expr
    );
  END LOOP;
END $$;

-- Add indexes for foreign keys in the newly introduced tables when no leading-column index exists.
DO $$
DECLARE
  fk record;
  cols_sql text;
  idx_name text;
BEGIN
  FOR fk IN
    SELECT
      ns.nspname AS schema_name,
      rel.relname AS table_name,
      con.conname AS constraint_name,
      con.conkey AS key_attnums,
      rel.oid AS table_oid,
      array_agg(att.attname ORDER BY k.ord) AS column_names
    FROM pg_constraint con
    JOIN pg_class rel ON rel.oid = con.conrelid
    JOIN pg_namespace ns ON ns.oid = rel.relnamespace
    JOIN unnest(con.conkey) WITH ORDINALITY AS k(attnum, ord) ON true
    JOIN pg_attribute att ON att.attrelid = rel.oid AND att.attnum = k.attnum
    WHERE con.contype = 'f'
      AND ns.nspname = 'public'
      AND rel.relname IN (
        'product_categories','product_category_translations','products','product_translations',
        'product_variants','product_media','product_prices','packages','package_translations',
        'package_items','package_prices','discount_campaigns','coupons','discount_campaign_targets',
        'exchange_rates','tax_settings','opportunities','customer_interactions','notifications',
        'user_notification_preferences','device_tokens'
      )
    GROUP BY ns.nspname, rel.relname, con.conname, con.conkey, rel.oid
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_index ix
      WHERE ix.indrelid = fk.table_oid
        AND ix.indisvalid
        AND ix.indisready
        AND ix.indpred IS NULL
        AND (
          SELECT array_agg(k.attnum::smallint ORDER BY k.ord)
          FROM unnest(ix.indkey::smallint[]) WITH ORDINALITY AS k(attnum, ord)
          WHERE k.ord <= cardinality(fk.key_attnums)
        ) = fk.key_attnums
    ) THEN
      SELECT string_agg(format('%I', c), ', ' ORDER BY ord)
        INTO cols_sql
      FROM unnest(fk.column_names) WITH ORDINALITY AS u(c, ord);
      idx_name := left('idx_' || fk.table_name || '_' || fk.constraint_name, 63);
      EXECUTE format(
        'CREATE INDEX IF NOT EXISTS %I ON %I.%I (%s)',
        idx_name, fk.schema_name, fk.table_name, cols_sql
      );
    END IF;
  END LOOP;
END $$;
