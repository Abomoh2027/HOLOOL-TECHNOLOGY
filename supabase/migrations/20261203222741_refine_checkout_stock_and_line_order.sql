DO $$
DECLARE
  v_definition text;
  v_original text;
BEGIN
  SELECT pg_get_functiondef(
    'app_private.create_order_internal(text,jsonb,uuid,text,text)'::regprocedure
  ) INTO v_definition;
  v_original:=v_definition;

  v_definition:=replace(
    v_definition,
    'v_stock_reserved boolean := false;',
    E'v_stock_reserved boolean := false;\n  v_sort_order integer := 0;'
  );
  v_definition:=replace(
    v_definition,
    E'  LOOP\n    v_line_discount:=0;',
    E'  LOOP\n    v_sort_order:=v_sort_order+1;\n    v_line_discount:=0;'
  );
  v_definition:=replace(
    v_definition,
    $old$jsonb_array_length((SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(v_lines) x))$old$,
    'v_sort_order'
  );
  v_definition:=replace(
    v_definition,
    E'IF coalesce(v_track_inventory,false) THEN\n        IF v_stock<v_quantity',
    E'IF coalesce(v_track_inventory,false) THEN\n        IF v_quantity<>trunc(v_quantity) THEN\n          RAISE EXCEPTION ''Tracked inventory products require whole-unit quantities'' USING ERRCODE=''22023'';\n        END IF;\n        IF v_stock<v_quantity'
  );

  IF v_definition=v_original
     OR position('v_sort_order integer' in v_definition)=0
     OR position('v_quantity<>trunc(v_quantity)' in v_definition)=0
     OR position('v_sort_order' in v_definition)=0
     OR position($old$jsonb_array_length((SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(v_lines) x))$old$ in v_definition)>0 THEN
    RAISE EXCEPTION 'Checkout function refinement failed validation';
  END IF;
  EXECUTE v_definition;
END $$;
