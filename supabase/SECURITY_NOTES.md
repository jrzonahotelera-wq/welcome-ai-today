# Seguridad - funciones en `public` (ejecutar `security_hardening.sql`)

Orden: schema.sql, marketing_schema.sql / marketing_real_migration.sql, opc_flow.sql, **security_hardening.sql** (idempotente; re-ejecutar tras cada SQL que cree funciones). Su SELECT final muestra `has_function_privilege` por funcion: `anon` debe ser `false` en todas.

| Funcion | Tipo | Usada por | authenticated |
|---|---|---|---|
| mkt_opc_create_couple, mkt_opc_my_couples, mkt_checkin_by_qr, mkt_send_premanifest | definer | RPC de app/opc.html y app/operacion.html | si (validan rol dentro) |
| can_see_call, mkt_can_see_hotel, mkt_can_checkin_hotel, mkt_can_see_sales, mkt_my_opc_id | definer | politicas RLS | si (obligatorio) |
| mkt_room_for, mkt_hotel_name, mkt_opc_name, mkt_sender_label (panel_fixes.sql) | definer | politicas y vistas `security_invoker` (corren con el rol del usuario) | si (obligatorio) |
| rls_auto_enable | definer (Supabase) | event trigger (corre como su dueno) | **no**, ni anon ni PUBLIC |

Todas con `search_path=''` y nombres calificados. Probado en PGlite: mismos conteos por rol antes/despues, RPC OK, anon sin lectura ni EXECUTE.

## Paso manual: Leaked password protection
Dashboard > Authentication > Sign In / Providers > Email (Password) > **Prevent use of leaked passwords** (HaveIBeenPwned). Solo disponible en plan **Pro** o superior; en Free no se puede activar (el aviso del asesor se queda).

## No se pudo cerrar
- Las 13 funciones (RPC y helpers) siguen listadas por el asesor siguen apareciendo como "SECURITY DEFINER ejecutable por authenticated": es intencional. Revocar EXECUTE rompe RLS y vistas ("permission denied for function"). Cerrarlo del todo exigiria moverlas a un schema no expuesto y reescribir politicas/vistas (cambio mayor, no hecho).
- Efecto: un usuario logueado puede llamar `mkt_hotel_name(uuid)`, `mkt_opc_name(uuid)`, `mkt_room_for(...)` por REST y leer nombres de hotel/OPC por uuid (uuid no adivinables; solo nombres). Los `mkt_can_*`/`can_see_call` solo revelan su propio acceso.
- Funciones futuras: PUBLIC tiene EXECUTE por defecto; no se cambio el default global (rompe extensiones). Cada funcion nueva debe llevar `revoke all ... from public, anon`.
- No se pudo probar contra el Supabase real (solo PGlite con roles simulados); si el asesor lista una funcion fuera de esta tabla, el script avisa con NOTICE y le quita EXECUTE a anon/authenticated.
