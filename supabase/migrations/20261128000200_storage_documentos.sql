-- =====================================================================
-- Línea Violeta · Etapa 4: almacenamiento privado de documentos
-- =====================================================================
-- Bucket privado "identity-docs". Cada usuaria sube sus archivos a la
-- carpeta <su id>/..., por ejemplo:
--   <uid>/cedula_frente.jpg, <uid>/cedula_reverso.jpg, <uid>/selfie.jpg
-- Nadie más que la titular y las administradoras puede leerlos, y solo
-- mediante URL firmadas de corta duración generadas por Supabase.
-- Este bloque solo corre donde existe el esquema storage (Supabase real).
-- =====================================================================

do $$
begin
  if not exists (select 1 from pg_namespace where nspname = 'storage') then
    raise notice 'Esquema storage no existe: se omite la configuración de buckets';
    return;
  end if;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('identity-docs', 'identity-docs', false, 5242880,
          array['image/jpeg', 'image/png', 'image/heic', 'image/webp'])
  on conflict (id) do nothing;

  execute $p$
    create policy identity_docs_insert_own on storage.objects
      for insert to authenticated
      with check (
        bucket_id = 'identity-docs'
        and (storage.foldername(name))[1] = auth.uid()::text
      )
  $p$;

  execute $p$
    create policy identity_docs_select_own_or_admin on storage.objects
      for select to authenticated
      using (
        bucket_id = 'identity-docs'
        and (
          (storage.foldername(name))[1] = auth.uid()::text
          or public.has_role('administradora')
        )
      )
  $p$;

  -- Sin políticas de update ni delete: un documento enviado no se puede
  -- reemplazar en silencio; si hay error se envía una verificación nueva.
end $$;
