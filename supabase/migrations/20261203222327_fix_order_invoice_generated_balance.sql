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
    'subtotal,discount_total,tax_total,total_amount,amount_paid,balance_due,created_by',
    'subtotal,discount_total,tax_total,total_amount,amount_paid,created_by'
  );
  v_definition := replace(
    v_definition,
    'v_subtotal,v_discount,0,v_subtotal-v_discount,0,v_subtotal-v_discount,v_user_id',
    'v_subtotal,v_discount,0,v_subtotal-v_discount,0,v_user_id'
  );

  IF v_definition = v_original THEN
    RAISE EXCEPTION 'Expected invoice insert fragment was not found; migration aborted';
  END IF;

  EXECUTE v_definition;
END $$;
