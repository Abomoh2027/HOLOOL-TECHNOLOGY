CREATE OR REPLACE FUNCTION app_private.sync_ai_knowledge_fts()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_len integer;
  v_start integer;
  v_index integer := 0;
  v_content text;
BEGIN
  IF TG_OP='UPDATE' THEN
    DELETE FROM public.ai_knowledge_chunks WHERE source_id=NEW.id;
  END IF;

  IF NEW.status <> 'published' OR pg_catalog.length(pg_catalog.btrim(NEW.content_text))=0 THEN
    DELETE FROM public.ai_knowledge_chunks WHERE source_id=NEW.id;
    RETURN NEW;
  END IF;

  v_len := pg_catalog.length(NEW.content_text);
  v_start := 1;

  WHILE v_start <= v_len LOOP
    v_content := pg_catalog.substr(NEW.content_text,v_start,1000);

    INSERT INTO public.ai_knowledge_chunks(
      source_id,chunk_index,locale,content,
      embedding_model,embedding_status,embedding_attempts,
      embedding_error,embedded_at
    )
    VALUES(
      NEW.id,v_index,NEW.locale,v_content,
      'text-embedding-3-small','pending',0,NULL,NULL
    )
    ON CONFLICT(source_id,chunk_index) DO UPDATE
    SET locale=EXCLUDED.locale,
        content=EXCLUDED.content,
        embedding_model=EXCLUDED.embedding_model,
        embedding_status='pending',
        embedding_attempts=0,
        embedding=NULL,
        embedding_error=NULL,
        embedded_at=NULL;

    v_start := v_start + 1000;
    v_index := v_index + 1;
  END LOOP;

  RETURN NEW;
END;
$function$;
