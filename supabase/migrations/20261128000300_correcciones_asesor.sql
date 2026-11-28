-- =====================================================================
-- Línea Violeta · Etapa 4: correcciones de los asesores de Supabase
-- =====================================================================
-- 1. La sal del hash de cédulas pasa a Supabase Vault: el valor se genera
--    aleatorio dentro de la base y nunca sale de ella.
-- 2. search_path fijo en las funciones de trigger.
-- 3. Las funciones de trigger y handle_new_user dejan de poder llamarse
--    por /rest/v1/rpc.
-- 4. Políticas RLS con (select auth.uid()) para evaluarlo una vez por
--    consulta y no por fila.
-- 5. Índices en las llaves foráneas.
-- has_role() e is_staff() siguen expuestas a authenticated a propósito:
-- las usan las políticas RLS y solo revelan los roles de quien llama.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Sal en Vault
-- ---------------------------------------------------------------------
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

do $$
begin
  if to_regclass('vault.decrypted_secrets') is null then
    raise notice 'Vault no existe (entorno local): se usa app.doc_hash_salt';
    return;
  end if;
  if not exists (select 1 from vault.decrypted_secrets where name = 'doc_hash_salt') then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'doc_hash_salt',
      'Sal del hash de números de documento de identidad (Línea Violeta)'
    );
  end if;
end $$;

-- Devuelve la sal: Vault en Supabase; en local, el parámetro app.doc_hash_salt.
create or replace function private.doc_hash_salt()
returns text
language plpgsql stable security definer set search_path = '' as $$
declare
  _salt text;
begin
  if to_regclass('vault.decrypted_secrets') is not null then
    execute 'select decrypted_secret from vault.decrypted_secrets where name = $1 limit 1'
      into _salt using 'doc_hash_salt';
    if coalesce(_salt, '') = '' then
      raise exception 'Falta la sal doc_hash_salt en Vault' using errcode = 'invalid_parameter_value';
    end if;
    return _salt;
  end if;
  return coalesce(current_setting('app.doc_hash_salt', true), '');
end $$;

revoke all on function private.doc_hash_salt() from public, anon, authenticated;

create or replace function public.submit_identity_verification(
  _doc_type public.document_type,
  _doc_number text,
  _doc_front_path text,
  _doc_back_path text,
  _selfie_path text
) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare
  _uid uuid := (select auth.uid());
  _clean text := upper(regexp_replace(_doc_number, '[^0-9A-Za-z]', '', 'g'));
  _salt text := private.doc_hash_salt();
  _id uuid;
begin
  if _uid is null then
    raise exception 'Sesión requerida' using errcode = 'insufficient_privilege';
  end if;
  if char_length(_clean) < 5 or char_length(_clean) > 15 then
    raise exception 'Número de documento inválido' using errcode = 'check_violation';
  end if;
  if split_part(_doc_front_path, '/', 1) <> _uid::text
     or split_part(_doc_back_path, '/', 1) <> _uid::text
     or split_part(_selfie_path, '/', 1) <> _uid::text then
    raise exception 'Ruta de archivo no permitida' using errcode = 'insufficient_privilege';
  end if;
  if not exists (
    select 1 from public.current_consents
    where user_id = _uid and purpose = 'datos_biometricos' and granted
  ) then
    raise exception 'Falta la autorización para tratar datos biométricos'
      using errcode = 'insufficient_privilege';
  end if;
  if exists (
    select 1 from public.identity_verifications
    where user_id = _uid and status in ('en_revision', 'aprobada')
  ) then
    raise exception 'Ya existe una verificación en revisión o aprobada'
      using errcode = 'unique_violation';
  end if;

  insert into public.identity_verifications (
    user_id, doc_type, doc_number_hash, doc_last4,
    doc_front_path, doc_back_path, selfie_path
  ) values (
    _uid, _doc_type,
    encode(digest(_salt || ':' || _doc_type::text || ':' || _clean, 'sha256'), 'hex'),
    right(_clean, 4),
    _doc_front_path, _doc_back_path, _selfie_path
  ) returning id into _id;

  update public.profiles set verification_status = 'en_revision' where id = _uid;
  perform public.write_audit('identity.submitted', 'identity_verifications', _id::text, null);
  return _id;
end $$;

-- ---------------------------------------------------------------------
-- 2. search_path fijo
-- ---------------------------------------------------------------------
alter function public.enforce_max_emergency_contacts() set search_path = public;
alter function public.audit_log_is_append_only()       set search_path = public;
alter function public.touch_updated_at()               set search_path = public;
alter function public.enforce_adult_birthdate()        set search_path = public;

-- ---------------------------------------------------------------------
-- 3. Funciones internas fuera de /rest/v1/rpc
-- ---------------------------------------------------------------------
revoke execute on function
  public.handle_new_user(),
  public.enforce_max_emergency_contacts(),
  public.audit_log_is_append_only(),
  public.touch_updated_at(),
  public.enforce_adult_birthdate()
from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 4. Políticas con (select auth.uid())
-- ---------------------------------------------------------------------
drop policy profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.is_staff()));

drop policy profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

drop policy user_roles_select on public.user_roles;
create policy user_roles_select on public.user_roles for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_role('administradora')));

drop policy consents_select on public.consents;
create policy consents_select on public.consents for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_role('administradora')));

drop policy contacts_select on public.emergency_contacts;
create policy contacts_select on public.emergency_contacts for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_staff()));

drop policy contacts_insert on public.emergency_contacts;
create policy contacts_insert on public.emergency_contacts for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy contacts_update on public.emergency_contacts;
create policy contacts_update on public.emergency_contacts for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy contacts_delete on public.emergency_contacts;
create policy contacts_delete on public.emergency_contacts for delete to authenticated
  using (user_id = (select auth.uid()));

drop policy verifications_select on public.identity_verifications;
create policy verifications_select on public.identity_verifications for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_role('administradora')));

drop policy audit_select on public.audit_log;
create policy audit_select on public.audit_log for select to authenticated
  using ((select public.has_role('auditora')) or (select public.has_role('administradora')));

-- ---------------------------------------------------------------------
-- 5. Índices en llaves foráneas
-- ---------------------------------------------------------------------
create index if not exists identity_verifications_user_idx     on public.identity_verifications (user_id);
create index if not exists identity_verifications_reviewer_idx on public.identity_verifications (reviewer_id);
create index if not exists profiles_city_idx                   on public.profiles (city_id);
create index if not exists user_roles_granted_by_idx           on public.user_roles (granted_by);
