import { createClient } from '@supabase/supabase-js';

// Estas dos variables vienen de .env (en tu PC) o de las Variables de GitHub (en el deploy).
// La clave "publishable" es PÚBLICA a propósito: va en el navegador.
// Lo que protege los datos no es esconderla, sino las reglas RLS de la base de datos.
const url = import.meta.env.PUBLIC_SUPABASE_URL;
const clave = import.meta.env.PUBLIC_SUPABASE_PUBLISHABLE_KEY;

if (!url || !clave) {
  throw new Error('Faltan PUBLIC_SUPABASE_URL o PUBLIC_SUPABASE_PUBLISHABLE_KEY en el archivo .env');
}

export const supabase = createClient(url, clave);