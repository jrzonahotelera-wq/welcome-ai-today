-- Welcome AI Today - Endurecimiento de funciones en public (asesor de seguridad de Supabase)
-- Idempotente. Ejecutar DESPUES de schema.sql, marketing_schema.sql (o marketing_real_migration.sql) y opc_flow.sql.
-- No toca tablas, politicas ni vistas. Ver SECURITY_NOTES.md.
--
-- Reglas:
--  * anon: NINGUNA funcion de public (ni PUBLIC, que lo hereda).
--  * authenticated conserva EXECUTE solo en:
--      - RPC que llaman las paginas: mkt_opc_create_couple, mkt_opc_my_couples, mkt_checkin_by_qr, mkt_send_premanifest
--      - helpers que evaluan las politicas RLS / vistas security_invoker (se ejecutan CON el rol del usuario,
--        asi que sin EXECUTE las consultas fallarian con "permission denied for function"):
--          can_see_call, mkt_can_see_hotel, mkt_can_checkin_hotel, mkt_can_see_sales,
--          mkt_room_for, mkt_hotel_name, mkt_opc_name, mkt_my_opc_id, mkt_sender_label (panel_fixes.sql)
--  * rls_auto_enable() (trigger de evento de Supabase): sin EXECUTE para nadie salvo su dueno; el event trigger
--    corre como su dueno, asi que sigue funcionando.
--  * search_path vacio en todas las funciones propias (todas ya usan nombres calificados).

-- 1. Funciones propias: search_path vacio + permisos
do $$
declare
  f record;
  v_rpc  text[] := array['mkt_opc_create_couple','mkt_opc_my_couples','mkt_checkin_by_qr','mkt_send_premanifest'];
  v_help text[] := array['can_see_call','mkt_can_see_hotel','mkt_can_checkin_hotel','mkt_can_see_sales',
                         'mkt_room_for','mkt_hotel_name','mkt_opc_name','mkt_my_opc_id','mkt_sender_label'];
begin
  for f in
    select p.oid, p.proname, p.oid::regprocedure as sig
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prokind = 'f'
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')  -- no de extensiones
  loop
    -- rls_auto_enable u otras funciones ajenas: solo se cierra el acceso, no se altera su cuerpo
    if f.proname = any (v_rpc || v_help) then
      execute format('alter function %s set search_path = ''''', f.sig);
    end if;

    execute format('revoke all on function %s from public, anon, authenticated', f.sig);

    if f.proname = any (v_rpc || v_help) then
      execute format('grant execute on function %s to authenticated', f.sig);
    elsif f.proname <> 'rls_auto_enable' then
      raise notice 'Funcion no reconocida %: sin EXECUTE para anon/authenticated. Si una politica o la app la usa, ejecuta: grant execute on function % to authenticated;', f.sig, f.sig;
    end if;
  end loop;
end $$;

-- 2. Funciones futuras: Postgres da EXECUTE a PUBLIC por defecto (y Supabase a anon/authenticated).
--    No se cambia el default global (romperia funciones de extensiones). Toda funcion nueva en public debe
--    llevar `revoke all on function ... from public, anon;` (como en opc_flow.sql); la consulta de abajo la delata.

-- 3. Verificacion: has_function_privilege por funcion y rol
--    Esperado: anon = false siempre; authenticated = true solo en RPC y helpers; rls_auto_enable = false/false.
select p.oid::regprocedure                               as funcion,
       case when p.prosecdef then 'definer' else 'invoker' end as seguridad,
       coalesce(array_to_string(p.proconfig, ','), '(sin search_path!)') as config,
       has_function_privilege('anon',          p.oid, 'execute') as anon,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.prokind = 'f'
  and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
order by 1;
