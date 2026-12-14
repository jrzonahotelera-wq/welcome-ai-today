# Supabase - Welcome AI Today (MVP)

1. Abre Supabase > SQL Editor (proyecto `xobzwamvhgxtwbhyxsvi`).
2. Ejecuta `schema.sql` completo (tablas, RLS, politicas, vista `welcome_calls_kpis_hoy`). Es idempotente.
3. Ejecuta `seed.sql` (8 llamadas ficticias; usa `on conflict (call_id) do nothing`).
4. Crea usuarios en Authentication > Users (email + password).
5. Por cada usuario, inserta su fila en `profiles` con el `id` de Auth, por ejemplo:
   `insert into public.profiles (id, role, sales_room, zone) values ('<uuid>', 'gerente_sala', 'Sala 3', 'Norte');`
6. Roles: `gerente_sala` (requiere `sales_room`), `director_zona` (requiere `zone`), `direccion_general` y `admin` (ven todo).
7. Sin fila en `profiles` un usuario autenticado NO ve ninguna llamada; `anon` nunca ve nada.
8. El dashboard usa la anon key + sesion de login; solo puede actualizar `followup_*`. La escritura de llamadas es solo via service_role (Edge Function).
9. La vista `welcome_calls_kpis_hoy` usa `security_invoker`, asi que los KPIs respetan el rol de quien consulta.
10. Los datos de seed son ficticios; borra con `delete from public.welcome_calls where call_id like 'demo_%';` antes de produccion.
