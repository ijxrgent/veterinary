import { defineConfig } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  // Cambia esto por el dominio real cuando lo tengas (ej. https://www.tuveterinaria.com.co)
  site: 'https://example.com',
  vite: { plugins: [tailwindcss()] },
});
