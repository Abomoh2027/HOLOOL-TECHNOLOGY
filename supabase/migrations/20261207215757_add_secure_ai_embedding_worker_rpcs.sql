-- Keep source status pending until semantic embeddings are also complete.
CREATE OR REPLACE FUNCTION app_private.prepare_ai_knowledge_fts_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.status='published' AND pg_catalog.length(pg_catalog.btrim(NEW.content_text))>0 THEN
    NEW.index_status := 'pending';
    NEW.indexed_at := NULL;
    NEW.index_error := NULL;
  ELSE
    NEW.index_status := 'not_required';
    NEW.indexed_at := NULL;
    NEW.index_error := NULL;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.claim_ai_knowledge_chunks(p_limit integer DEFAULT 25)
RETURNS TABLE(
  chunk_id uuid,
  source_id uuid,
  locale text,
  content text,
  embedding_model text,
  attempt_count integer
)
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $function$
  WITH candidates AS (
    SELECT c.id
    FROM public.ai_knowledge_chunks AS c
    JOIN public.ai_knowledge_sources AS s ON s.id=c.source_id
    WHERE s.status='published'
      AND c.embedding IS NULL
      AND c.embedding_model='text-embedding-3-small'
      AND c.embedding_attempts < 5
      AND (
        c.embedding_status='pending'
        OR (c.embedding_status='processing' AND c.updated_at < pg_catalog.clock_timestamp()-interval '15 minutes')
        OR (c.embedding_status='failed' AND c.updated_at < pg_catalog.clock_timestamp()-interval '1 minute')
      )
    ORDER BY c.created_at,c.id
    FOR UPDATE OF c SKIP LOCKED
    LIMIT LEAST(GREATEST(COALESCE(p_limit,25),1),50)
  ),
  claimed AS (
    UPDATE public.ai_knowledge_chunks AS c
    SET embedding_status='processing',
        embedding_attempts=c.embedding_attempts+1,
        embedding_error=NULL
    FROM candidates AS x
    WHERE c.id=x.id
    RETURNING c.id,c.source_id,c.locale,c.content,c.embedding_model,c.embedding_attempts
  )
  SELECT c.id,c.source_id,c.locale,c.content,c.embedding_model,c.embedding_attempts
  FROM claimed AS c;
$function$;

CREATE OR REPLACE FUNCTION public.claim_ai_knowledge_chunks_for_service(p_limit integer DEFAULT 25)
RETURNS TABLE(
  chunk_id uuid,
  source_id uuid,
  locale text,
  content text,
  embedding_model text,
  attempt_count integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     AND current_user <> 'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY
  SELECT * FROM app_private.claim_ai_knowledge_chunks(p_limit);
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_ai_knowledge_embeddings_for_service(p_items jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_updated integer;
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     AND current_user <> 'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;

  IF pg_catalog.jsonb_typeof(p_items) <> 'array'
     OR pg_catalog.jsonb_array_length(p_items) NOT BETWEEN 1 AND 50 THEN
    RAISE EXCEPTION 'Expected 1 to 50 embedding records' USING ERRCODE='22023';
  END IF;

  WITH incoming AS (
    SELECT x.chunk_id,x.embedding_text::extensions.vector AS embedding
    FROM pg_catalog.jsonb_to_recordset(p_items) AS x(chunk_id uuid,embedding_text text)
  ),
  updated AS (
    UPDATE public.ai_knowledge_chunks AS c
    SET embedding=i.embedding,
        embedding_status='embedded',
        embedding_error=NULL,
        embedded_at=pg_catalog.clock_timestamp()
    FROM incoming AS i
    WHERE c.id=i.chunk_id
      AND c.embedding_status='processing'
      AND c.embedding IS NULL
    RETURNING c.source_id
  ),
  touched_sources AS (
    SELECT DISTINCT source_id FROM updated
  ),
  marked AS (
    UPDATE public.ai_knowledge_sources AS s
    SET index_status='indexed',
        indexed_at=pg_catalog.clock_timestamp(),
        index_error=NULL
    FROM touched_sources AS t
    WHERE s.id=t.source_id
      AND s.status='published'
      AND NOT EXISTS (
        SELECT 1
        FROM public.ai_knowledge_chunks AS c
        WHERE c.source_id=s.id
          AND (c.embedding_status <> 'embedded' OR c.embedding IS NULL)
      )
    RETURNING s.id
  )
  SELECT pg_catalog.count(*)::integer INTO v_updated FROM updated;

  RETURN v_updated;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.claim_ai_knowledge_chunks(integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.claim_ai_knowledge_chunks_for_service(integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_ai_knowledge_embeddings_for_service(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_ai_knowledge_chunks_for_service(integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_ai_knowledge_embeddings_for_service(jsonb) TO service_role;
