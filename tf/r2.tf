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

# These were created before Terraform managed them. Once they're in state, these blocks can go.

import {
  to = cloudflare_r2_bucket.assets
  id = "${local.cloudflare_account_id}/akatsuki-assets/default"
}

import {
  to = cloudflare_r2_bucket.originals
  id = "${local.cloudflare_account_id}/akatsuki-originals/default"
}
