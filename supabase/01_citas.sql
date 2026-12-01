-- ═════════════════════════════════════════════════════════════
-- Villa Afghan · Sistema de citas
-- Pégalo completo en Supabase → SQL Editor → Run
-- ═════════════════════════════════════════════════════════════

-- Extensión que permite la regla "no se cruzan dos citas en el mismo lugar"
create extension if not exists btree_gist with schema extensions;


-- ─── 1. SERVICIOS QUE SE PUEDEN AGENDAR ──────────────────────
-- Solo están los que se reservan por hora. Cirugía, hospitalización,
-- guardería y pet shop se siguen manejando por WhatsApp.
create table public.servicios (
  slug             text primary key,              -- igual al de negocio.ts
  nombre           text not null,
  duracion_minutos int  not null check (duracion_minutos between 15 and 480),
  recurso          text not null check (recurso in ('consultorio', 'peluqueria', 'quirofano'))
);

insert into public.servicios (slug, nombre, duracion_minutos, recurso) values
  ('consultas',             'Consulta general',        30, 'consultorio'),
  ('imagenes-diagnosticas', 'Radiografía y ecografía', 30, 'consultorio'),
  ('profilaxis',            'Profilaxis dental',       60, 'quirofano'),
  ('peluqueria',            'Peluquería',              90, 'peluqueria');


-- ─── 2. CITAS ────────────────────────────────────────────────
create table public.citas (
  id             uuid primary key default gen_random_uuid(),
  servicio_slug  text not null references public.servicios (slug),
  inicio         timestamptz not null,
  fin            timestamptz not null,        -- se calcula solo (trigger)
  recurso        text not null,               -- se copia del servicio (trigger)

  nombre_cliente text not null check (char_length(trim(nombre_cliente)) between 2 and 80),
  whatsapp       text not null check (whatsapp ~ '^3[0-9]{9}$'),   -- celular colombiano: 10 dígitos, empieza por 3
  nombre_mascota text not null check (char_length(trim(nombre_mascota)) between 1 and 40),
  especie        text not null check (especie in ('perro', 'gato', 'otro')),
  notas          text check (char_length(notas) <= 300),

  estado         text not null default 'pendiente'
                 check (estado in ('pendiente', 'confirmada', 'atendida', 'cancelada')),
  acepta_datos   boolean not null check (acepta_datos),           -- Ley 1581: sin autorización no hay cita
  creada_en      timestamptz not null default now(),

  -- REGLA 1: en el mismo lugar no puede haber dos citas activas que se crucen.
  -- (las canceladas y atendidas no cuentan, así liberan el espacio)
  constraint sin_cruces exclude using gist (
    recurso with =,
    tstzrange(inicio, fin) with &&
  ) where (estado in ('pendiente', 'confirmada'))
);

create index citas_inicio_idx on public.citas (inicio);


-- ─── 3. HORARIO DE ATENCIÓN ──────────────────────────────────
-- Devuelve [abre, cierra] para un día de la semana (0 = domingo).
-- Si cambia el horario, se cambia SOLO aquí (y en negocio.ts para la web).
create or replace function public.horario_del_dia(dia_semana int)
returns table (abre time, cierra time)
language sql immutable
set search_path = ''
as $$
  select case when dia_semana = 0 then time '10:00' else time '08:00' end,
         case when dia_semana = 0 then time '17:00' else time '20:00' end;
$$;


-- ─── 4. VALIDAR Y COMPLETAR CADA CITA (trigger) ──────────────
-- Corre ANTES de guardar. Aquí viven las reglas 2, 3 y el anti-spam.
-- "security definer": corre con permisos del dueño. Hace falta para el anti-spam:
-- el visitante no puede leer citas (RLS), así que sin esto siempre contaría 0.
create or replace function public.preparar_cita()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  s            public.servicios;
  local_inicio timestamp;
  local_fin    timestamp;
  h            record;
  pendientes   int;
begin
  select * into s from public.servicios where slug = new.servicio_slug;
  if not found then
    raise exception 'Ese servicio no se puede agendar en línea.';
  end if;

  -- Completa lo que el cliente NO debe decidir
  new.recurso := s.recurso;
  new.fin     := new.inicio + make_interval(mins => s.duracion_minutos);

  if tg_op = 'INSERT' then
    new.estado    := 'pendiente';   -- nadie puede crear una cita ya "confirmada"
    new.creada_en := now();

    -- Anti-spam: máximo 3 citas activas futuras por número de WhatsApp
    select count(*) into pendientes
    from public.citas
    where whatsapp = new.whatsapp
      and estado in ('pendiente', 'confirmada')
      and inicio > now();
    if pendientes >= 3 then
      raise exception 'Este número ya tiene 3 citas activas. Escríbenos por WhatsApp.';
    end if;
  end if;

  -- REGLA 3: solo en el futuro, y como máximo a 60 días
  if new.inicio <= now() then
    raise exception 'La cita debe ser en el futuro.';
  end if;
  if new.inicio > now() + interval '60 days' then
    raise exception 'Solo se puede agendar hasta 60 días adelante.';
  end if;

  -- Horas en punto o y media (8:00, 8:30, 9:00...)
  local_inicio := new.inicio at time zone 'America/Bogota';
  local_fin    := new.fin    at time zone 'America/Bogota';
  if extract(minute from local_inicio) not in (0, 30) or extract(second from local_inicio) <> 0 then
    raise exception 'Las citas empiezan en punto o y media.';
  end if;

  -- REGLA 2: dentro del horario de atención (hora de Colombia)
  select * into h from public.horario_del_dia(extract(dow from local_inicio)::int);
  if local_inicio::time < h.abre
     or local_fin::date <> local_inicio::date
     or local_fin::time > h.cierra then
    raise exception 'Fuera del horario de atención (% a %).', h.abre, h.cierra;
  end if;

  return new;
end;
$$;

create trigger preparar_cita
  before insert or update of inicio, servicio_slug on public.citas
  for each row execute function public.preparar_cita();


-- ─── 5. HORAS DISPONIBLES (lo que usa el formulario) ─────────
-- El público no puede leer la tabla de citas (tiene datos personales),
-- así que esta función devuelve SOLO las horas libres, sin nombres ni teléfonos.
-- "security definer" = corre con permisos del dueño, no del visitante.
create or replace function public.horas_disponibles(p_servicio text, p_dia date)
returns table (inicio timestamptz)
language sql stable
security definer
set search_path = ''
as $$
  with s as (
    select duracion_minutos, recurso from public.servicios where slug = p_servicio
  ),
  h as (
    select * from public.horario_del_dia(extract(dow from p_dia)::int)
  ),
  candidatos as (
    -- todas las horas de 30 en 30 dentro del horario, en hora de Colombia
    select t at time zone 'America/Bogota' as inicio
    from h, generate_series(p_dia + h.abre, p_dia + h.cierra - interval '30 minutes', interval '30 minutes') as t
  )
  select c.inicio
  from candidatos c, s, h
  where c.inicio > now()
    and c.inicio <= now() + interval '60 days'
    -- que la cita completa quepa antes del cierre
    and ((c.inicio + make_interval(mins => s.duracion_minutos)) at time zone 'America/Bogota')::time <= h.cierra
    -- que no se cruce con otra cita activa en el mismo lugar
    and not exists (
      select 1 from public.citas x
      where x.recurso = s.recurso
        and x.estado in ('pendiente', 'confirmada')
        and tstzrange(x.inicio, x.fin) && tstzrange(c.inicio, c.inicio + make_interval(mins => s.duracion_minutos))
    )
  order by c.inicio;
$$;


-- ─── 6. PERSONAL DE LA VETERINARIA ───────────────────────────
-- Solo los usuarios que estén en esta tabla pueden ver y gestionar citas.
-- Tener cuenta no basta: hay que estar en esta lista.
create table public.personal (
  user_id uuid primary key references auth.users (id) on delete cascade,
  nombre  text not null
);


-- ─── 7. ROW LEVEL SECURITY: QUIÉN PUEDE HACER QUÉ ────────────
alter table public.servicios enable row level security;
alter table public.citas     enable row level security;
alter table public.personal  enable row level security;

-- Cualquiera puede ver qué servicios se agendan
create policy "servicios visibles para todos"
  on public.servicios for select
  to anon, authenticated
  using (true);

-- REGLA 5: cualquiera puede CREAR una cita...
create policy "cualquiera puede pedir una cita"
  on public.citas for insert
  to anon, authenticated
  with check (true);   -- las validaciones reales las hace el trigger

-- ...pero solo el personal puede VERLAS y CAMBIARLAS
create policy "personal ve las citas"
  on public.citas for select
  to authenticated
  using (exists (select 1 from public.personal p where p.user_id = (select auth.uid())));

create policy "personal gestiona las citas"
  on public.citas for update
  to authenticated
  using (exists (select 1 from public.personal p where p.user_id = (select auth.uid())))
  with check (exists (select 1 from public.personal p where p.user_id = (select auth.uid())));

-- Cada miembro del personal solo puede verse a sí mismo
create policy "personal se ve a sí mismo"
  on public.personal for select
  to authenticated
  using (user_id = (select auth.uid()));

-- Nadie borra citas desde la web: se cancelan (queda el historial)
-- (no hay policy de delete, así que está prohibido)

grant execute on function public.horas_disponibles(text, date) to anon, authenticated;
