# Cloudflare keeps all of a zone's cache rules in one ordered list, so this resource owns every cache
# rule of akatsuki.gg: add them here, not in the dashboard. The Free plan allows ten.
resource "cloudflare_ruleset" "cache_rules" {
  zone_id = var.cloudflare_zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_request_cache_settings"

  rules = [
    # Cloudflare only caches addresses with a file extension by default, and avatars have none.
    # assets-service says in its answers which ones to keep and for how long, and clears a player's
    # avatar when it changes. Without the query string, nobody can get past the cache by making some
    # up.
    {
      description = "Cache avatars"
      expression  = "(http.host eq \"a.akatsuki.gg\")"
      action      = "set_cache_settings"
      action_parameters = {
        cache       = true
        edge_ttl    = { mode = "respect_origin" }
        browser_ttl = { mode = "respect_origin" }
        cache_key = {
          custom_key = {
            query_string = { exclude = { all = true } }
          }
        }
      }
    },
  ]
}

import {
  to = cloudflare_ruleset.cache_rules
  id = "zones/${var.cloudflare_zone_id}/9f5e05e3f4264f9b9910d351dac62272"
}

# Cloudflare's locations ask one of them for what they don't have, instead of each asking our server.
resource "cloudflare_argo_tiered_caching" "akatsuki" {
  zone_id = var.cloudflare_zone_id
  value   = "on"
}

resource "cloudflare_tiered_cache" "akatsuki" {
  zone_id = var.cloudflare_zone_id
  value   = "on"

  depends_on = [cloudflare_argo_tiered_caching.akatsuki]
}

locals {
  cache_settings = {
    # 0 is "Respect Existing Headers": browsers keep files as long as our services and nginx say. Any
    # other value is a minimum that replaces shorter times.
    browser_cache_ttl = 0
    # "Standard" in the dashboard: each query string is a file of its own
    cache_level      = "aggressive"
    always_online    = "off"
    development_mode = "off"
  }
}

resource "cloudflare_zone_setting" "cache" {
  for_each = local.cache_settings

  zone_id    = var.cloudflare_zone_id
  setting_id = each.key
  value      = each.value
}

import {
  for_each = local.cache_settings

  to = cloudflare_zone_setting.cache[each.key]
  id = "${var.cloudflare_zone_id}/${each.key}"
}
