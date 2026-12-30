# The buckets for what players upload, which assets-service writes to. Its key is made in Cloudflare's
# dashboard and kept in Vault, because Terraform would store the secret in its state.

data "cloudflare_zone" "akatsuki_gg" {
  zone_id = var.cloudflare_zone_id
}

locals {
  cloudflare_account_id = data.cloudflare_zone.akatsuki_gg.account.id
}

# The pictures that players get, resized
resource "cloudflare_r2_bucket" "assets" {
  account_id = local.cloudflare_account_id
  name       = "akatsuki-assets"
  location   = "WEUR"

  lifecycle {
    prevent_destroy = true
  }
}

# Where players get the pictures. Cloudflare answers these by itself, so our server never sees them. It
# keeps them as long as their Cache-Control header says, because their names end in .webp.
resource "cloudflare_r2_custom_domain" "assets" {
  account_id  = local.cloudflare_account_id
  zone_id     = var.cloudflare_zone_id
  bucket_name = cloudflare_r2_bucket.assets.name
  domain      = "media.akatsuki.gg"
  enabled     = true
  min_tls     = "1.2"
}

# The files as players sent them, only for reports of abuse. Photos can tell where somebody lives, so
# never give this bucket a public address.
resource "cloudflare_r2_bucket" "originals" {
  account_id = local.cloudflare_account_id
  name       = "akatsuki-originals"
  location   = "WEUR"

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_r2_managed_domain" "originals" {
  account_id  = local.cloudflare_account_id
  bucket_name = cloudflare_r2_bucket.originals.name
  enabled     = false
}

# R2 has no permission for writing without deleting. This stops assets-service's key from changing or
# deleting originals. To delete some on purpose, remove the rule first.
resource "cloudflare_r2_bucket_lock" "originals" {
  account_id  = local.cloudflare_account_id
  bucket_name = cloudflare_r2_bucket.originals.name

  rules = [
    {
      id      = "keep-originals"
      enabled = true
      prefix  = ""
      condition = {
        type = "Indefinite"
      }
    },
  ]
}
