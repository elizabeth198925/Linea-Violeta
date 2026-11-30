# Línea Violeta

Plataforma de transporte seguro para mujeres y niños. Arranca en Pasto (Nariño, Colombia).

- Las pasajeras y las conductoras son mujeres verificadas.
- Los menores nunca tienen cuenta propia. Viajan bajo la cuenta de su madre, padre o tutor, con códigos de entrega y recepción.
- Documento de diseño (etapas 1 a 3, revisión legal, costos): [Línea Violeta: Documentación etapas 1 a 3 y revisión legal](https://claude.ai/artifact/Tcv5Hp8c7CtG1jsawxv2Wq)

## Modelo de operación: híbrido

La plataforma se construye completa, con negociación de tarifa tipo inDrive. La modalidad de cada ciudad se configura en la tabla `cities.enabled_modes`:

| Modalidad | Estado en Pasto | Motivo |
| --- | --- | --- |
| `taxi` | Activa | Servicio público individual habilitado |
| `especial` | Apagada | Requiere alianza con una empresa de servicio especial (rutas escolares) |
| `particular` | Apagada | En noviembre de 2026 no está autorizada en Colombia. Se enciende si la ley cambia |

## Estructura

```
apps/pasajeras/      App Flutter de pasajeras (Android e iOS)
apps/conductoras/    App Flutter de conductoras (etapa 6)
packages/lv_core/    Código compartido: tema, validaciones, autenticación
supabase/migrations/ Base de datos PostgreSQL (se aplica en Supabase)
supabase/tests/      Pruebas de la base de datos
scripts/             Utilidades (pruebas de la base de datos)
```

## Etapas

| # | Etapa | Estado |
| --- | --- | --- |
| 1 a 3 | Análisis, arquitectura y diseño | Entregado (ver documento) |
| 4 | Registro y autenticación | En revisión |
| 5 | Módulo de pasajeras | Pendiente |
| 6 | Módulo de conductoras | Pendiente |
| 7 | Solicitud y negociación de viajes | Pendiente |
| 8 | Mapas y geolocalización | Pendiente |
| 9 | Módulo de menores | Pendiente |
| 10 | Seguridad | Pendiente |
| 11 | Panel administrativo | Pendiente |
| 12 | Piloto en Pasto | Pendiente |

## Probar la base de datos

Requiere PostgreSQL 15 o superior y `psql`. No necesita una cuenta de Supabase: el script simula lo mínimo de Supabase (`auth.users`, `auth.uid()`, roles).

```bash
DATABASE_URL=postgres://postgres:postgres@localhost:5432/postgres scripts/test-db.sh
```

## Probar las apps

Requiere Flutter 3.50 o superior.

```bash
cd packages/lv_core && flutter test
cd apps/pasajeras && flutter test
```

Las pruebas usan un repositorio de autenticación falso, así que no se conectan a ningún servicio.

## Ejecutar la app contra Supabase (cuando se apruebe)

Todavía no se ha creado ningún proyecto de Supabase. Cuando se apruebe:

1. Crear un proyecto gratuito en Supabase, en la región más cercana disponible.
2. Aplicar las migraciones de `supabase/migrations` en orden.
3. Definir la sal del hash de documentos: la migración 300 la genera sola en Supabase Vault. En local se usa:
   `alter database postgres set app.doc_hash_salt = '<valor-secreto-largo>';`
4. Activar el ingreso por teléfono en Authentication. El envío real de SMS necesita un proveedor (Twilio, MessageBird, Vonage), **que tiene costo y requiere aprobación**. Para desarrollo se pueden usar los números de prueba con código fijo de Supabase.
5. Crear `apps/pasajeras/env.json` (está en `.gitignore`):
   ```json
   {"SUPABASE_URL": "https://<proyecto>.supabase.co", "SUPABASE_PUBLISHABLE_KEY": "<clave publicable>"}
   ```
6. `cd apps/pasajeras && flutter run --dart-define-from-file=env.json`

## Reglas de seguridad de la etapa 4

- Toda tabla tiene Row Level Security. Cada usuaria ve solo sus datos. Soporte y administradoras ven lo necesario para atender.
- Nadie puede aprobar su propia identidad ni darse roles. La verificación solo cambia mediante `review_identity_verification()`, que exige el rol de administradora y queda auditada.
- El número de cédula se guarda como hash con sal. Solo se conservan los últimos 4 dígitos para mostrarlos.
- Sin autorización expresa de datos biométricos (Ley 1581 de 2012, art. 6) no se puede enviar la selfie.
- Los consentimientos no se borran. Revocar uno agrega una fila nueva, y la vista `current_consents` muestra el estado vigente.
- `audit_log` es de solo inserción: no se puede editar, borrar ni vaciar.
- Las cuentas son solo para mayores de 18 años, y la regla se valida en la app y en la base de datos.
