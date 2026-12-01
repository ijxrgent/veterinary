// ─────────────────────────────────────────────────────────────
// TODOS los datos del negocio viven aquí.
// Cambia nombre, teléfono, dirección y horarios en este archivo
// y se actualizan en toda la web.
// ─────────────────────────────────────────────────────────────

export const negocio = {
  nombre: 'Villa Afghan Clínica Veterinaria',
  nombreCorto: 'Villa Afghan',
  lema: 'Medicina, cuidado y tienda para tu mascota en Riohacha.',
  // Número en formato internacional sin "+" ni espacios (Colombia = 57)
  whatsapp: '573104970434',
  telefono: '+57 310 497 0434',
  direccion: 'Cl. 15 #16-40, Riohacha, La Guajira',
  // Pega aquí el enlace "Compartir" de Google Maps del negocio
  mapaUrl: 'https://www.google.com/maps/search/?api=1&query=Villa+Afghan+Cl.+15+%2316-40+Riohacha',
  instagram: 'https://www.instagram.com/villaafgan/',
  // Lo que se muestra en la web
  horarios: [
    { dias: 'Lunes a sábado', horas: '8:00 a. m. – 8:00 p. m.' },
    { dias: 'Domingos', horas: '10:00 a. m. – 5:00 p. m.' },
  ],
  // Lo que usa el aviso "Abierto ahora" y Google. Índice 0 = domingo.
  // [hora de apertura, hora de cierre] en formato 24 h; null = cerrado.
  horarioDiario: [
    [10, 17], // domingo
    [8, 20],  // lunes
    [8, 20],  // martes
    [8, 20],  // miércoles
    [8, 20],  // jueves
    [8, 20],  // viernes
    [8, 20],  // sábado
  ] as ([number, number] | null)[],
  // Cambia a true cuando arranque el servicio de urgencias 24/7
  urgencias24h: false,
  // Mientras sea un concepto de portafolio, Google NO debe indexarla
  esDemo: true,
};

export function enlaceWhatsApp(mensaje: string) {
  return `https://wa.me/${negocio.whatsapp}?text=${encodeURIComponent(mensaje)}`;
}

// Servicios que se pueden agendar en línea (deben coincidir con la tabla "servicios" de Supabase)
export const serviciosAgendables = ['consultas', 'imagenes-diagnosticas', 'profilaxis', 'peluqueria'];

export type Servicio = {
  slug: string;
  nombre: string;
  grupo: 'salud' | 'cuidado' | 'tienda';
  resumen: string;
  descripcion: string[];
  incluye: string[];
  mensaje: string; // mensaje prellenado para WhatsApp
  preguntas?: { p: string; r: string }[];
};

export const servicios: Servicio[] = [
  {
    slug: 'consultas',
    nombre: 'Consulta general',
    grupo: 'salud',
    resumen: 'Revisión completa, vacunas, desparasitación y control de cachorros.',
    descripcion: [
      'Si tu mascota está decaída, no come, tiene diarrea, vómito o algo en la piel, la consulta es el primer paso. Revisamos su estado general y te explicamos qué tiene y qué sigue.',
      'También hacemos planes de vacunación y desparasitación para perros y gatos de todas las edades.',
    ],
    incluye: ['Examen físico completo', 'Plan de vacunación', 'Desparasitación', 'Control de cachorros y gatitos', 'Certificados de salud'],
    mensaje: 'Hola, quiero agendar una consulta para mi mascota.',
    preguntas: [
      { p: '¿Necesito cita o puedo llegar?', r: 'Puedes llegar, pero con cita por WhatsApp te atendemos sin esperar.' },
      { p: '¿Cada cuánto debo vacunar?', r: 'Depende de la edad y de la vacuna. En la consulta te damos un calendario para tu mascota.' },
    ],
  },
  {
    slug: 'imagenes-diagnosticas',
    nombre: 'Radiografía y ecografía',
    grupo: 'salud',
    resumen: 'Rayos X para huesos y tórax; ecografía para órganos y gestación.',
    descripcion: [
      'Son dos exámenes distintos. La radiografía (rayos X) muestra huesos, fracturas, el tórax y objetos que tu mascota se haya tragado.',
      'La ecografía usa ultrasonido, sin radiación, y sirve para ver órganos blandos: hígado, riñones, vejiga, útero y confirmar preñez.',
      'El veterinario te dice cuál necesita tu mascota según lo que encuentre en la consulta.',
    ],
    incluye: ['Radiografía digital', 'Ecografía abdominal', 'Diagnóstico de gestación', 'Resultados el mismo día'],
    mensaje: 'Hola, quiero información sobre radiografía o ecografía para mi mascota.',
    preguntas: [
      { p: '¿Mi mascota debe ir en ayunas?', r: 'Para ecografía abdominal, normalmente sí. Te confirmamos al agendar.' },
    ],
  },
  {
    slug: 'cirugia',
    nombre: 'Cirugía',
    grupo: 'salud',
    resumen: 'Esterilizaciones y cirugías con anestesia monitoreada.',
    descripcion: [
      'Realizamos esterilización de perros y gatos, extracción de masas, cirugía de tejidos blandos y otros procedimientos programados.',
      'Antes de operar hacemos una valoración para saber si tu mascota está lista, y te explicamos los cuidados de la recuperación en casa.',
    ],
    incluye: ['Valoración prequirúrgica', 'Esterilización de machos y hembras', 'Anestesia monitoreada', 'Control posoperatorio'],
    mensaje: 'Hola, quiero información sobre cirugía o esterilización para mi mascota.',
  },
  {
    slug: 'hospitalizacion',
    nombre: 'Hospitalización',
    grupo: 'salud',
    resumen: 'Tu mascota se queda en observación con suero, medicación y vigilancia.',
    descripcion: [
      'Cuando tu mascota necesita tratamiento continuo, suero o vigilancia después de una cirugía, se queda con nosotros.',
      'Te mantenemos informado por WhatsApp sobre cómo va durante su estadía.',
    ],
    incluye: ['Fluidoterapia (suero)', 'Medicación controlada', 'Reportes por WhatsApp', 'Horario de visitas'],
    mensaje: 'Hola, quiero información sobre hospitalización.',
  },
  {
    slug: 'profilaxis',
    nombre: 'Profilaxis dental',
    grupo: 'salud',
    resumen: 'Limpieza de dientes para quitar sarro y prevenir el mal aliento.',
    descripcion: [
      'El sarro causa mal aliento, encías inflamadas y pérdida de dientes. La profilaxis es una limpieza profunda que lo elimina.',
      'Se hace con sedación para que tu mascota esté tranquila y la limpieza sea completa.',
    ],
    incluye: ['Revisión dental', 'Retiro de sarro con ultrasonido', 'Pulido', 'Recomendaciones de cuidado en casa'],
    mensaje: 'Hola, quiero agendar una profilaxis dental para mi mascota.',
  },
  {
    slug: 'peluqueria',
    nombre: 'Peluquería',
    grupo: 'cuidado',
    resumen: 'Baño, corte, uñas y oídos. Pensado para el calor de La Guajira.',
    descripcion: [
      'Baño con productos para su tipo de piel, corte de pelo, corte de uñas y limpieza de oídos.',
      'Con el calor de Riohacha, un buen corte ayuda a que tu mascota esté más fresca. Te recomendamos el estilo según su raza y pelaje.',
    ],
    incluye: ['Baño medicado o normal', 'Corte de pelo', 'Corte de uñas', 'Limpieza de oídos', 'Perfume y moño'],
    mensaje: 'Hola, quiero agendar peluquería para mi mascota.',
  },
  {
    slug: 'guarderia',
    nombre: 'Guardería',
    grupo: 'cuidado',
    resumen: 'Cuidamos a tu mascota por el día o mientras viajas.',
    descripcion: [
      '¿Viajas o trabajas todo el día? Tu mascota se queda en un espacio seguro, con comida, agua y atención veterinaria cerca si la necesita.',
    ],
    incluye: ['Cuidado por día', 'Estadías de varios días', 'Alimentación según su dieta', 'Fotos por WhatsApp'],
    mensaje: 'Hola, quiero información sobre la guardería.',
    preguntas: [
      { p: '¿Qué debo llevar?', r: 'Su comida habitual y el carné de vacunas al día.' },
    ],
  },
  {
    slug: 'pet-shop',
    nombre: 'Pet shop',
    grupo: 'tienda',
    resumen: 'Alimento, accesorios, juguetes y productos de higiene.',
    descripcion: [
      'Encuentra alimento para perros y gatos, medicamentos formulados, collares, camas, juguetes y productos de aseo.',
      'Pregunta por WhatsApp si tenemos lo que buscas y te lo apartamos.',
    ],
    incluye: ['Alimento seco y húmedo', 'Medicamentos formulados', 'Accesorios y camas', 'Juguetes', 'Higiene y antipulgas'],
    mensaje: 'Hola, quiero saber si tienen disponible este producto: ',
  },
];

export const grupos = {
  salud: { titulo: 'Salud', texto: 'Cuando algo no está bien, o para que no llegue a estarlo.' },
  cuidado: { titulo: 'Cuidado diario', texto: 'Para que esté limpio, fresco y acompañado.' },
  tienda: { titulo: 'Tienda', texto: 'Lo que necesita en casa.' },
} as const;

// ─── NOSOTROS ───────────────────────────────────────────────
// Reemplaza con la historia real y el equipo real.
// Fotos: ponlas en src/assets/fotos/ y escribe solo el nombre del archivo, ej. 'ana.jpg'.
// Astro las convierte a AVIF y WebP en varios tamaños al hacer el build.
// Si una persona no tiene foto todavía, se muestran sus iniciales.
export const nosotros = {
  titulo: 'Quiénes te atienden',
  historia: [
    'Somos Villa Afghan, clínica veterinaria en Riohacha. Atendemos perros y gatos con la misma paciencia con la que cuidamos a los nuestros.',
    'Aquí encuentras consulta, cirugía, peluquería y tienda en un mismo lugar, para que no tengas que ir de un sitio a otro con tu mascota.',
  ],
  fotoLocal: 'fachada.jpg',
  equipo: [
    { nombre: 'Nombre del veterinario', cargo: 'Médico veterinario', foto: '' },
    { nombre: 'Nombre de la veterinaria', cargo: 'Médica veterinaria, cirugía', foto: '' },
    { nombre: 'Nombre del peluquero', cargo: 'Peluquería canina y felina', foto: '' },
  ],
};

export const preguntasFrecuentes = [
  { p: '¿Atienden perros y gatos?', r: 'Sí, atendemos perros y gatos. Si tienes otra especie, escríbenos y te decimos si podemos ayudarte.' },
  { p: '¿Cómo pido una cita?', r: 'En la página Agendar cita escoges el servicio, el día y una hora libre. También puedes pedirla por WhatsApp.' },
  { p: '¿Qué medios de pago reciben?', r: 'Efectivo, transferencia y tarjeta. (Confirmar con el negocio.)' },
  { p: '¿Atienden urgencias?', r: 'En horario de atención, sí. Pronto tendremos servicio de urgencias 24 horas.' },
];