-- Настройка профиля для отбора новых вопросов и её передача при синхронизации.
BEGIN;

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS only_new_questions boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.record_sync_change() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE
    entry jsonb;
    uid integer;
    rev bigint;
    eid text;
BEGIN
    entry := CASE WHEN TG_OP='DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
    uid := CASE WHEN TG_TABLE_NAME='users' THEN (entry->>'id')::integer ELSE (entry->>'user_id')::integer END;
    IF NOT EXISTS(SELECT 1 FROM public.users WHERE id=uid) THEN RETURN NULL; END IF;
    IF TG_TABLE_NAME='users' THEN
        entry := jsonb_build_object('id',uid,'accent',entry->'accent','theme',entry->'theme',
                                    'only_new_questions',entry->'only_new_questions');
        IF TG_OP='UPDATE' AND OLD.accent IS NOT DISTINCT FROM NEW.accent AND OLD.theme IS NOT DISTINCT FROM NEW.theme
            AND OLD.only_new_questions IS NOT DISTINCT FROM NEW.only_new_questions THEN
            RETURN NULL;
        END IF;
    END IF;
    IF TG_TABLE_NAME='sync_attempts' AND TG_OP='UPDATE' THEN
        IF OLD.state->'questions' IS DISTINCT FROM NEW.state->'questions' THEN
            RAISE EXCEPTION 'Attempt questions are immutable';
        END IF;
        -- Draft updates must not duplicate the whole question package in the journal.
        entry := jsonb_set(entry,'{state}',(entry->'state')-'questions') || '{"partial":true}'::jsonb;
    END IF;
    eid := entry->>'id';
    INSERT INTO public.sync_heads(user_id) VALUES(uid) ON CONFLICT DO NOTHING;
    UPDATE public.sync_heads SET revision=revision+1 WHERE user_id=uid RETURNING revision INTO rev;
    INSERT INTO public.sync_changes(user_id,revision,collection,entity_id,data)
    VALUES(uid,rev,TG_TABLE_NAME,eid,CASE WHEN TG_OP='DELETE' THEN NULL ELSE entry END);
    RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION public.record_sync_change() FROM PUBLIC;

-- Приложение получает то же право записи, что и для соседней настройки профиля.
DO $$
DECLARE grantee_name name;
BEGIN
    FOR grantee_name IN
        SELECT DISTINCT r.rolname
        FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) p
        JOIN pg_roles r ON r.oid=p.grantee
        WHERE a.attrelid='public.users'::regclass AND a.attname='theme'
          AND p.privilege_type='UPDATE'
    LOOP
        EXECUTE format('GRANT UPDATE (only_new_questions) ON public.users TO %I', grantee_name);
    END LOOP;
END $$;

COMMIT;
