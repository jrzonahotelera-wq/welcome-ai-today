// MODO DEMO del panel (?demo=1): cliente Supabase FALSO con hoteles REALES y parejas, OPCs y ventas de ejemplo.
// No hace red ni guarda nada. Se carga solo cuando la URL trae ?demo=1.
(function(){
  let seed = 20261222;
  const rnd = () => { seed = (seed * 1664525 + 1013904223) % 4294967296; return seed / 4294967296; };
  const ri = (a,b) => Math.floor(a + rnd()*(b-a+1));
  const pick = a => a[Math.floor(rnd()*a.length)];
  const ymd = d => d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0');

  // Hoteles REALES del grupo (11 con sala de ventas + 10 que solo mandan parejas) y sus rutas.
  const salas = [
    ['Secrets Mirabel','Norte','Cancún'],['Hyatt Ziva Cancún','Norte','Cancún'],['Secrets Playa Blanca','Norte','Isla Mujeres'],
    ['Dreams Playa Mujeres','Norte','Playa Mujeres'],['Dreams Natura','Norte','Cancún'],['Secrets Impression Isla Mujeres','Norte','Isla Mujeres'],
    ['Secrets Maroma','Norte','Riviera Maya'],
    ['Secrets Moxché','Sur','Playa del Carmen'],['Secrets Akumal','Sur','Akumal'],['Dreams Tulum','Sur','Tulum'],['Secrets Aura Cozumel','Sur','Cozumel']];
  const solos = [
    ['Hyatt Vivid','Sur','Playa del Carmen'],['Now Jade','Norte','Riviera Maya'],['Dreams Sapphire','Norte','Riviera Maya'],
    ['Hyatt Zilara','Norte','Cancún'],['Dreams Puerto Aventuras','Sur','Puerto Aventuras'],['Secrets Tulum','Sur','Tulum'],
    ['Dreams Cozumel','Sur','Cozumel'],['Secrets Cozumel','Sur','Cozumel'],['Dreams Sands','Norte','Cancún'],['Breathless Riviera Cancún','Norte','Cancún']];
  const mgr = ['Laura Méndez','Carlos Ibarra','Sofía Rangel','Diego Salazar','Paola Núñez','Héctor Vargas','Andrea Cruz','Iván Montes'];
  const hotels = [];
  salas.forEach((s,i)=>hotels.push({id:'h'+(i+1),name:s[0],zone:s[1],city:s[2],has_sales_room:true,marketing_manager_name:pick(mgr)}));
  solos.forEach((s,i)=>hotels.push({id:'h'+(12+i),name:s[0],zone:s[1],city:s[2],has_sales_room:false,marketing_manager_name:pick(mgr)}));
  hotels.sort((a,b)=>a.name.localeCompare(b.name,'es'));
  const rooms = hotels.filter(h=>h.has_sales_room);
  const H = n => hotels.find(h=>h.name===n);
  const routes = [], roomOf = {};
  rooms.forEach(h=>{ roomOf[h.id]=h.id; routes.push({origin_hotel_id:h.id, room_hotel_id:h.id}); });
  const link = (o, rs) => rs.forEach((r,i)=>{ routes.push({origin_hotel_id:H(o).id, room_hotel_id:H(r).id}); if(i===0) roomOf[H(o).id]=H(r).id; });
  ['Hyatt Vivid','Now Jade','Dreams Sapphire','Hyatt Zilara'].forEach(o=>link(o,['Secrets Moxché']));
  routes.push({origin_hotel_id:H('Hyatt Ziva Cancún').id, room_hotel_id:H('Secrets Moxché').id});
  link('Dreams Puerto Aventuras',['Secrets Akumal','Dreams Tulum']); link('Secrets Tulum',['Dreams Tulum','Secrets Akumal']);
  link('Dreams Cozumel',['Secrets Aura Cozumel']); link('Secrets Cozumel',['Secrets Aura Cozumel']);
  link('Dreams Sands',['Dreams Playa Mujeres','Dreams Natura']); link('Breathless Riviera Cancún',['Secrets Mirabel','Secrets Playa Blanca']);

  const first = ['Ana','Luis','María','José','Carla','Jorge','Daniela','Miguel','Fernanda','Ricardo','Valeria','Alejandro','Gabriela','Pablo','Mariana','Omar','Karla','Raúl','Lucía','Eduardo','Brenda','Hugo','Natalia','Adrián','Itzel','Rodrigo','Camila','Sergio','Yazmín','Tomás'];
  const last = ['García','Hernández','López','Martínez','González','Pérez','Rodríguez','Sánchez','Ramírez','Torres','Flores','Rivera','Gómez','Díaz','Reyes','Morales','Cruz','Ortiz','Gutiérrez','Chávez','Ramos','Mendoza','Aguilar','Castillo','Vega','Navarro','Herrera','Medina'];
  const nm = () => pick(first)+' '+pick(last)+' '+pick(last);

  // OPCs: 219
  const opcs = [];
  for(let i=0;i<219;i++){
    const h = hotels[i % hotels.length];
    opcs.push({id:'o'+(i+1), name:nm(), hotel_id:h.id, active: rnd()>0.07});
  }
  // Parejas: 7 días (~60 al día, como la operación real). Pasados: ~13% cancelan, ~6% no-show, el resto llega.
  const couples = [];
  const now = new Date();
  const active = opcs.filter(o=>o.active);
  for(let d=0; d<7; d++){
    const day = new Date(now); day.setDate(day.getDate()-d);
    const n = ri(190,215);   // ~15 parejas entran a cada sala por dia (12 a 20), ~80% llegan
    for(let i=0;i<n;i++){
      // Primero la sala (reparto parejo); ~80% vienen del propio hotel de la sala y ~20% de hoteles que solo mandan parejas.
      const W = {'Secrets Moxché':3,'Secrets Akumal':1.9,'Dreams Natura':1.6,'Secrets Mirabel':1.8,'Secrets Maroma':1.8,'Secrets Playa Blanca':1.8,'Hyatt Ziva Cancún':0.5}, tw = rooms.reduce((a,z)=>a+(W[z.name]||1),0); let ww = rnd()*tw, room = rooms[0]; for(const z of rooms){ ww -= (W[z.name]||1); if(ww<=0){ room = z; break; } }
      const feeders = hotels.filter(z=>!z.has_sales_room && roomOf[z.id]===room.id);
      const h = (feeders.length && rnd()<0.2) ? pick(feeders) : room;
      const o = pick(active.filter(z=>z.hotel_id===h.id).length ? active.filter(z=>z.hotel_id===h.id) : active);
      let st; const x = rnd();
      if(d===0){ st = x<0.04?'invitada': x<0.14?'confirmada': x<0.24?'llego_restaurante': x<0.88?'llego_sala':'cancelada'; }
      else { st = x<0.13?'cancelada': x<0.19?'no_show': 'llego_sala'; }
      const t = new Date(day); t.setHours(ri(7,9), ri(0,59), 0, 0);
      const c = {id:'c'+d+'_'+i, hotel_id:h.id, opc_id:o.id, guest_name:nm(), status:st,
        tour_date:ymd(day), created_at:new Date(day.getTime()-86400000).toISOString(), room_hotel_id: roomOf[h.id],
        restaurant_checkin_at:null, hostess_checkin_at:null, qualified:null,
        tour_time:pick(['8:00','10:00','12:00']), is_quiniela:rnd()<0.05, origen:rnd()<0.33?'qr_opc':'opc_persona', partner_name:pick(first)+' '+pick(last)};
      if(st==='llego_restaurante'||st==='llego_sala'){ c.restaurant_checkin_at=t.toISOString(); }
      if(st==='llego_sala'){ const u=new Date(t.getTime()+ri(40,90)*60000); c.hostess_checkin_at=u.toISOString(); c.qualified = rnd()>0.3; }
      couples.push(c);
    }
  }
  // Métricas por OPC (hoy / mes / año) DERIVADAS de las parejas, para que todo cuadre.
  // Cierre por sala entre 17% y 25% (promedio ~21%); ticket 15,000-25,000 USD.
  const closeRate = {}; rooms.forEach(r=>closeRate[r.id]=0.17+rnd()*0.08);
  const P = ['hoy','mes','anio'], mult = {hoy:1, mes:now.getDate()/7, anio:Math.max(1,Math.round((now-new Date(now.getFullYear(),0,0))/86400000))/7};
  const todayStr = ymd(now); const carry = {hoy:{},mes:{},anio:{}};
  const mOpc = opcs.map(o=>{
    const h = hotels.find(x=>x.id===o.hotel_id), room = roomOf[h.id];
    const mine = couples.filter(c=>c.opc_id===o.id);
    const r = {opc_id:o.id, opc:o.name, hotel_id:o.hotel_id, hotel:h.name};
    const w = {inv:0, ent:0, q:0};
    P.forEach(p=>{
      const set = p==='hoy' ? mine.filter(c=>c.tour_date===todayStr) : mine;
      const inv = set.filter(c=>c.status!=='cancelada').length;
      const ent = set.filter(c=>c.status==='llego_sala').length;
      const q = set.filter(c=>c.status==='llego_sala' && c.qualified).length;
      const k = mult[p];
      const I = Math.round(inv*k), E = Math.round(ent*k), Q = Math.round(q*k);
      const ck = p==="hoy" ? "_all" : room; carry[p][ck] = (carry[p][ck]||0) + E*closeRate[room]; const ven = Math.floor(carry[p][ck]+0.5); carry[p][ck] -= ven;
      const vol = ven*ri(15000,25000);
      r['invitadas_'+p]=I; r['entraron_'+p]=E; r['q_'+p]=Q; r['ventas_'+p]=ven; r['volumen_usd_'+p]=vol;
      r['penetracion_pct_'+p]= I? Math.round(E/I*1000)/10 : null;
      r['cierre_pct_'+p]= E? Math.round(ven/E*1000)/10 : null;
      r['vpg_'+p]= E? vol/E : null;
    });
    return r;
  });
  // 'Hoy' tiene pocas parejas: se ajustan las ventas por zona para que el cierre de hoy caiga en 17-25% (como el del mes).
  (function fixHoy(){
    const zoneOf = r => { const rm = hotels.find(h=>h.id===roomOf[r.hotel_id]) || hotels.find(h=>h.id===r.hotel_id); return rm.zone; };
    ['Norte','Sur'].forEach((z,zi)=>{
      const rs = mOpc.filter(r=>zoneOf(r)===z && r.entraron_hoy>0);
      const E = rs.reduce((a,r)=>a+r.entraron_hoy,0); if(!E) return;
      let target = Math.round(E*(0.20+0.02*zi)), cur = rs.reduce((a,r)=>a+r.ventas_hoy,0), guard = 0;
      while(cur!==target && guard++<500){
        const r = rs[(guard*7)%rs.length];
        if(cur<target && r.ventas_hoy < r.entraron_hoy){ r.ventas_hoy++; cur++; }
        else if(cur>target && r.ventas_hoy>0){ r.ventas_hoy--; cur--; }
      }
      rs.forEach(r=>{ r.volumen_usd_hoy = r.ventas_hoy*ri(15000,25000); r.cierre_pct_hoy = Math.round(r.ventas_hoy/r.entraron_hoy*1000)/10; r.vpg_hoy = r.volumen_usd_hoy/r.entraron_hoy; });
    });
  })();
  // Volumen mensual por sala (USD, mes completo): promedio de los rangos que dio Dirección. Las demás salas quedan con su valor natural.
  (function fixVolumen(){
    const T = {'Secrets Moxché':5.5e6,'Secrets Akumal':3.7e6,'Dreams Natura':3.0e6,'Hyatt Ziva Cancún':0.9e6,'Secrets Playa Blanca':3.3e6,'Secrets Mirabel':3.35e6,'Secrets Maroma':3.35e6};
    const dom = now.getDate(), doy = Math.max(1,Math.round((now-new Date(now.getFullYear(),0,0))/86400000));
    const tgt = {hoy:T0=>T0/30*0.75, mes:T0=>T0*dom/30, anio:T0=>T0*doy/30.4};
    rooms.forEach(rm=>{ const T0 = T[rm.name]; if(!T0) return;
      const rs = mOpc.filter(r=>roomOf[r.hotel_id]===rm.id);
      P.forEach(p=>{ const cur = rs.reduce((a,r)=>a+(r['volumen_usd_'+p]||0),0); if(!cur) return; const f = tgt[p](T0)/cur;
        rs.forEach(r=>{ r['volumen_usd_'+p] = Math.round(r['volumen_usd_'+p]*f); r['vpg_'+p] = r['entraron_'+p] ? r['volumen_usd_'+p]/r['entraron_'+p] : null; }); });
    });
  })();
  function agg(rows){
    const o={};
    P.forEach(p=>{
      const s=k=>rows.reduce((a,r)=>a+(+r[k+'_'+p]||0),0);
      const inv=s('invitadas'),ent=s('entraron'),q=s('q'),ven=s('ventas'),vol=s('volumen_usd');
      Object.assign(o,{['invitadas_'+p]:inv,['entraron_'+p]:ent,['q_'+p]:q,['ventas_'+p]:ven,['volumen_usd_'+p]:vol,
        ['penetracion_pct_'+p]:inv?Math.round(ent/inv*1000)/10:null,['cierre_pct_'+p]:ent?Math.round(ven/ent*1000)/10:null,['vpg_'+p]:ent?vol/ent:null});
    });
    return o;
  }
  const mHotel = hotels.map(h=>Object.assign({hotel_id:h.id,hotel:h.name}, agg(mOpc.filter(r=>r.hotel_id===h.id))));
  const mRoom = rooms.map(h=>Object.assign({hotel_id:h.id,hotel:h.name,zone:h.zone},
    agg(mOpc.filter(r=>roomOf[r.hotel_id]===h.id))));
  // Un OPC con buena actividad hoy para el detalle
  window.__DEMO = {hotels, opcs, couples, mOpc, routes};

  const tables = {mkt_hotels:hotels, mkt_opcs:opcs, mkt_couples:couples, mkt_hotel_routes:routes,
    mkt_opc_metrics:mOpc, mkt_hotel_metrics:mHotel, mkt_room_metrics:mRoom, mkt_hotel_stats_hoy:[]};
  const q = name => { const rows = tables[name]; const api = {
      select(){return api;}, order(){return api;}, or(){return api;}, eq(){return api;},
      range(a,b){ return Promise.resolve({data:(rows||[]).slice(a,b+1), error: rows?null:{message:'no existe'}}); },
      then(res,rej){ return Promise.resolve({data:rows||[], error:null}).then(res,rej); } };
    return api; };
  const params = new URLSearchParams(location.search);
  const session = params.has('login') ? null : {user:{email:'monica.ramos@welcomeai.demo'}};
  window.supabase = { createClient(){ return {
    from:q,
    auth:{
      onAuthStateChange(cb){ setTimeout(()=>cb('INITIAL_SESSION', session),0); return {data:{subscription:{unsubscribe(){}}}}; },
      signInWithPassword(){ return Promise.resolve({error:{message:'Invalid login credentials'}}); },
      signOut(){ return Promise.resolve({}); } },
    channel(){ const c={on(){return c;}, subscribe(cb){ setTimeout(()=>cb('SUBSCRIBED'),50); return c;}}; return c; },
    removeChannel(){}
  }; } };
})();

// Extiende el stub base: mkt_profiles, mkt_premanifest(_status), rpc. ?role=gerente|direccion
(function(){
  const D = window.__DEMO, baseCreate = window.supabase.createClient;
  const ymd = d => d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0');
  const today = ymd(new Date());
  const hn = id => D.hotels.find(h=>h.id===id), on = id => D.opcs.find(o=>o.id===id);
  const rooms = D.hotels.filter(h=>h.has_sales_room);
  const mainRoom = hn('h1') && hn('h1').has_sales_room ? hn('h1') : rooms[0];
  const pre = D.couples.filter(c=>c.tour_date===today).map((c,i)=>({
    tour_date:c.tour_date, room_hotel_id:c.room_hotel_id, room_name:hn(c.room_hotel_id).name, couple_id:c.id, guest_name:c.guest_name,
    guest_phone:'+52 998 '+String(100+i%800)+' '+String(1000+(i*37)%9000), opc_id:c.opc_id, opc_name:on(c.opc_id).name,
    origin_hotel_id:c.hotel_id, origin_hotel_name:hn(c.hotel_id).name, status:c.status,
    restaurant_checkin_at:c.restaurant_checkin_at, hostess_checkin_at:c.hostess_checkin_at, qualified:c.qualified, notes:null,
    tour_time:c.tour_time, is_quiniela:c.is_quiniela, origen:c.origen, partner_name:c.partner_name, guest_hotel:hn(c.hotel_id).name, guest_country:['USA','Canada','México','UK'][i%4], guest_room:String(100+(i*13)%400), guest_lang:i%5===0?'es':'en'}));
  const sends = [];
  const status = rooms.map((r,i)=>({room_hotel_id:r.id, room_name:r.name, tour_date:today, couples:pre.filter(p=>p.room_hotel_id===r.id).length,
    last_sent_at: i%3===2 ? null : new Date(new Date().setHours(7+i%2, 5+i*4)).toISOString(), sent_by_name: i%3===2 ? null : ['Laura Méndez','Carlos Ibarra','Sofía Rangel'][i%3]}));
  const P = new URLSearchParams(location.search), role = P.get('role')||(/panel-marketing/.test(location.pathname)?'direccion':'hostess');
  const user = {hostess:{email:'hostess.sala@welcomeai.demo',role:'hostess',hotel_id:mainRoom.id},
    gerente:{email:'laura.mendez@welcomeai.demo',role:'gerente_marketing_hotel',hotel_id:mainRoom.id},
    direccion:{email:'monica.ramos@welcomeai.demo',role:'direccion_marketing',hotel_id:null}}[role];
  const session = P.has('login') ? null : {user:{id:'u1', email:user.email}};
  const mine = role==='direccion' ? null : mainRoom.id;
  const tables = {
    mkt_profiles:[{id:'u1', role:user.role, hotel_id:user.hotel_id}],
    mkt_premanifest: mine ? pre.filter(p=>p.room_hotel_id===mine || p.origin_hotel_id===mine) : pre,
    mkt_premanifest_status: mine ? status.filter(s=>s.room_hotel_id===mine) : status };
  const tokens = {'TOKEN-OK':1, 'TOKEN-LISTO':1};
  function from(name){
    if(!(name in tables)) return client0.from(name);
    let rows = tables[name].slice();
    const api = {select(){return api;}, order(){return api;}, or(){return api;},
      eq(k,v){ rows = rows.filter(r=>String(r[k])===String(v)); return api; },
      range(a,b){ return Promise.resolve({data:rows.slice(a,b+1), error:null}); },
      maybeSingle(){ return Promise.resolve({data:rows[0]||null, error:null}); },
      then(res,rej){ return Promise.resolve({data:rows, error:null}).then(res,rej); }};
    return api;
  }
  let client0;
  window.supabase = { createClient(...a){
    client0 = baseCreate(...a);
    return Object.assign({}, client0, { from,
      auth:Object.assign({}, client0.auth, { onAuthStateChange(cb){ setTimeout(()=>cb('INITIAL_SESSION', session),0); return {data:{subscription:{unsubscribe(){}}}}; } }),
      rpc(fn, args){
        window.__RPC = (window.__RPC||[]).concat([[fn,args]]);
        if(fn==='mkt_checkin_by_qr'){
          const t = args.p_qr_token;
          if(t==='TOKEN-OK' || t==='TOKEN-LISTO'){
            const c = pre.find(p=>p.status==='confirmada'||p.status==='invitada') || pre[0];
            return Promise.resolve({data:{ok:true, message: args.p_stage==='sala'?'Llegada a sala registrada':'Llegada a restaurante registrada',
              guest_name:c.guest_name, opc_name:c.opc_name, origin_hotel:c.origin_hotel_name, room_hotel:c.room_name, status: args.p_stage==='sala'?'llego_sala':'llego_restaurante'}, error:null});
          }
          return Promise.resolve({data:{ok:false, message:'QR no válido o de otra sala'}, error:null});
        }
        if(fn==='mkt_send_premanifest'){
          const s = status.find(x=>x.room_hotel_id===args.p_room_hotel_id);
          if(s){ s.last_sent_at = new Date().toISOString(); s.sent_by_name = 'Laura Méndez'; }
          return Promise.resolve({data:{ok:true, message:'Premanifiesto enviado (registro interno)'}, error:null});
        }
        return Promise.resolve({data:null, error:{message:'rpc desconocida'}});
      } });
  } };
})();
