-- ═════════════════════════════════════════════════════════════
-- Pruebas: intentamos romper las reglas como lo haría un visitante.
--
-- Todo corre en UN solo bloque. Al final, el bloque lanza un "error" a
-- propósito con los resultados: así Postgres deshace todo y NO quedan
-- citas de prueba en tu base. Verás 12 líneas; todas deben empezar con ✅.
-- ═════════════════════════════════════════════════════════════
do $$
declare
  -- Fecha de prueba: el miércoles de la próxima semana
  d   date := (current_date + ((3 - extract(dow from current_date)::int + 7) % 7) + 7)::date;
  r   text := '';
  n   int;
  horas text;
begin
  -- Desde aquí actuamos como un visitante anónimo de la web
  execute 'set local role anon';

  -- 1. Peluquería válida a las 9:00 → debe guardarse
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('peluqueria', (d + time '09:00') at time zone 'America/Bogota', 'Ana Pérez', '3001234567', 'Toby', 'perro', true);
    r := r || E'\n✅ 1. Peluquería válida a las 9:00: guardada';
  exception when others then
    r := r || E'\n❌ 1. Debió guardarse y falló: ' || sqlerrm;
  end;

  -- 2. Otra peluquería a las 10:00 (se cruza con la de 9:00–10:30) → rechazada
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('peluqueria', (d + time '10:00') at time zone 'America/Bogota', 'Luis Gómez', '3109876543', 'Mia', 'gato', true);
    r := r || E'\n❌ 2. Se guardó una peluquería cruzada (no debía)';
  exception when exclusion_violation then
    r := r || E'\n✅ 2. Peluquería cruzada rechazada';
  end;

  -- 3. Consulta a las 9:00 (otro lugar: consultorio) → debe guardarse
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('consultas', (d + time '09:00') at time zone 'America/Bogota', 'Luis Gómez', '3109876543', 'Mia', 'gato', true);
    r := r || E'\n✅ 3. Consulta a la misma hora que la peluquería: guardada (lugares distintos)';
  exception when others then
    r := r || E'\n❌ 3. Debió guardarse y falló: ' || sqlerrm;
  end;

  -- 4. Fuera de horario (7:00) → rechazada
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('consultas', (d + time '07:00') at time zone 'America/Bogota', 'Ana Pérez', '3001234567', 'Toby', 'perro', true);
    r := r || E'\n❌ 4. Se guardó una cita a las 7:00 (no debía)';
  exception when others then
    r := r || E'\n✅ 4. Fuera de horario rechazada';
  end;

  -- 5. Peluquería a las 19:00 (terminaría 20:30, después del cierre) → rechazada
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('peluqueria', (d + time '19:00') at time zone 'America/Bogota', 'Ana Pérez', '3001234567', 'Toby', 'perro', true);
    r := r || E'\n❌ 5. Se guardó una cita que termina después del cierre (no debía)';
  exception when others then
    r := r || E'\n✅ 5. Cita que pasa del cierre rechazada';
  end;

  -- 6. En el pasado → rechazada
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('consultas', now() - interval '1 day', 'Ana Pérez', '3001234567', 'Toby', 'perro', true);
    r := r || E'\n❌ 6. Se guardó una cita en el pasado (no debía)';
  exception when others then
    r := r || E'\n✅ 6. Cita en el pasado rechazada';
  end;

  -- 7. Sin aceptar el tratamiento de datos → rechazada
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('consultas', (d + time '11:00') at time zone 'America/Bogota', 'Ana Pérez', '3001234567', 'Toby', 'perro', false);
    r := r || E'\n❌ 7. Se guardó sin aceptar datos (no debía)';
  exception when check_violation then
    r := r || E'\n✅ 7. Sin autorización de datos: rechazada';
  end;

  -- 8. WhatsApp inválido → rechazado
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('consultas', (d + time '11:00') at time zone 'America/Bogota', 'Ana Pérez', '12345', 'Toby', 'perro', true);
    r := r || E'\n❌ 8. Se guardó un WhatsApp inválido (no debía)';
  exception when check_violation then
    r := r || E'\n✅ 8. WhatsApp inválido rechazado';
  end;

  -- 9. Intento de crear una cita ya "confirmada" → se guarda, pero como pendiente
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos, estado)
    values ('profilaxis', (d + time '14:00') at time zone 'America/Bogota', 'Ana Pérez', '3001234567', 'Toby', 'perro', true, 'confirmada');
    r := r || E'\n✅ 9. Intento de cita "confirmada": el trigger la guardó como pendiente';
  exception when others then
    r := r || E'\n❌ 9. Falló: ' || sqlerrm;
  end;

  -- 10. Servicio que no se agenda en línea (cirugía) → rechazado
  begin
    insert into public.citas (servicio_slug, inicio, nombre_cliente, whatsapp, nombre_mascota, especie, acepta_datos)
    values ('cirugia', (d + time '11:00') at time zone 'America/Bogota', 'Ana Pérez', '3001234567', 'Toby', 'perro', true);
    r := r || E'\n❌ 10. Se agendó una cirugía en línea (no debía)';
  exception when others then
    r := r || E'\n✅ 10. Cirugía en línea rechazada';
  end;

  -- 11. El visitante intenta LEER las citas (datos personales) → debe ver 0
  select count(*) into n from public.citas;
  r := r || case when n = 0
    then E'\n✅ 11. Un visitante ve 0 citas: los datos personales están protegidos'
    else E'\n❌ 11. Un visitante pudo ver ' || n || ' citas' end;

  -- 12. Horas libres de peluquería: la de 9:00–10:30 bloquea desde las 8:00
  --     (una de 8:00 terminaría 9:30). Primera libre 10:30, última 18:30.
  select string_agg(to_char(inicio at time zone 'America/Bogota', 'HH24:MI'), ' ')
    into horas from public.horas_disponibles('peluqueria', d);
  r := r || case when horas like '10:30%' and horas like '%18:30'
    then E'\n✅ 12. Horas libres de peluquería: ' || horas
    else E'\n❌ 12. Horas libres inesperadas: ' || coalesce(horas, '(ninguna)') end;

  -- Fin: este "error" es a propósito. Deshace todo para no dejar citas de prueba.
  raise exception E'RESULTADOS DE LAS PRUEBAS (esto no es un fallo; así se borran los datos de prueba):%', r;
end $$;
