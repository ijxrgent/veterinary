# Villa Afghan · Web y sistema de citas para una clínica veterinaria

Propuesta de sitio web con agendamiento de citas en línea para una clínica veterinaria de Riohacha (La Guajira, Colombia). Es un proyecto de portafolio construido como se haría en un entorno profesional: infraestructura como código, despliegue automático y reglas de negocio protegidas en la base de datos.

> **Estado:** propuesta / demo. La web muestra una franja de "Propuesta de diseño" y no se indexa en buscadores (`noindex`) hasta que el negocio la apruebe.

**Demo:** [URL de CloudFront](https://dz9ogl1eck6q1.cloudfront.net/)

---

## Por qué existe

En Riohacha la mayoría de negocios no tiene página web: todo pasa por WhatsApp. Pero alguien que acaba de llegar a la ciudad no conoce su Instagram ni su número, así que lo primero que hace es buscar en Google. Este proyecto le da a la clínica presencia en buscadores y una forma de recibir citas sin depender de que alguien conteste el chat.

## Funcionalidades

**Para el cliente**
- Inicio con un selector de servicios que abre WhatsApp con el mensaje ya escrito
- Horario de atención con el aviso de **"Abierto ahora / Cerrado ahora"** en hora de Colombia
- Una página por cada servicio (consulta, imágenes diagnósticas, cirugía, profilaxis, peluquería, guardería, hospitalización, pet shop)
- **Agendamiento en línea** (`/citas`): servicio, día, solo las horas libres y datos del cliente
- Política de tratamiento de datos (Ley 1581 de 2012)

**Para el personal de la clínica**
- **Panel privado** (`/panel`) con inicio de sesión
- Citas por día; confirmar, marcar como atendida o cancelar
- Botón de WhatsApp con el mensaje de confirmación o cancelación listo para el cliente

## Arquitectura

```mermaid
flowchart LR
    Dev["git push a main"] --> GHA["GitHub Actions<br/>validar → construir → desplegar"]
    GHA -- "s3 sync<br/>(usuario IAM de mínimo privilegio)" --> S3[("S3 privado<br/>us-east-2")]
    GHA -- "invalidación de caché" --> CF

    Visitante["Visitante"] -- HTTPS --> CF["CloudFront<br/>+ CloudFront Function"]
    CF -- "OAC" --> S3

    Visitante -- "citas y panel<br/>(supabase-js)" --> SB[("Supabase<br/>PostgreSQL + Auth + RLS")]

    TF["Terraform"] -. "crea y administra" .-> S3
    TF -.-> CF
    TF -.-> IAM["IAM: usuario de despliegue"]
```

- **S3** guarda los archivos estáticos generados por Astro. Es privado: no se puede acceder directamente.
- **CloudFront** es la única puerta de entrada: sirve la web con HTTPS y caché, y lee el bucket mediante **Origin Access Control (OAC)**. La política del bucket solo acepta peticiones de esta distribución.
- Una **CloudFront Function** (`viewer-request`) completa las rutas (`/servicios/cirugia` → `/servicios/cirugia/index.html`), porque S3 no resuelve índices de subcarpetas.
- **Supabase** aloja la base de datos de citas y la autenticación del personal. La web habla con ella directamente desde el navegador; la seguridad la imponen las reglas de la propia base de datos.

## Stack

| Capa | Tecnología |
|---|---|
| Frontend | Astro, Tailwind CSS, TypeScript |
| Hosting | AWS S3 + CloudFront (OAC, CloudFront Functions) |
| Infraestructura como código | Terraform (proveedor AWS 6.x) |
| CI/CD | GitHub Actions (validar + seguridad → construir → desplegar) |
| Seguridad | Dependabot, CodeQL, secret scanning con push protection, Trivy (IaC) |
| Base de datos y autenticación | Supabase (PostgreSQL, Row Level Security, triggers) |

## Base de datos y reglas de negocio

Las reglas viven **dentro de PostgreSQL**, no en el navegador, así que no se pueden saltar desde la web ([`supabase/01_citas.sql`](supabase/01_citas.sql)):

| Regla | Cómo se implementa |
|---|---|
| Dos citas no se cruzan en el mismo lugar (consultorio, peluquería, quirófano) | Restricción `EXCLUDE USING gist` sobre rangos de tiempo |
| Solo dentro del horario de atención, en el futuro y hasta 60 días adelante | Trigger `preparar_cita` |
| La hora de fin y el estado inicial los calcula el servidor, no el cliente | Trigger `preparar_cita` |
| Máximo 3 citas activas por número de WhatsApp (anti-spam) | Trigger con `security definer` |
| Sin autorización de tratamiento de datos no hay cita | `CHECK (acepta_datos)` |
| El público solo puede **crear** citas; ver y gestionarlas es solo para el personal | Row Level Security + tabla `personal` |
| El formulario conoce las horas libres sin poder leer datos personales | Función `horas_disponibles()` con `security definer` |

[`supabase/02_pruebas.sql`](supabase/02_pruebas.sql) intenta romper cada regla actuando como visitante anónimo y deshace todo al final, sin dejar datos.

## Decisiones de seguridad

- **Mínimo privilegio:** GitHub Actions usa un usuario IAM que solo puede listar, subir y borrar archivos en *este* bucket e invalidar *esta* distribución.
- **Secretos fuera del código:** las access keys están en GitHub Secrets. La access key del usuario de despliegue se crea en la consola, no con Terraform, para que la clave secreta nunca quede en el archivo de estado.
- **Clave pública de Supabase:** la clave *publishable* va en el navegador a propósito; lo que protege los datos es RLS. La clave *secret* nunca se usa en la web.
- **Protección contra XSS:** el panel muestra los datos escritos por clientes con `textContent`, nunca como HTML.
- **Protección contra borrados accidentales:** el bucket y la distribución tienen `prevent_destroy` en Terraform, y el bucket guarda versiones anteriores de cada archivo durante 30 días.

### Revisión del escaneo de seguridad (Trivy)

Trivy escanea Terraform en cada push. La primera revisión encontró 5 hallazgos; cada uno se evaluó **en el contexto de este proyecto**, no solo por su gravedad:

| Hallazgo | Gravedad | Decisión | Motivo |
|---|---|---|---|
| AWS-0090 · Bucket sin versionado | MEDIUM | ✅ Arreglado | Permite recuperar archivos si un despliegue sale mal. Las versiones viejas se borran a los 30 días para no acumular costo |
| AWS-0143 · Política pegada directo al usuario | LOW | Aceptado | Se intentó mover los permisos a un grupo IAM, pero la SCP del plan gratuito de AWS bloquea `iam:CreateGroup`. Se revisará al pasar a plan de pago (grupo, o rol con OIDC) |
| AWS-0011 · CloudFront sin WAF | HIGH | Aceptado | Solo se sirven archivos estáticos; citas y login van a Supabase. El WAF cobra una cuota fija que no se justifica |
| AWS-0132 · Cifrado sin llave KMS propia | HIGH | Aceptado | S3 ya cifra en reposo (SSE-S3) y el contenido es público por diseño |
| AWS-0089 · Bucket sin registros de acceso | LOW | Aceptado | Solo CloudFront puede leer el bucket; los registros no aportarían información útil |

Los riesgos aceptados están documentados con su justificación en [`.trivyignore`](.trivyignore). Cualquier hallazgo **nuevo** hace fallar el pipeline antes de llegar a AWS.

### ¿Por qué no Docker?

La web es estática: son archivos HTML, CSS e imágenes que S3 entrega tal cual. Un contenedor obligaría a mantener un servidor encendido (ECS, App Runner o EC2) que cobra por hora, solo para hacer peor lo que S3 + CloudFront hace casi gratis.

## Estructura del proyecto

```
├── .github/workflows/deploy.yml   # CI/CD: validar → construir → desplegar
├── infra/                         # Terraform: S3, CloudFront, OAC, función, IAM
│   ├── main.tf
│   └── agregar-index-html.js      # código de la CloudFront Function
├── supabase/                      # esquema, reglas y pruebas de la base de datos
├── public/                        # logo, íconos
└── src/
    ├── data/negocio.ts            # todos los datos del negocio (nombre, horario, servicios…)
    ├── lib/supabase.ts            # cliente de Supabase
    ├── components/
    ├── layouts/Base.astro         # encabezado, pie, SEO y datos estructurados
    └── pages/
        ├── index.astro
        ├── servicios/[slug].astro # una página por servicio
        ├── citas.astro            # agendamiento
        └── panel.astro            # panel del personal
```

## Correrlo en local

Requisitos: Node.js 22+.

```bash
npm install
cp .env.example .env    # y pon la URL y la clave publishable de tu proyecto de Supabase
npm run dev             # http://localhost:4321
```

Para que las citas funcionen, crea un proyecto en Supabase y corre `supabase/01_citas.sql` en su SQL Editor.

## Despliegue

El pipeline [`deploy.yml`](.github/workflows/deploy.yml) tiene cuatro jobs. Si uno falla, los siguientes no se ejecutan:

| Job | Qué hace | Cuándo corre |
|---|---|---|
| **Validar** | `astro check` (tipos), `terraform fmt -check` y `terraform validate` | Pull requests y push a `main` |
| **Seguridad** | Trivy escanea Terraform en busca de configuraciones inseguras y publica los hallazgos en la pestaña *Security* | Pull requests y push a `main`, en paralelo con *Validar* |
| **Construir** | `npm run build` y guarda `dist/` como artefacto | Pull requests y push a `main` |
| **Desplegar** | Descarga el artefacto, `aws s3 sync --delete` e invalidación de CloudFront | Solo push a `main` |

Desplegar el artefacto del job anterior, en vez de construir de nuevo, garantiza que se publica exactamente lo que se validó y se construyó.

Configuración necesaria en GitHub (*Settings → Secrets and variables → Actions*):

| Tipo | Nombre |
|---|---|
| Secret | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` |
| Variable | `AWS_REGION`, `S3_BUCKET`, `CLOUDFRONT_DISTRIBUTION_ID` |
| Variable | `PUBLIC_SUPABASE_URL`, `PUBLIC_SUPABASE_PUBLISHABLE_KEY` |

### Infraestructura

```bash
cd infra
terraform init
terraform plan
terraform apply
terraform output   # URL, ID de la distribución, bucket y usuario de despliegue
```

Después del `apply`, crea la access key del usuario `villa-afghan-deploy` en la consola de IAM y guárdala en los secrets de GitHub.

## Lo que aprendí

Varios errores del camino enseñaron más que la documentación:

- **`explicit deny in a service control policy`** al crear el bucket: la cuenta del plan gratuito de AWS restringe regiones con una SCP. Un *deny* explícito gana sobre cualquier permiso.
- **`AccessDenied` en las subpáginas:** no era un problema de permisos, sino de rutas. S3 no resuelve `index.html` en subcarpetas y, al ser privado, no confirma que un archivo no existe. Se resolvió con una CloudFront Function.
- **Credenciales que no llegaban a GitHub Actions:** `secrets.` y `vars.` buscan en pestañas distintas. La sección `with:` del log muestra qué valores llegaron de verdad.
- **Un anti-spam que siempre contaba 0:** el trigger corría con los permisos del visitante, que por RLS no puede leer citas. Se descubrió solo porque las pruebas intentaban romper las reglas.

## Próximos pasos

- [ ] Estado de Terraform remoto en S3, con bloqueo
- [x] Job de validaciones en el pipeline (`astro check`, `terraform fmt` y `validate`) antes del despliegue
- [ ] Cabeceras de seguridad (HSTS, CSP) con una response headers policy de CloudFront
- [ ] Migraciones de Supabase aplicadas desde el pipeline
- [ ] Dominio propio con certificado de ACM