CREATE OR REPLACE FUNCTION public.check_public_form_rate_limit(
  p_form_key text,
  p_bucket_hash text,
  p_limit integer DEFAULT 8,
  p_window_seconds integer DEFAULT 900
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_count integer;
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     AND current_user <> 'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;

  IF p_form_key NOT IN ('contact','quote','ai')
     OR p_bucket_hash !~ '^[a-f0-9]{64}$'
     OR p_limit NOT BETWEEN 1 AND 100
     OR p_window_seconds NOT BETWEEN 60 AND 86400 THEN
    RAISE EXCEPTION 'Invalid rate limit parameters' USING ERRCODE='22023';
  END IF;

  INSERT INTO app_private.public_form_rate_limits(
    form_key,bucket_hash,request_count,window_started_at,updated_at
  )
  VALUES(p_form_key,p_bucket_hash,1,now(),now())
  ON CONFLICT(form_key,bucket_hash) DO UPDATE
  SET request_count = CASE
        WHEN app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
          THEN 1
        ELSE app_private.public_form_rate_limits.request_count+1
      END,
      window_started_at = CASE
        WHEN app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
          THEN now()
        ELSE app_private.public_form_rate_limits.window_started_at
      END,
      updated_at = now()
  WHERE app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
     OR app_private.public_form_rate_limits.request_count < p_limit
  RETURNING request_count INTO v_count;

  RETURN v_count IS NOT NULL;
END;
$function$;

REVOKE ALL ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) TO service_role;

CREATE OR REPLACE FUNCTION app_private.prepare_ai_knowledge_fts_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.status='published' AND pg_catalog.length(pg_catalog.btrim(NEW.content_text))>0 THEN
    NEW.index_status := 'indexed';
    NEW.indexed_at := pg_catalog.clock_timestamp();
    NEW.index_error := NULL;
  ELSE
    NEW.index_status := 'not_required';
    NEW.indexed_at := NULL;
    NEW.index_error := NULL;
  END IF;
  RETURN NEW;
END;
$function$;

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
      source_id,chunk_index,locale,content,search_vector,
      embedding_model,embedding_status,embedding_attempts,
      embedding_error,embedded_at
    )
    VALUES(
      NEW.id,v_index,NEW.locale,v_content,
      pg_catalog.setweight(
        pg_catalog.to_tsvector('simple'::pg_catalog.regconfig,coalesce(NEW.title,'')),
        'A'
      ) ||
      pg_catalog.to_tsvector('simple'::pg_catalog.regconfig,v_content),
      'text-embedding-3-small','pending',0,NULL,NULL
    )
    ON CONFLICT(source_id,chunk_index) DO UPDATE
    SET locale=EXCLUDED.locale,
        content=EXCLUDED.content,
        search_vector=EXCLUDED.search_vector,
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

DROP TRIGGER IF EXISTS zz_prepare_ai_knowledge_fts_status ON public.ai_knowledge_sources;
CREATE TRIGGER zz_prepare_ai_knowledge_fts_status
BEFORE INSERT OR UPDATE OF content_text,content_hash,locale,title,status
ON public.ai_knowledge_sources
FOR EACH ROW
EXECUTE FUNCTION app_private.prepare_ai_knowledge_fts_status();

DROP TRIGGER IF EXISTS trg_sync_ai_knowledge_fts ON public.ai_knowledge_sources;
CREATE TRIGGER trg_sync_ai_knowledge_fts
AFTER INSERT OR UPDATE OF content_text,content_hash,locale,title,status
ON public.ai_knowledge_sources
FOR EACH ROW
EXECUTE FUNCTION app_private.sync_ai_knowledge_fts();

REVOKE ALL ON FUNCTION app_private.prepare_ai_knowledge_fts_status() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.sync_ai_knowledge_fts() FROM PUBLIC, anon, authenticated;
