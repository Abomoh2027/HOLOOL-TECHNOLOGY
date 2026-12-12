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

  WITH incoming AS MATERIALIZED (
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
    RETURNING c.source_id,c.id AS chunk_id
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
          AND NOT EXISTS (
            SELECT 1 FROM incoming AS i WHERE i.chunk_id=c.id
          )
      )
    RETURNING s.id
  )
  SELECT pg_catalog.count(*)::integer INTO v_updated FROM updated;

  RETURN v_updated;
END;
$function$;
