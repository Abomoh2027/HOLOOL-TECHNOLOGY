-- Preserve the five duplicate categories but remove them from public catalog results.
DO $$
DECLARE
  v_affected integer;
BEGIN
  UPDATE public.service_categories AS c
  SET is_active = false,
      updated_at = pg_catalog.now()
  WHERE c.slug IN (
    'cybersecurity-physical-security',
    'enterprise-systems',
    'datacenter-infrastructure',
    'networks-communications',
    'maintenance-support'
  )
    AND c.is_active
    AND NOT EXISTS (
      SELECT 1 FROM public.services AS s WHERE s.category_id = c.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.service_categories AS child WHERE child.parent_id = c.id
    );

  GET DIAGNOSTICS v_affected = ROW_COUNT;
  IF v_affected <> 5 THEN
    RAISE EXCEPTION 'Expected to deactivate exactly 5 unreferenced duplicate categories, found %; transaction aborted.', v_affected;
  END IF;
END
$$;

-- Enforce that the selected contact channel has its matching contact detail.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.contact_messages'::regclass
      AND conname = 'contact_messages_preferred_contact_present'
  ) THEN
    ALTER TABLE public.contact_messages
      ADD CONSTRAINT contact_messages_preferred_contact_present
      CHECK (
        CASE preferred_contact_method
          WHEN 'email' THEN email IS NOT NULL AND pg_catalog.btrim(email) <> ''
          WHEN 'phone' THEN phone IS NOT NULL AND pg_catalog.btrim(phone) <> ''
          WHEN 'whatsapp' THEN phone IS NOT NULL AND pg_catalog.btrim(phone) <> ''
          ELSE false
        END
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.quote_requests'::regclass
      AND conname = 'quote_requests_preferred_contact_present'
  ) THEN
    ALTER TABLE public.quote_requests
      ADD CONSTRAINT quote_requests_preferred_contact_present
      CHECK (
        CASE preferred_contact_method
          WHEN 'email' THEN email IS NOT NULL AND pg_catalog.btrim(email) <> ''
          WHEN 'phone' THEN phone IS NOT NULL AND pg_catalog.btrim(phone) <> ''
          WHEN 'whatsapp' THEN whatsapp IS NOT NULL AND pg_catalog.btrim(whatsapp) <> ''
          ELSE false
        END
      );
  END IF;
END
$$;

-- Prevent duplicate active category display names within the same parent and locale.
CREATE OR REPLACE FUNCTION app_private.prevent_duplicate_active_category_translation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  v_parent_id uuid;
  v_is_active boolean;
  v_normalized_name text;
BEGIN
  SELECT c.parent_id, c.is_active
    INTO v_parent_id, v_is_active
  FROM public.service_categories AS c
  WHERE c.id = NEW.category_id;

  IF COALESCE(v_is_active, false) THEN
    v_normalized_name :=
      pg_catalog.lower(
        pg_catalog.regexp_replace(pg_catalog.btrim(NEW.name), '[[:space:]]+', ' ', 'g')
      );

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(
        'holool-category:' || COALESCE(v_parent_id::text, 'root') ||
        ':' || NEW.locale || ':' || v_normalized_name,
        0
      )
    );

    IF EXISTS (
      SELECT 1
      FROM public.service_category_translations AS existing_translation
      JOIN public.service_categories AS existing_category
        ON existing_category.id = existing_translation.category_id
      WHERE existing_category.is_active
        AND existing_category.parent_id IS NOT DISTINCT FROM v_parent_id
        AND existing_category.id <> NEW.category_id
        AND existing_translation.locale = NEW.locale
        AND pg_catalog.lower(
          pg_catalog.regexp_replace(
            pg_catalog.btrim(existing_translation.name),
            '[[:space:]]+', ' ', 'g'
          )
        ) = v_normalized_name
    ) THEN
      RAISE EXCEPTION USING
        ERRCODE = '23505',
        MESSAGE = 'An active service category with this name already exists for the same parent and language.';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS service_category_translation_no_active_duplicate
  ON public.service_category_translations;

CREATE TRIGGER service_category_translation_no_active_duplicate
BEFORE INSERT OR UPDATE OF category_id, locale, name
ON public.service_category_translations
FOR EACH ROW
EXECUTE FUNCTION app_private.prevent_duplicate_active_category_translation();

-- Also validate existing translations when an inactive category is reactivated
-- or moved to another parent. The AFTER trigger sees the newly active row under RLS.
CREATE OR REPLACE FUNCTION app_private.validate_active_category_names_after_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  v_translation record;
  v_normalized_name text;
BEGIN
  IF NEW.is_active
     AND (NOT OLD.is_active OR NEW.parent_id IS DISTINCT FROM OLD.parent_id) THEN
    FOR v_translation IN
      SELECT t.locale, t.name
      FROM public.service_category_translations AS t
      WHERE t.category_id = NEW.id
    LOOP
      v_normalized_name :=
        pg_catalog.lower(
          pg_catalog.regexp_replace(pg_catalog.btrim(v_translation.name), '[[:space:]]+', ' ', 'g')
        );

      PERFORM pg_catalog.pg_advisory_xact_lock(
        pg_catalog.hashtextextended(
          'holool-category:' || COALESCE(NEW.parent_id::text, 'root') ||
          ':' || v_translation.locale || ':' || v_normalized_name,
          0
        )
      );

      IF EXISTS (
        SELECT 1
        FROM public.service_category_translations AS existing_translation
        JOIN public.service_categories AS existing_category
          ON existing_category.id = existing_translation.category_id
        WHERE existing_category.is_active
          AND existing_category.parent_id IS NOT DISTINCT FROM NEW.parent_id
          AND existing_category.id <> NEW.id
          AND existing_translation.locale = v_translation.locale
          AND pg_catalog.lower(
            pg_catalog.regexp_replace(
              pg_catalog.btrim(existing_translation.name),
              '[[:space:]]+', ' ', 'g'
            )
          ) = v_normalized_name
      ) THEN
        RAISE EXCEPTION USING
          ERRCODE = '23505',
          MESSAGE = 'This category cannot be activated because its name duplicates an active category in the same parent and language.';
      END IF;
    END LOOP;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS service_category_no_duplicate_on_activation
  ON public.service_categories;

CREATE TRIGGER service_category_no_duplicate_on_activation
AFTER UPDATE OF is_active, parent_id
ON public.service_categories
FOR EACH ROW
EXECUTE FUNCTION app_private.validate_active_category_names_after_change();
