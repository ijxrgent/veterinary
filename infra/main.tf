# ─────────────────────────────────────────────────────────────
# Infraestructura de la web de Villa Afghan, escrita como código.
# T2: bucket privado + CloudFront con OAC + función de rutas.
# ─────────────────────────────────────────────────────────────

# Qué versión de Terraform y qué "proveedor" usamos.
# El proveedor de AWS es el plugin que sabe hablar con AWS.
terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# Dónde se crean los recursos. Usa las mismas credenciales que tu AWS CLI (jurgen-admin).
# us-east-2 porque tu cuenta del plan gratuito no deja crear buckets en us-east-1.
provider "aws" {
  region = "us-east-2"
}

# ─── El bucket (la "bodega") ─────────────────────────────────
# Nombre distinto al de la web que ya funciona, para no tocarla.
resource "aws_s3_bucket" "web" {
  bucket = "villa-afghan-web-tf-jurgen"

  # Versión oficial: Terraform se niega a borrar este bucket.
  # Si algún día quieres eliminar la web a propósito, quita este bloque primero.
  lifecycle {
    prevent_destroy = true
  }
}

# Bloquea todo acceso público. Solo CloudFront podrá leerlo (lo agregamos después).
resource "aws_s3_bucket_public_access_block" "web" {
  bucket = aws_s3_bucket.web.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ─── Versionado (Trivy AWS-0090) ─────────────────────────────
# Guarda las versiones anteriores de cada archivo. Si un despliegue sube algo
# roto o "sync --delete" borra lo que no debía, se pueden recuperar.
resource "aws_s3_bucket_versioning" "web" {
  bucket = aws_s3_bucket.web.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Sin esto, las versiones viejas se acumularían para siempre y costarían
# almacenamiento. Se guardan 30 días y luego se borran solas.
resource "aws_s3_bucket_lifecycle_configuration" "web" {
  bucket = aws_s3_bucket.web.id

  rule {
    id     = "limpiar-versiones-viejas"
    status = "Enabled"

    filter {} # aplica a todo el bucket

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    # Borra las "marcas de borrado" que ya no esconden ninguna versión
    expiration {
      expired_object_delete_marker = true
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # El ciclo de vida necesita que el versionado exista primero
  depends_on = [aws_s3_bucket_versioning.web]
}

# ─── OAC: el permiso para que CloudFront lea el bucket privado ─
resource "aws_cloudfront_origin_access_control" "web" {
  name                              = "villa-afghan-tf-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ─── La función que completa las rutas (/servicios/cirugia) ──
resource "aws_cloudfront_function" "index_html" {
  name    = "villa-afghan-tf-index-html"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = file("${path.module}/agregar-index-html.js")
}

# La política de caché "CachingOptimized" que ya trae AWS.
# "data" significa: no la creamos, solo la buscamos para usarla.
data "aws_cloudfront_cache_policy" "optimizada" {
  name = "Managed-CachingOptimized"
}

# ─── CloudFront (el "mostrador") ─────────────────────────────
resource "aws_cloudfront_distribution" "web" {
  # Igual que el bucket: protegida contra un "terraform destroy" accidental
  lifecycle {
    prevent_destroy = true
  }

  comment             = "Villa Afghan (Terraform)"
  enabled             = true
  is_ipv6_enabled     = true
  http_version        = "http2and3"
  price_class         = "PriceClass_All"
  default_root_object = "index.html"

  # De dónde saca los archivos: el bucket, a través del OAC
  origin {
    origin_id                = "s3-web"
    domain_name              = aws_s3_bucket.web.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.web.id
  }

  default_cache_behavior {
    target_origin_id       = "s3-web"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimizada.id

    # Antes de ir al bucket, pasa por la función que completa las rutas
    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.index_html.arn
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # Certificado HTTPS gratis de *.cloudfront.net (sin dominio propio todavía)
  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# ─── Política del bucket: solo ESTA distribución puede leerlo ─
resource "aws_s3_bucket_policy" "web" {
  bucket = aws_s3_bucket.web.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "PermitirSoloCloudFront"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.web.arn}/*"
      Condition = {
        StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.web.arn }
      }
    }]
  })

  # Primero el bloqueo de acceso público, luego la política
  depends_on = [aws_s3_bucket_public_access_block.web]
}

# ─── Usuario para GitHub Actions (mínimo privilegio) ─────────
# La access key NO se crea aquí: si Terraform la creara, la clave secreta
# quedaría guardada sin cifrar en terraform.tfstate. La creas en la consola.
resource "aws_iam_user" "deploy" {
  name = "villa-afghan-deploy"
}

# La política va directo en el usuario. Lo ideal sería un grupo IAM
# (Trivy AWS-0143), pero la SCP del plan gratuito de AWS bloquea
# iam:CreateGroup. Riesgo aceptado y documentado en .trivyignore.

resource "aws_iam_user_policy" "deploy" {
  name = "deploy-villa-afghan"
  user = aws_iam_user.deploy.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListarBucket"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.web.arn
      },
      {
        Sid      = "SubirYBorrarArchivos"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject", "s3:GetObject"]
        Resource = "${aws_s3_bucket.web.arn}/*"
      },
      {
        Sid      = "InvalidarCache"
        Effect   = "Allow"
        Action   = "cloudfront:CreateInvalidation"
        Resource = aws_cloudfront_distribution.web.arn
      }
    ]
  })
}

# ─── Resultados que Terraform te muestra al terminar ─────────
output "bucket" {
  value = aws_s3_bucket.web.bucket
}

output "distribution_id" {
  value = aws_cloudfront_distribution.web.id
}

output "usuario_deploy" {
  value = aws_iam_user.deploy.name
}

output "url" {
  value = "https://${aws_cloudfront_distribution.web.domain_name}"
}
