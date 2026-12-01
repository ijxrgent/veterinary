# Web veterinaria Riohacha (concepto de portafolio)

Sitio estático hecho con **Astro** y **Tailwind CSS**. Tiene la página de inicio, una página por servicio, la política de datos y un botón de WhatsApp con el mensaje ya escrito según el servicio.

## Correrlo en tu computador

```bash
npm install
npm run dev        # abre http://localhost:4321 local
npm run build      # genera la carpeta dist/ (esto es lo que se sube a AWS)
```

## Dónde cambiar las cosas

| Quiero cambiar…                               | Archivo                         |
|-----------------------------------------------|---------------------------------|
| Nombre, teléfono, WhatsApp, dirección, horario | `src/data/negocio.ts`           |
| Servicios, textos, preguntas frecuentes       | `src/data/negocio.ts`           |
| Colores y tipografías                         | `src/styles/global.css`         |
| Encabezado, pie y botón flotante              | `src/layouts/Base.astro`        |
| Página de inicio                              | `src/pages/index.astro`         |
| Plantilla de cada servicio                    | `src/pages/servicios/[slug].astro` |

Opciones clave en `negocio.ts`:
- `esDemo: true` muestra la franja de "concepto de portafolio" y le dice a Google que **no** indexe la web. Ponlo en `false` solo cuando sea la web oficial.
- `urgencias24h: false`: cuando arranque el servicio, cámbialo a `true` y aparece la franja roja con el botón para llamar.
- Si cambias los horarios, ajusta también las horas del script "Abierto ahora" al final de `index.astro`.

### Pendientes para que se vea profesional
- [ ] Fotos reales del equipo y los pacientes (con permiso). Van en `src/assets/fotos/` (no en `public/`) para que Astro las optimice a AVIF/WebP.
- [ ] Confirmar los medios de pago y los textos de cada servicio con la veterinaria.
- [ ] Link real de Google Maps en `mapaUrl`.

---

# Publicarla en AWS (guía desde cero)

La idea: **S3** guarda los archivos de `dist/` y **CloudFront** los sirve rápido y con HTTPS. Para una web pequeña cuesta centavos al mes, pero sigue el paso 0 sí o sí.

## Paso 0: protege tu bolsillo (no te lo saltes)
1. Crea la cuenta en aws.amazon.com (pide tarjeta).
2. Activa **MFA** en el usuario root (el correo con el que te registraste).
3. Ve a **Billing → Budgets** y crea un presupuesto de **USD 5** con alerta a tu correo. Si algo se sale de control, te enteras.
4. Escoge la región **us-east-1 (N. Virginia)** para todo. Es la más barata y la que CloudFront necesita para los certificados.

## Paso 1: un usuario para trabajar (no uses root)
1. Entra a **IAM → Users → Create user** (por ejemplo `jurgen-dev`).
2. Para aprender, dale la política `AdministratorAccess`. Más adelante la restringes, y eso también es parte de aprender.
3. Crea una **Access key** para la CLI y guárdala bien. Nunca la subas a GitHub.
4. Instala la AWS CLI y configúrala:
   ```bash
   aws configure
   # Access key, Secret key, región: us-east-1, formato: json
   aws sts get-caller-identity   # si te muestra tu usuario, funciona
   ```

## Paso 2: el bucket de S3
1. **S3 → Create bucket**, con un nombre único (por ejemplo `vet-riohacha-jurgen`).
2. Deja **activado** "Block all public access". Nadie entra directo al bucket; solo CloudFront.
3. Sube la web:
   ```bash
   npm run build
   aws s3 sync dist/ s3://vet-riohacha-jurgen --delete
   ```

## Paso 3: CloudFront (el CDN con HTTPS)
1. **CloudFront → Create distribution**.
2. Origin: tu bucket de S3. En acceso escoge **Origin Access Control (OAC)** y deja que AWS actualice la política del bucket (o copia la política que te muestra y pégala en *S3 → Permissions → Bucket policy*).
3. Viewer protocol policy: **Redirect HTTP to HTTPS**.
4. Default root object: `index.html`.

**Ojo, problema típico:** con S3 privado, CloudFront no sabe que `/servicios/cirugia/` significa `/servicios/cirugia/index.html` y te da error 403. Se arregla con una **CloudFront Function**:

*CloudFront → Functions → Create function* → pega esto → *Publish* → asóciala a tu distribución en el evento **Viewer request**:

```js
function handler(event) {
  var req = event.request;
  if (req.uri.endsWith('/')) {
    req.uri += 'index.html';
  } else if (!req.uri.includes('.')) {
    req.uri += '/index.html';
  }
  return req;
}
```

5. Espera unos minutos y abre el dominio que te da CloudFront (`xxxx.cloudfront.net`). Ahí está tu web.

## Paso 4: actualizar la web
Cada vez que cambies algo:
```bash
npm run build
aws s3 sync dist/ s3://vet-riohacha-jurgen --delete
aws cloudfront create-invalidation --distribution-id TU_ID --paths "/*"
```
La invalidación borra la caché de CloudFront para que se vean los cambios.

## Después (cuando lo anterior ya te salga solo)
- **Dominio propio:** compra el `.com.co`, pide el certificado gratis en **ACM** (región us-east-1) y agrégalo a CloudFront.
- **CI/CD:** un workflow de GitHub Actions que haga el build y el `s3 sync` en cada `git push`.
- **Terraform:** crea el bucket, CloudFront y la función como código, en vez de hacerlo con clics.
- **Fase 2:** agendamiento de citas con Postgres (Supabase o Neon) y un panel para la veterinaria.
