DO $$
DECLARE
  v_definition text;
  v_original text;
BEGIN
  SELECT pg_get_functiondef(
    'app_private.create_order_internal(text,jsonb,uuid,text,text)'::regprocedure
  ) INTO v_definition;
  v_original := v_definition;

  v_definition := replace(
    v_definition,
    'discount_amount,tax_amount,gross_amount,line_total,sort_order',
    'discount_amount,tax_amount,sort_order'
  );
  v_definition := replace(
    v_definition,
    'oi.unit_price,oi.discount_amount,oi.tax_amount,oi.line_subtotal,oi.line_total,oi.sort_order',
    'oi.unit_price,oi.discount_amount,oi.tax_amount,oi.sort_order'
  );

  IF v_definition = v_original THEN
    RAISE EXCEPTION 'Expected generated invoice item columns were not found; migration aborted';
  END IF;

  EXECUTE v_definition;
END $$;
