-- Pruebas de la etapa 4: perfiles, roles, consentimientos, verificación,
-- contactos de emergencia y auditoría. Cada bloque falla con una
-- excepción si la regla no se cumple. Ejecutar con: scripts/test-db.sh
\set ON_ERROR_STOP on
\set QUIET on

create schema if not exists test;
grant usage on schema test to anon, authenticated;

create function test.expect_error(_sql text, _errcode text, _label text)
returns void language plpgsql as $$
begin
  begin
    execute _sql;
  exception when others then
    if sqlstate = _errcode then
      raise notice 'OK  %', _label;
      return;
    end if;
    raise exception 'FALLO % (se esperaba %, llegó % %)', _label, _errcode, sqlstate, sqlerrm;
  end;
  raise exception 'FALLO % (no hubo error)', _label;
end $$;

create function test.ok(_cond boolean, _label text)
returns void language plpgsql as $$
begin
  if _cond is not true then
    raise exception 'FALLO %', _label;
  end if;
  raise notice 'OK  %', _label;
end $$;

grant execute on all functions in schema test to anon, authenticated;

create function test.login(_uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', _uid, 'role', 'authenticated')::text, false);
$$;
grant execute on function test.login(uuid) to anon, authenticated;

-- ---------------------------------------------------------------------
-- Datos de prueba (como superusuaria, igual que hace Supabase Auth)
-- ---------------------------------------------------------------------
insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', '573001112233', '{"app":"pasajeras"}'),
  ('00000000-0000-0000-0000-00000000000b', '+573004445566', '{"app":"conductoras"}'),
  ('00000000-0000-0000-0000-00000000000c', '+573007778899', '{"app":"pasajeras"}'),
  ('00000000-0000-0000-0000-00000000000d', null, '{"app":"admin"}');
-- d intenta colarse con un metadato raro: debe quedar como pasajera.

insert into public.user_roles (user_id, role) values
  ('00000000-0000-0000-0000-00000000000c', 'administradora');

select test.ok((select count(*) = 4 from public.profiles), 'se crea un perfil por cada registro');
select test.ok((select phone = '+573001112233' from public.profiles
                where id = '00000000-0000-0000-0000-00000000000a'), 'el celular se normaliza con +');
select test.ok((select role = 'conductora' from public.user_roles
                where user_id = '00000000-0000-0000-0000-00000000000b'), 'la app de conductoras asigna el rol conductora');
select test.ok((select array_agg(role) = array['pasajera']::public.app_role[] from public.user_roles
                where user_id = '00000000-0000-0000-0000-00000000000d'), 'un metadato desconocido no da roles internos');
select test.ok((select count(*) = 1 from public.cities where name = 'Pasto' and enabled_modes = array['taxi']),
               'Pasto arranca solo con la modalidad taxi (modelo híbrido)');

-- ---------------------------------------------------------------------
-- Visitante sin sesión
-- ---------------------------------------------------------------------
set role anon;
select test.expect_error('select * from public.profiles', '42501', 'sin sesión no se leen perfiles');
select test.expect_error($$select public.record_consent('politica_tratamiento_datos', 'v1', true)$$,
                         '42501', 'sin sesión no se registran consentimientos');
reset role;

-- ---------------------------------------------------------------------
-- Pasajera A
-- ---------------------------------------------------------------------
set role authenticated;
select test.login('00000000-0000-0000-0000-00000000000a');

select test.ok((select count(*) = 1 from public.profiles), 'la pasajera solo ve su propio perfil');
select test.ok((select count(*) = 0 from public.user_roles where role = 'administradora'), 'la pasajera no ve roles ajenos');

update public.profiles set full_name = 'Ana Lucía Pérez', birthdate = '1990-05-10'
 where id = '00000000-0000-0000-0000-00000000000a';
select test.ok((select full_name = 'Ana Lucía Pérez' from public.profiles), 'la pasajera edita su nombre');

select test.expect_error($$update public.profiles set verification_status = 'aprobada'$$,
                         '42501', 'la pasajera no puede aprobarse a sí misma');
select test.expect_error($$update public.profiles set birthdate = current_date - interval '15 years'$$,
                         '23514', 'no se aceptan menores de 18 años como usuarias');
select test.expect_error($$insert into public.user_roles values (auth.uid(), 'administradora', null, now())$$,
                         '42501', 'la pasajera no puede darse roles');
select test.expect_error($$insert into public.consents (user_id, purpose, policy_version, granted)
                           values (auth.uid(), 'datos_biometricos', 'v1', true)$$,
                         '42501', 'los consentimientos solo entran por la función record_consent');

-- Verificación sin consentimiento biométrico: rechazada.
select test.expect_error($$select public.submit_identity_verification('CC', '1.085.123.456',
   '00000000-0000-0000-0000-00000000000a/f.jpg', '00000000-0000-0000-0000-00000000000a/r.jpg',
   '00000000-0000-0000-0000-00000000000a/s.jpg')$$,
  '42501', 'sin autorización de datos biométricos no hay verificación');

select public.record_consent('politica_tratamiento_datos', 'v1', true, 'test');
select public.record_consent('datos_biometricos', 'v1', true, 'test');

select test.expect_error($$select public.submit_identity_verification('CC', '1085123456',
   '00000000-0000-0000-0000-00000000000b/f.jpg', '00000000-0000-0000-0000-00000000000a/r.jpg',
   '00000000-0000-0000-0000-00000000000a/s.jpg')$$,
  '42501', 'no se pueden usar archivos de otra usuaria');

select public.submit_identity_verification('CC', '1.085.123.456',
   '00000000-0000-0000-0000-00000000000a/f.jpg', '00000000-0000-0000-0000-00000000000a/r.jpg',
   '00000000-0000-0000-0000-00000000000a/s.jpg');

select test.ok((select verification_status = 'en_revision' from public.profiles), 'al enviar documentos queda en revisión');
select test.ok((select doc_last4 = '3456' and doc_number_hash !~ '1085123456' from public.identity_verifications),
               'el número de cédula no se guarda en claro');
select test.expect_error($$select public.submit_identity_verification('CC', '1085123456',
   '00000000-0000-0000-0000-00000000000a/f.jpg', '00000000-0000-0000-0000-00000000000a/r.jpg',
   '00000000-0000-0000-0000-00000000000a/s.jpg')$$,
  '23505', 'no se envía una segunda verificación mientras hay una en revisión');
select test.expect_error($$select public.review_identity_verification(
   (select id from public.identity_verifications limit 1), true)$$,
  '42501', 'la pasajera no puede revisar verificaciones');
select test.ok((select count(*) = 0 from public.audit_log), 'la pasajera no lee la auditoría');

-- Revocar un consentimiento deja historia y cambia el estado vigente.
select public.record_consent('comunicaciones_comerciales', 'v1', true);
select public.record_consent('comunicaciones_comerciales', 'v1', false);
select test.ok((select not granted from public.current_consents where purpose = 'comunicaciones_comerciales'),
               'la revocatoria queda como estado vigente');
select test.ok((select count(*) = 2 from public.consents where purpose = 'comunicaciones_comerciales'),
               'la historia de consentimientos se conserva');

-- Contactos de emergencia: máximo 5.
insert into public.emergency_contacts (user_id, full_name, phone) values
  (auth.uid(), 'Mamá', '+573101000001'), (auth.uid(), 'Hermana', '+573101000002'),
  (auth.uid(), 'Amiga', '+573101000003'), (auth.uid(), 'Tía', '+573101000004'),
  (auth.uid(), 'Prima', '+573101000005');
select test.expect_error($$insert into public.emergency_contacts (user_id, full_name, phone)
                           values (auth.uid(), 'Vecina', '+573101000006')$$,
                         '23514', 'máximo 5 contactos de emergencia');
select test.expect_error($$insert into public.emergency_contacts (user_id, full_name, phone)
                           values ('00000000-0000-0000-0000-00000000000b', 'X', '+573101000009')$$,
                         '42501', 'no se crean contactos a nombre de otra usuaria');
reset role;

-- ---------------------------------------------------------------------
-- Conductora B
-- ---------------------------------------------------------------------
set role authenticated;
select test.login('00000000-0000-0000-0000-00000000000b');
select test.ok((select count(*) = 0 from public.emergency_contacts), 'la conductora no ve contactos de la pasajera');
select test.ok((select count(*) = 0 from public.identity_verifications), 'la conductora no ve verificaciones ajenas');
reset role;

-- ---------------------------------------------------------------------
-- Administradora C
-- ---------------------------------------------------------------------
set role authenticated;
select test.login('00000000-0000-0000-0000-00000000000c');
select test.ok((select count(*) = 4 from public.profiles), 'la administradora ve todos los perfiles');
select public.review_identity_verification(
  (select id from public.identity_verifications where user_id = '00000000-0000-0000-0000-00000000000a'),
  true, 'Documentos legibles, selfie coincide', true);
select test.ok((select verification_status = 'aprobada' from public.profiles
                where id = '00000000-0000-0000-0000-00000000000a'), 'la administradora aprueba la verificación');
select test.ok((select count(*) = 2 from public.audit_log
                where action in ('identity.submitted', 'identity.approved')), 'envío y aprobación quedan auditados');
select test.expect_error($$select public.grant_staff_role('00000000-0000-0000-0000-00000000000b', 'soporte', '')$$,
                         '23514', 'asignar un rol exige motivo');
select public.grant_staff_role('00000000-0000-0000-0000-00000000000b', 'soporte', 'Turno central piloto');
select test.ok((select count(*) = 1 from public.audit_log where action = 'role.granted'), 'la asignación de rol queda auditada');
reset role;

-- La conductora B ya es soporte: ahora puede leer contactos (para atender un SOS).
set role authenticated;
select test.login('00000000-0000-0000-0000-00000000000b');
select test.ok((select count(*) = 5 from public.emergency_contacts), 'soporte puede leer contactos para atender un SOS');

-- La misma cédula no puede verificar una segunda cuenta.
select public.record_consent('datos_biometricos', 'v1', true);
select test.expect_error($$select public.submit_identity_verification('CC', '1085123456',
   '00000000-0000-0000-0000-00000000000b/f.jpg', '00000000-0000-0000-0000-00000000000b/r.jpg',
   '00000000-0000-0000-0000-00000000000b/s.jpg')$$,
  '23505', 'una cédula ya verificada no sirve para otra cuenta');
reset role;

-- ---------------------------------------------------------------------
-- Auditoría inmutable (ni siquiera la superusuaria la modifica)
-- ---------------------------------------------------------------------
select test.expect_error('update public.audit_log set reason = null', '42501', 'la auditoría no se puede editar');
select test.expect_error('delete from public.audit_log', '42501', 'la auditoría no se puede borrar');
select test.expect_error('truncate public.audit_log', '42501', 'la auditoría no se puede vaciar');

-- Funciones internas no se pueden llamar por RPC.
set role authenticated;
select test.expect_error('select public.handle_new_user()', '42501', 'handle_new_user no se expone por RPC');
select test.expect_error('select private.doc_hash_salt()', '42501', 'la sal no es accesible para usuarias');
reset role;

\echo 'Todas las pruebas de identidad pasaron'
