-- =====================================================================
-- Línea Violeta · Etapa 4: identidad, roles, consentimientos y verificación
-- =====================================================================
-- Este archivo crea la base del registro y la autenticación:
--   * profiles                 perfil de cada usuaria (1 a 1 con auth.users)
--   * user_roles               roles de la plataforma
--   * consents                 prueba de autorización (Ley 1581 de 2012, art. 9)
--   * emergency_contacts       contactos de emergencia y de confianza
--   * identity_verifications   cédula + selfie + prueba de vida
--   * audit_log                registro de auditoría de solo inserción
-- Toda tabla tiene Row Level Security activado. Las operaciones sensibles
-- (revisar una verificación, asignar roles internos) solo pasan por
-- funciones del servidor que dejan rastro en audit_log.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- Tipos
-- ---------------------------------------------------------------------
create type public.app_role as enum (
  'pasajera',        -- usuaria que pide viajes
  'conductora',      -- conductora (su aprobación vive en la tabla drivers, etapa 6)
  'soporte',         -- central de atención: SOS, incidentes, reclamos
  'administradora',  -- valida conductoras, configura tarifas, asigna roles
  'auditora'         -- lee el registro de auditoría
);

create type public.verification_status as enum (
  'pendiente',    -- aún no envía documentos
  'en_revision',  -- envió documentos, espera revisión
  'aprobada',
  'rechazada'
);

create type public.consent_purpose as enum (
  'politica_tratamiento_datos',  -- aceptación de la política general
  'datos_biometricos',           -- selfie y prueba de vida (dato sensible, art. 5)
  'ubicacion_en_viaje',          -- geolocalización durante el viaje
  'compartir_con_contactos',     -- enviar el recorrido a contactos de confianza
  'consulta_antecedentes',       -- solo conductoras
  'datos_de_menores',            -- responsable legal que registra menores (etapa 9)
  'comunicaciones_comerciales'   -- opcional
);

create type public.document_type as enum ('CC', 'CE', 'PPT', 'PASAPORTE');

-- ---------------------------------------------------------------------
-- Ciudades (multiciudad desde el inicio)
-- ---------------------------------------------------------------------
create table public.cities (
  id           smallint generated always as identity primary key,
  name         text not null unique,
  department   text not null,
  is_active    boolean not null default false,
  -- Modalidades legales habilitadas en la ciudad (modelo híbrido):
  --   taxi       servicio público individual habilitado
  --   especial   servicio especial con contrato (rutas escolares, empresas)
  --   particular vehículo particular (apagado hasta que la ley lo permita)
  enabled_modes text[] not null default array['taxi']::text[]
    check (enabled_modes <@ array['taxi','especial','particular']::text[]),
  created_at   timestamptz not null default now()
);

insert into public.cities (name, department, is_active, enabled_modes)
values ('Pasto', 'Nariño', true, array['taxi']);

-- ---------------------------------------------------------------------
-- Perfiles
-- ---------------------------------------------------------------------
create table public.profiles (
  id                  uuid primary key references auth.users (id) on delete cascade,
  full_name           text check (char_length(full_name) between 3 and 120),
  phone               text unique check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  email               text check (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  birthdate           date,
  city_id             smallint references public.cities (id) default 1,
  photo_path          text,
  verification_status public.verification_status not null default 'pendiente',
  is_suspended        boolean not null default false,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

comment on table public.profiles is
  'Perfil de cada usuaria. verification_status solo lo cambia review_identity_verification().';

create table public.user_roles (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  role       public.app_role not null,
  granted_by uuid references public.profiles (id),
  granted_at timestamptz not null default now(),
  primary key (user_id, role)
);

-- ---------------------------------------------------------------------
-- Consentimientos (append-only: revocar = nueva fila con granted = false)
-- ---------------------------------------------------------------------
create table public.consents (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references public.profiles (id) on delete cascade,
  purpose        public.consent_purpose not null,
  policy_version text not null check (char_length(policy_version) between 1 and 20),
  granted        boolean not null,
  user_agent     text,
  created_at     timestamptz not null default now()
);

create index consents_user_purpose_idx on public.consents (user_id, purpose, created_at desc);

-- Último estado de cada consentimiento por usuaria.
create view public.current_consents
with (security_invoker = true) as
select distinct on (user_id, purpose)
  user_id, purpose, policy_version, granted, created_at
from public.consents
order by user_id, purpose, created_at desc, id desc;

-- ---------------------------------------------------------------------
-- Contactos de emergencia
-- ---------------------------------------------------------------------
create table public.emergency_contacts (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null references public.profiles (id) on delete cascade,
  full_name         text not null check (char_length(full_name) between 2 and 120),
  phone             text not null check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  relationship      text check (char_length(relationship) <= 40),
  receives_tracking boolean not null default true,
  created_at        timestamptz not null default now(),
  unique (user_id, phone)
);

-- Máximo 5 contactos por usuaria.
create function public.enforce_max_emergency_contacts()
returns trigger language plpgsql as $$
begin
  if (select count(*) from public.emergency_contacts where user_id = new.user_id) >= 5 then
    raise exception 'Máximo 5 contactos de emergencia por usuaria'
      using errcode = 'check_violation';
  end if;
  return new;
end $$;

create trigger emergency_contacts_max_5
before insert on public.emergency_contacts
for each row execute function public.enforce_max_emergency_contacts();

-- ---------------------------------------------------------------------
-- Verificación de identidad
-- ---------------------------------------------------------------------
create table public.identity_verifications (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references public.profiles (id) on delete cascade,
  doc_type        public.document_type not null,
  -- Nunca se guarda el número en claro: hash con sal del servidor.
  doc_number_hash text not null,
  doc_last4       text not null check (doc_last4 ~ '^[0-9A-Za-z]{2,4}$'),
  doc_front_path  text not null,
  doc_back_path   text not null,
  selfie_path     text not null,
  liveness_passed boolean,
  status          public.verification_status not null default 'en_revision'
                    check (status <> 'pendiente'),
  reviewer_id     uuid references public.profiles (id),
  review_notes    text,
  created_at      timestamptz not null default now(),
  reviewed_at     timestamptz
);

create index identity_verifications_status_idx
  on public.identity_verifications (status, created_at);

-- Un mismo documento no puede verificar dos cuentas distintas.
create unique index identity_verifications_doc_unique
  on public.identity_verifications (doc_type, doc_number_hash)
  where status in ('en_revision', 'aprobada');

-- ---------------------------------------------------------------------
-- Auditoría (solo inserción)
-- ---------------------------------------------------------------------
create table public.audit_log (
  id         bigint generated always as identity primary key,
  actor_id   uuid,
  action     text not null,
  table_name text,
  row_id     text,
  reason     text,
  details    jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create function public.audit_log_is_append_only()
returns trigger language plpgsql as $$
begin
  raise exception 'audit_log es de solo inserción' using errcode = 'insufficient_privilege';
end $$;

create trigger audit_log_no_update
before update or delete on public.audit_log
for each row execute function public.audit_log_is_append_only();

create trigger audit_log_no_truncate
before truncate on public.audit_log
for each statement execute function public.audit_log_is_append_only();

-- ---------------------------------------------------------------------
-- Funciones auxiliares
-- ---------------------------------------------------------------------
create function public.has_role(_role public.app_role)
returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = _role
  );
$$;

create function public.is_staff()
returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role in ('soporte', 'administradora')
  );
$$;

create function public.write_audit(
  _action text, _table text, _row_id text, _reason text, _details jsonb default '{}'::jsonb
) returns void
language sql security definer set search_path = public as $$
  insert into public.audit_log (actor_id, action, table_name, row_id, reason, details)
  values (auth.uid(), _action, _table, _row_id, _reason, coalesce(_details, '{}'::jsonb));
$$;

create function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger profiles_touch
before update on public.profiles
for each row execute function public.touch_updated_at();

-- La edad mínima es 18 años (las menores nunca tienen cuenta).
create function public.enforce_adult_birthdate()
returns trigger language plpgsql as $$
begin
  if new.birthdate is not null and new.birthdate > (current_date - interval '18 years') then
    raise exception 'La usuaria debe ser mayor de 18 años'
      using errcode = 'check_violation';
  end if;
  return new;
end $$;

create trigger profiles_adult_only
before insert or update of birthdate on public.profiles
for each row execute function public.enforce_adult_birthdate();

-- ---------------------------------------------------------------------
-- Alta automática del perfil al registrarse en Supabase Auth
-- ---------------------------------------------------------------------
-- La app envía en raw_user_meta_data: {"app": "pasajeras" | "conductoras"}.
-- Solo se pueden autoasignar los roles pasajera o conductora; los roles
-- internos los asigna una administradora con grant_staff_role().
create function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _role public.app_role;
begin
  _role := case coalesce(new.raw_user_meta_data ->> 'app', 'pasajeras')
             when 'conductoras' then 'conductora'::public.app_role
             else 'pasajera'::public.app_role
           end;

  insert into public.profiles (id, phone, email)
  values (
    new.id,
    case when new.phone is null or new.phone = '' then null
         when left(new.phone, 1) = '+' then new.phone
         else '+' || new.phone end,
    nullif(new.email, '')
  );

  insert into public.user_roles (user_id, role) values (new.id, _role);
  return new;
end $$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------
-- Funciones RPC que usan las apps
-- ---------------------------------------------------------------------

-- Registrar (o revocar) un consentimiento.
create function public.record_consent(
  _purpose public.consent_purpose,
  _policy_version text,
  _granted boolean,
  _user_agent text default null
) returns bigint
language plpgsql security definer set search_path = public as $$
declare
  _id bigint;
begin
  if auth.uid() is null then
    raise exception 'Sesión requerida' using errcode = 'insufficient_privilege';
  end if;
  insert into public.consents (user_id, purpose, policy_version, granted, user_agent)
  values (auth.uid(), _purpose, _policy_version, _granted, left(_user_agent, 300))
  returning id into _id;
  return _id;
end $$;

-- Enviar la verificación de identidad. El número de documento se convierte
-- en hash aquí mismo con una sal que vive solo en el servidor.
create function public.submit_identity_verification(
  _doc_type public.document_type,
  _doc_number text,
  _doc_front_path text,
  _doc_back_path text,
  _selfie_path text
) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare
  _uid uuid := auth.uid();
  _clean text := upper(regexp_replace(_doc_number, '[^0-9A-Za-z]', '', 'g'));
  _salt text := coalesce(current_setting('app.doc_hash_salt', true), '');
  _id uuid;
begin
  if _uid is null then
    raise exception 'Sesión requerida' using errcode = 'insufficient_privilege';
  end if;
  if char_length(_clean) < 5 or char_length(_clean) > 15 then
    raise exception 'Número de documento inválido' using errcode = 'check_violation';
  end if;
  -- Las rutas de archivos deben estar dentro de la carpeta de la propia usuaria.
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

-- Revisar una verificación (administradora).
create function public.review_identity_verification(
  _verification_id uuid,
  _approve boolean,
  _notes text default null,
  _liveness_passed boolean default null
) returns void
language plpgsql security definer set search_path = public as $$
declare
  _user uuid;
begin
  if not public.has_role('administradora') then
    raise exception 'Solo una administradora puede revisar verificaciones'
      using errcode = 'insufficient_privilege';
  end if;

  update public.identity_verifications
     set status = case when _approve then 'aprobada' else 'rechazada' end::public.verification_status,
         reviewer_id = auth.uid(),
         review_notes = _notes,
         liveness_passed = coalesce(_liveness_passed, liveness_passed),
         reviewed_at = now()
   where id = _verification_id and status = 'en_revision'
  returning user_id into _user;

  if _user is null then
    raise exception 'Verificación no encontrada o ya revisada' using errcode = 'no_data_found';
  end if;
  if _user = auth.uid() then
    raise exception 'Nadie puede aprobar su propia verificación'
      using errcode = 'insufficient_privilege';
  end if;

  update public.profiles
     set verification_status = case when _approve then 'aprobada' else 'rechazada' end::public.verification_status
   where id = _user;

  perform public.write_audit(
    case when _approve then 'identity.approved' else 'identity.rejected' end,
    'identity_verifications', _verification_id::text, _notes);
end $$;

-- Asignar un rol interno (administradora).
create function public.grant_staff_role(_user_id uuid, _role public.app_role, _reason text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role('administradora') then
    raise exception 'Solo una administradora puede asignar roles'
      using errcode = 'insufficient_privilege';
  end if;
  if _reason is null or char_length(_reason) < 5 then
    raise exception 'Indica el motivo de la asignación' using errcode = 'check_violation';
  end if;
  insert into public.user_roles (user_id, role, granted_by)
  values (_user_id, _role, auth.uid())
  on conflict do nothing;
  perform public.write_audit('role.granted', 'user_roles', _user_id::text, _reason,
                             jsonb_build_object('role', _role));
end $$;

-- ---------------------------------------------------------------------
-- Privilegios y Row Level Security
-- ---------------------------------------------------------------------
alter table public.cities                 enable row level security;
alter table public.profiles               enable row level security;
alter table public.user_roles             enable row level security;
alter table public.consents               enable row level security;
alter table public.emergency_contacts     enable row level security;
alter table public.identity_verifications enable row level security;
alter table public.audit_log              enable row level security;

revoke all on public.cities, public.profiles, public.user_roles, public.consents,
              public.emergency_contacts, public.identity_verifications, public.audit_log
  from anon, authenticated;
revoke all on public.current_consents from anon, authenticated;

-- Ciudades: lectura para cualquiera con sesión.
grant select on public.cities to authenticated;
create policy cities_read on public.cities for select to authenticated using (true);

-- Perfiles: cada una ve y edita lo suyo; soporte y administradoras ven todo.
grant select on public.profiles to authenticated;
grant update (full_name, email, birthdate, city_id, photo_path) on public.profiles to authenticated;
create policy profiles_select_own on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_staff());
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Roles: cada una ve los suyos; administradoras ven todos. Sin escritura directa.
grant select on public.user_roles to authenticated;
create policy user_roles_select on public.user_roles for select to authenticated
  using (user_id = auth.uid() or public.has_role('administradora'));

-- Consentimientos: lectura propia (escritura solo por record_consent()).
grant select on public.consents, public.current_consents to authenticated;
create policy consents_select on public.consents for select to authenticated
  using (user_id = auth.uid() or public.has_role('administradora'));

-- Contactos de emergencia: CRUD propio; soporte puede leerlos para atender un SOS.
grant select, insert, update, delete on public.emergency_contacts to authenticated;
create policy contacts_select on public.emergency_contacts for select to authenticated
  using (user_id = auth.uid() or public.is_staff());
create policy contacts_insert on public.emergency_contacts for insert to authenticated
  with check (user_id = auth.uid());
create policy contacts_update on public.emergency_contacts for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy contacts_delete on public.emergency_contacts for delete to authenticated
  using (user_id = auth.uid());

-- Verificaciones: lectura propia y de administradoras (escritura solo por RPC).
grant select on public.identity_verifications to authenticated;
create policy verifications_select on public.identity_verifications for select to authenticated
  using (user_id = auth.uid() or public.has_role('administradora'));

-- Auditoría: solo auditoras y administradoras leen; nadie escribe directo.
grant select on public.audit_log to authenticated;
create policy audit_select on public.audit_log for select to authenticated
  using (public.has_role('auditora') or public.has_role('administradora'));

-- Las funciones RPC: solo usuarias con sesión.
revoke execute on function
  public.record_consent(public.consent_purpose, text, boolean, text),
  public.submit_identity_verification(public.document_type, text, text, text, text),
  public.review_identity_verification(uuid, boolean, text, boolean),
  public.grant_staff_role(uuid, public.app_role, text),
  public.write_audit(text, text, text, text, jsonb),
  public.has_role(public.app_role),
  public.is_staff()
from public, anon;

grant execute on function
  public.record_consent(public.consent_purpose, text, boolean, text),
  public.submit_identity_verification(public.document_type, text, text, text, text),
  public.review_identity_verification(uuid, boolean, text, boolean),
  public.grant_staff_role(uuid, public.app_role, text),
  public.has_role(public.app_role),
  public.is_staff()
to authenticated;
-- write_audit no se expone: solo la usan otras funciones del servidor.
