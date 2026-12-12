CREATE EXTENSION IF NOT EXISTS pg_net;

CREATE OR REPLACE FUNCTION public.verify_ai_knowledge_worker_secret(p_secret text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT p_secret IS NOT NULL
     AND pg_catalog.length(p_secret)=64
     AND p_secret ~ '^[a-f0-9]{64}$'
     AND EXISTS (
       SELECT 1
       FROM vault.decrypted_secrets AS s
       WHERE s.name='ai-knowledge-worker-secret'
         AND s.decrypted_secret=p_secret
     );
$function$;

REVOKE ALL ON FUNCTION public.verify_ai_knowledge_worker_secret(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_ai_knowledge_worker_secret(text) TO service_role;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM vault.secrets WHERE name='ai-knowledge-worker-secret'
  ) THEN
    PERFORM vault.create_secret(
      pg_catalog.encode(extensions.gen_random_bytes(32),'hex'),
      'ai-knowledge-worker-secret',
      'Private authentication secret used only by the scheduled AI knowledge embedding worker.'
    );
  END IF;
END
$$;
